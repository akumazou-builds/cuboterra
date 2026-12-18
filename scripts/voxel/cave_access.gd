extends RefCounted
## Uma rampa por região de mina elegível. Plano puro, limitado à região.
const Ids = preload("res://scripts/core/ids.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const MIN_STEP := 16
const MAX_STEP := 62
const MARGIN := 3
const TURNS := [MAX_STEP, 25, 18, 32, 12, 8, 5]


static func plan(gen, region: Vector2i, chunk_origin: Variant = null) -> Dictionary:
    var mine := Mine.encounter_layout(gen.seed_value, region)
    if mine.is_empty():
        return {}
    var entry: Vector3i = mine.entry
    var start := Vector2i(entry.x, entry.z)
    var hall := Network.center(region.x, region.y, gen.seed_value)
    var away := (Vector2i(hall.x, hall.z) - start).sign()
    var side := Vector2i(-away.y, away.x)
    if chunk_origin is Vector2i:
        # Um bloco de margem cobre o patamar exterior, inclusive no
        # chunk seguinte. Descartamos só os chunks fora de toda rota possível.
        var nearest: Vector2i = chunk_origin - start
        var farthest := nearest + Vector2i(15, 15)
        var u0 := mini(nearest.x * away.x + nearest.y * away.y, farthest.x * away.x + farthest.y * away.y) - 1
        var u1 := maxi(nearest.x * away.x + nearest.y * away.y, farthest.x * away.x + farthest.y * away.y) + 1
        var v0 := mini(nearest.x * side.x + nearest.y * side.y, farthest.x * side.x + farthest.y * side.y) - 1
        var v1 := maxi(nearest.x * side.x + nearest.y * side.y, farthest.x * side.x + farthest.y * side.y) + 1
        var crosses := u1 >= 4 and u0 <= MAX_STEP and v0 <= 0 and v1 >= 0
        if not crosses:
            for turn: int in TURNS:
                var reach := MAX_STEP - turn
                if reach > 0 and u0 <= turn and u1 >= turn and v0 <= reach and v1 >= -reach:
                    crosses = true
                    break
        if not crosses:
            return {}
    var origin := region * Network.REGION
    var village := Villages.plan(gen, Vector2i(region.x >> 1, region.y >> 1))
    var village_center := Vector2i.ZERO
    var village_buffer := 0
    if not village.is_empty():
        var c: Vector3i = village.center
        village_center = Vector2i(c.x, c.z)
        village_buffer = int(village.radius) + 24
    var start_floor := entry.y - 1
    var heights := {}
    for turn: int in TURNS:
        for axis: Vector2i in ([side] if turn == MAX_STEP else [side, -side]):
            var path: Array[Vector3i] = []
            for step in range(4, MAX_STEP + 1):
                var point := start + away * mini(step, turn) + axis * maxi(0, step - turn)
                var local := point - origin
                if (local.x < MARGIN or local.y < MARGIN or local.x >= Network.REGION - MARGIN
                        or local.y >= Network.REGION - MARGIN):
                    break
                var v := (point - village_center).abs()
                if village_buffer > 0 and maxi(v.x, v.y) <= village_buffer:
                    break
                var floor_y := start_floor + step - 4
                if not heights.has(point):
                    heights[point] = gen.height_at(point.x, point.y)
                var ground: int = heights[point]
                # O lençol natural não deve entrar pela boca. A escada não
                # gera degraus flutuando em vales ou sobre o leito de lagos.
                if floor_y > ground or (ground < gen.SEA_LEVEL + 2 and floor_y + 4 > ground):
                    break
                if floor_y + 3 > ground and _trunk_at(gen, point):
                    break
                path.append(Vector3i(point.x, floor_y + 1, point.y))
                if ground == floor_y:
                    if step < MIN_STEP:
                        break
                    var incoming := away if step <= turn else axis
                    var forward := away if step < turn else axis
                    var across := Vector2i(-incoming.y, incoming.x)
                    # Um patamar seco na mesma altura torna a boca transitável
                    # nos dois sentidos, inclusive sem salto automático.
                    for adjustment: int in [0, 1]:
                        for direction: Vector2i in [forward, incoming, across, -across]:
                            var p := point + direction
                            var outlet := (p - village_center).abs()
                            var exit_ground: int = gen.height_at(p.x, p.y)
                            if ((village_buffer == 0 or maxi(outlet.x, outlet.y) > village_buffer)
                                    and exit_ground >= gen.SEA_LEVEL + 2 and absi(exit_ground - ground) == adjustment
                                    and not _trunk_at(gen, p)):
                                return {"path": path, "entry": entry, "mouth": path.back(),
                                    "outside": Vector3i(p.x, ground + 1, p.y)}
                    break
    return {}


# A saída pode limpar folhas baixas e pequenas pedras; preservar árvores
# evita cortar um tronco e deixar copa pendurada acima do patamar.
static func _trunk_at(gen, p: Vector2i) -> bool:
    var cell := Vector2i(p.x >> 2, p.y >> 2)
    var roll: int = gen._hash3(cell.x, cell.y, 101)
    var trunk := cell * 4 + Vector2i(roll & 3, (roll >> 2) & 3)
    return p == trunk and gen.tree_allowed(p.x, p.y, gen.column(p.x, p.y), roll)


static func stamp(gen, blocks: PackedByteArray, x0: int, z0: int) -> void:
    var region := Vector2i(x0 >> 7, z0 >> 7)
    var access := plan(gen, region, Vector2i(x0, z0))
    if access.is_empty():
        return
    var outside: Vector3i = access.outside - Vector3i(x0, 0, z0)
    if outside.x >= 0 and outside.x < 16 and outside.z >= 0 and outside.z < 16:
        var landing := outside.x + (outside.z << 4) + ((outside.y - 1) << 8)
        # Patamar abaixo do céu, fora de vilas e água. Só a aproximação
        # imediata é limpa, não a área em volta da boca.
        blocks[landing] = Ids.COBBLE
        _clear_headroom(blocks, landing)
    var path: Array[Vector3i] = access.path
    for step in path.size():
        var p: Vector3i = path[step] - Vector3i(x0, 0, z0)
        if p.x < 0 or p.x >= 16 or p.z < 0 or p.z >= 16:
            continue
        var base := p.x + (p.z << 4) + ((p.y - 1) << 8)
        if step > 0:
            var delta: Vector3i = path[step] - path[step - 1]
            var direction := Vector3i(delta.x, 0, delta.z)
            blocks[base] = Ids.turn_stair(Ids.STAIRS, Ids.UPHILL.find(direction))
        else:
            blocks[base] = Ids.COBBLE
        blocks[base - 256] = Ids.STONE
        _clear_headroom(blocks, base)
        # A abertura remove o suporte original do primeiro bloco do teto.
        # Reforce apenas essa face, sem trocar a rota ou tocar em água.
        var ceiling := base + (4 << 8)
        if blocks[ceiling] == Ids.SAND:
            blocks[ceiling] = Ids.SANDSTONE
        elif blocks[ceiling] == Ids.GRAVEL:
            blocks[ceiling] = Ids.STONE


static func _clear_headroom(blocks: PackedByteArray, floor_index: int) -> void:
    for dy in range(1, 4):
        var i := floor_index + (dy << 8)
        if not Ids.is_water(blocks[i]):
            blocks[i] = Ids.AIR
