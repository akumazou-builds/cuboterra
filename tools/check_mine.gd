extends SceneTree
## Percorre o piso e o espaço livre em chunks reais, incluindo divisas.
const Gen = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Plan = preload("res://scripts/voxel/dungeon_plan.gd")
const CaveNetwork = preload("res://scripts/voxel/cave_network.gd")
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
var chunks := {}
var generator


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _initialize() -> void:
    for world_seed in [1557406479, 121126, 1]:
        generator = Gen.new(world_seed, 1.0, false, 1)
        chunks.clear()
        var region := Vector2i.ZERO
        var found := false
        for i in 128:
            region = Vector2i(-1 - i % 8, i >> 3)
            if Mine.has_mine(region.x, region.y, world_seed):
                found = true
                break
        check(found and _walk(region, world_seed), "mina transitável na semente %d, região %s" % [world_seed, region])
        check(found and _check_encounter(region, world_seed), "seções completas do encontro na semente %d" % world_seed)
        var stable := true
        var keys := chunks.keys()
        keys.reverse()
        for key in keys:
            var chunk := Chunk.new(key.x, key.y)
            generator.generate_chunk(chunk)
            if chunk.blocks != chunks[key]:
                stable = false
                break
        check(stable, "mesmos voxels gerando na ordem inversa")
    _test_bounds()
    quit(int(failures != 0))


func _clear(p: Vector2i, y: int) -> bool:
    var key := Vector2i(p.x >> 4, p.y >> 4)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        chunks[key] = chunk.blocks
    var blocks: PackedByteArray = chunks[key]
    var base := (p.x & 15) + ((p.y & 15) << 4) + (y << 8)
    if blocks[base] not in [Ids.PLANKS, Ids.COBBLE, Ids.BRICKS, Ids.POLISHED_STONE]:
        return false
    for dy in range(1, 4):
        if blocks[base + (dy << 8)] != Ids.AIR:
            return false
    return true


func _walk(region: Vector2i, world_seed: int) -> bool:
    var hall := CaveNetwork.center(region.x, region.y, world_seed)
    var c := Vector2i(hall.x, hall.z)
    var y := hall.y - 3
    var plan := Plan.generate(world_seed, region)
    var cells: Array[Vector2i] = plan.cells
    var forward: Vector2i = cells[1]
    var origin := c + forward * Mine.OFFSET
    print("Entrada da mina ", Vector3i(origin.x, y + 1, origin.y))
    for i in range(Mine.OFFSET + 1):
        if not _clear(c + forward * i, y):
            return false
    for edge: Vector3i in plan.links:
        var along: Vector2i = cells[edge.y] - cells[edge.x]
        var across := Vector2i(-along.y, along.x)
        var start: Vector2i = origin + cells[edge.x] * Mine.PITCH
        for step in range(Mine.PITCH + 1):
            for j in range(-1, 2):
                if not _clear(start + along * step + across * j, y):
                    return false
    var arena: Vector2i = origin + cells[plan.roles.find(Plan.ARENA)] * Mine.PITCH
    for x in range(-4, 5):
        for z in range(-4, 5):
            if not _clear(arena + Vector2i(x, z), y):
                return false
    return chunks.size() > 1


func _check_encounter(region: Vector2i, world_seed: int) -> bool:
    var layout := Mine.encounter_layout(world_seed, region)
    for label in ["entry", "key", "arena", "treasure"]:
        var feet: Vector3i = layout[label]
        if not _clear(Vector2i(feet.x, feet.z), feet.y - 1):
            return false
    var occupied := {}
    for label in ["gate", "seal", "shortcut"]:
        var barrier: Array[Vector3i] = layout[label]
        if barrier.size() != 9:
            return false
        var across: Vector3i = barrier[6] - barrier[3]
        if absi(across.x) + absi(across.z) != 1:
            return false
        for cell in barrier:
            if occupied.has(cell) or _block_at(cell) != Ids.AIR:
                return false
            occupied[cell] = true
        for column in [barrier[0], barrier[3], barrier[6]]:
            if _block_at(column + Vector3i(0, 3, 0)) != Ids.TIMBER:
                return false
        for dy in range(3):
            if _block_at(barrier[dy] - across) != Ids.TIMBER:
                return false
            if _block_at(barrier[6 + dy] + across) != Ids.TIMBER:
                return false
    return true


func _block_at(cell: Vector3i) -> int:
    var key := Vector2i(cell.x >> 4, cell.z >> 4)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        chunks[key] = chunk.blocks
    return chunks[key][(cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)]


func _test_bounds() -> void:
    var blocks := PackedByteArray()
    blocks.resize(32768)
    blocks.fill(Ids.STONE)
    var hmap := PackedInt32Array()
    hmap.resize(256)
    var original := blocks.duplicate()
    var regions := 0
    for i in 1000:
        var rx := i - 500
        var c := CaveNetwork.center(rx, -1, i)
        var x0 := c.x & ~15
        var z0 := c.z & ~15
        if Mine.has_mine(rx, -1, i):
            regions += 1
            hmap.fill(5)
            var plan := Plan.generate(i, Vector2i(rx, -1))
            for index in plan.cells.size():
                var delta: Vector2i = plan.cells[1] * Mine.OFFSET + plan.cells[index] * Mine.PITCH
                var r := 6 if plan.roles[index] == Plan.ARENA else 3
                if absi(delta.x) + r > 39 or absi(delta.y) + r > 39:
                    check(false, "estrutura ultrapassa a região na semente %d" % i)
                    return
        else:
            hmap.fill(65)
        Mine.stamp(blocks, hmap, x0, z0, i)
    check(regions > 0 and regions < 250, "minas em %d de 1.000 regiões, todas dentro da margem" % regions)
    check(blocks == original, "preserva cobertura rasa e regiões sem mina")
