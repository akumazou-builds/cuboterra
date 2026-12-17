extends SceneTree
const Gen = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
var gen
var cache := {}
var surfaces := {}
# Fingerprints de blocos + biomas nos chunks centrais, d4160e0 / 4.7.2.
const BASE := {
    1557406479: [
        "1654e61aba8ada51b148ca0a3b9cdd6007d786275663a0e66d4903f1c4067fb9",
        "89fae58aa2188420362f307427d5b36ca41341198c5310c3f1f3e60ac7628577",
    ],
    121126: [
        "95e3bda77e0869ab77fc04570d06e9e37c70fbb605c7e1fdee9ba092b05d10dd",
        "2814626c7f91079fec6b199cc13c2f8fa20cc871290d14d2bed4442df7730f66",
    ],
    1: [
        "19fa7a2a6dc999243ca000bcc0895657e3edae1e1af2d52f998c335dc5d2e80b",
        "2583128a173b511e267374675bea14111990be39ee5c604fda0ca4ac815b8369",
    ],
}

func _initialize() -> void:
    _run.call_deferred()


func _run() -> void:
    var baseline := "--baseline" in OS.get_cmdline_user_args()
    var good := true
    for info in [[1557406479, Vector2i(-2, 2)], [121126, Vector2i(-8, 2)], [1, Vector2i(-7, 3)]]:
        for version in [0, 1]:
            gen = Gen.new(info[0], 1.0, false, version)
            var hall: Vector3i = preload("res://scripts/voxel/cave_network.gd").center(info[1].x, info[1].y, info[0])
            var chunk := Chunk.new(hall.x >> 4, hall.z >> 4)
            gen.generate_chunk(chunk)
            var ctx := HashingContext.new()
            ctx.start(HashingContext.HASH_SHA256)
            ctx.update(chunk.blocks)
            ctx.update(chunk.biomes)
            var fingerprint := ctx.finish().hex_encode()
            if baseline:
                print("BASE ", info[0], " ", version, " ", fingerprint)
            else:
                good = check(fingerprint == BASE[info[0]][version], "chunks inalterados, seed %d versão %d" % [info[0], version]) and good
        if baseline:
            continue
        var entry: Vector3i = Mine.encounter_layout(info[0], info[1]).entry
        for version in [1, 2]:
            gen = Gen.new(info[0], 1.0, false, version)
            cache.clear()
            surfaces.clear()
            var route := _search(entry, info[1])
            var expected: bool = version == 2 and info[0] != 121126
            good = check(route == expected, "rota seca esperada=%s, seed %s versão %d" % [expected, info[0], version]) and good
            if version == 2:
                var access: Dictionary = gen.surface_access(info[1])
                good = check((not access.is_empty()) == expected, "plano recusa região sem boca seca ou aceita região segura") and good
                if expected:
                    good = check(_verify_path(access), "rampa e patamar válidos seed %d" % info[0]) and good
                    var directions := _walk_both_ways(access)
                    good = check(directions[0], "rampa sobe sem pular seed %d" % info[0]) and good
                    good = check(directions[1], "rampa desce sem pular seed %d" % info[0]) and good
                var keys := cache.keys()
                keys.reverse()
                var stable := true
                var water_stable := true
                var previous := Gen.new(info[0], 1.0, false, 1)
                for key in keys:
                    var chunk := Chunk.new(key.x, key.y)
                    gen.generate_chunk(chunk)
                    if chunk.blocks != cache[key]:
                        stable = false
                    var legacy := Chunk.new(key.x, key.y)
                    previous.generate_chunk(legacy)
                    if chunk.blocks != legacy.blocks:
                        for index in chunk.blocks.size():
                            if Ids.is_water(chunk.blocks[index]) != Ids.is_water(legacy.blocks[index]):
                                water_stable = false
                                break
                good = check(stable, "ordem inversa seed %d" % info[0]) and good
                good = check(water_stable, "não modifica água existente seed %d" % info[0]) and good
    if not baseline:
        good = check(_verify_village_clearance(), "planta, patamar e voxels preservam a vila próxima") and good
        good = check(_verify_chunk_boundary(), "patamar atravessa fronteira negativa sem perder colisão") and good
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(not good))


func check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    return ok


func _verify_path(access: Dictionary) -> bool:
    var path: Array[Vector3i] = access.path
    if path.size() < 16 or access.mouth != path.back():
        return false
    var outside: Vector3i = access.outside
    var step_out: Vector3i = outside - path.back()
    if step_out.y != 0 or absi(step_out.x) + absi(step_out.z) != 1 or not _stand(outside):
        return false
    if _block(outside + Vector3i.UP * 2) != Ids.AIR or _block(outside + Vector3i.DOWN) != Ids.COBBLE:
        return false
    var prev := path[0]
    for i in path.size():
        var p := path[i]
        var h: int = gen.height_at(p.x, p.z)
        if not _stand(p) or _block(p + Vector3i.UP * 2) != Ids.AIR:
            return false
        if h < Gen.SEA_LEVEL + 2 and p.y + 3 > h:
            return false
        if i > 0:
            var d := p - prev
            if absi(d.x) + absi(d.z) != 1 or d.y != 1:
                return false
            var floor_id := _block(p + Vector3i.DOWN)
            if not Ids.is_stair(floor_id) or Ids.stair_direction(floor_id) != Vector3i(d.x, 0, d.z):
                return false
        prev = p
    return true


## Usa a mesma colisão de caixas e degraus do mundo real. Nenhuma
## intervenção de Ctrl, mover verticalmente, ou auto-pulo nesses trajetos.
func _walk_both_ways(access: Dictionary) -> Array[bool]:
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world._solid_tbl = Blocks.SOLID
    var cells: Array[Vector3i] = access.path.duplicate()
    cells.push_front(access.entry)
    cells.append(access.outside)
    for cell in cells:
        for offset: Vector2i in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
            var key := Vector2i(cell.x >> 4, cell.z >> 4) + offset
            if not world.chunks.has(key):
                var chunk := Chunk.new(key.x, key.y)
                gen.generate_chunk(chunk)
                chunk.state = 1
                world.chunks[key] = chunk
                cache[key] = chunk.blocks
    var up := _walk(world, cells)
    cells.reverse()
    var down := _walk(world, cells)
    world.free()
    return [up, down]


func _walk(world, cells: Array[Vector3i]) -> bool:
    var body := VoxelBody.new()
    var foot := Vector3(0.5, 0.001, 0.5)
    body.pos = Vector3(cells[0]) + foot
    for i in range(1, cells.size()):
        var target := Vector3(cells[i]) + foot
        for tick in 220:
            var delta := target - body.pos
            delta.y = 0.0
            var motion := delta.limit_length(0.05)
            motion.y = -0.13
            body.move(world, motion)
            if delta.length() < 0.015 and absf(body.pos.y - target.y) < 0.05:
                break
            if tick == 219:
                print("COLISÃO na etapa ", i, ", posição ", body.pos, ", alvo ", target)
                return false
    return body.on_floor and not body.overlaps(world, body.pos)


func _verify_chunk_boundary() -> bool:
    gen = Gen.new(1557406479, 1.0, false, 2)
    cache.clear()
    var access: Dictionary = gen.surface_access(Vector2i(-10, -7))
    if access.is_empty():
        return false
    var mouth: Vector3i = access.mouth
    var outside: Vector3i = access.outside
    if Vector2i(mouth.x >> 4, mouth.z >> 4) == Vector2i(outside.x >> 4, outside.z >> 4):
        return false
    var directions := _walk_both_ways(access)
    return directions[0] and directions[1] and _verify_path(access)


func _verify_village_clearance() -> bool:
    var near_mine := Vector2i(4, 8)
    var before = Gen.new(1, 1.0, false, 1)
    var after = Gen.new(1, 1.0, false, 2)
    var info := Villages.plan(after, Vector2i(near_mine.x >> 1, near_mine.y >> 1))
    var access: Dictionary = after.surface_access(near_mine)
    if info.is_empty() or access.is_empty():
        return false
    var cells: Array[Vector3i] = access.path.duplicate()
    cells.append(access.outside)
    var center: Vector3i = info.center
    var village_radius: int = info.radius
    for cell in cells:
        var dist := (cell - center).abs()
        if maxi(dist.x, dist.z) <= village_radius + 24:
            return false
        # A boca e sua saída ficam dentro da região da mina, inclusive
        # na fronteira entre setores onde a decisão da vila é diferente.
        if Vector2i(cell.x >> 7, cell.z >> 7) != near_mine:
            return false
    var radius := village_radius + 8
    for cz in range((center.z - radius) >> 4, ((center.z + radius) >> 4) + 1):
        for cx in range((center.x - radius) >> 4, ((center.x + radius) >> 4) + 1):
            var base := Chunk.new(cx, cz)
            var live := Chunk.new(cx, cz)
            before.generate_chunk(base)
            after.generate_chunk(live)
            if base.blocks != live.blocks:
                return false
    return true


func _block(cell: Vector3i) -> int:
    var key := Vector2i(cell.x >> 4, cell.z >> 4)
    if not cache.has(key):
        var chunk := Chunk.new(key.x, key.y)
        gen.generate_chunk(chunk)
        cache[key] = chunk.blocks
    return cache[key][(cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)]

func _stand(pos: Vector3i) -> bool:
    return (_block(pos) == Ids.AIR and _block(pos + Vector3i.UP) == Ids.AIR
        and Blocks.is_solid_block(_block(pos + Vector3i.DOWN)))

func _search(entry: Vector3i, region: Vector2i) -> bool:
    var queue: Array[Vector3i] = [entry]
    var visited := {entry: 0}
    var jump_counts := {entry: 0}
    var lower := region * 128 - Vector2i.ONE * 16
    var upper := (region + Vector2i.ONE) * 128 + Vector2i.ONE * 16
    var head := 0
    var max_y := entry.y
    while head < queue.size():
        var cur := queue[head]
        head += 1
        var xz := Vector2i(cur.x, cur.z)
        if not surfaces.has(xz):
            surfaces[xz] = gen.height_at(cur.x, cur.z)
        max_y = maxi(max_y, cur.y)
        if cur.y >= surfaces[xz] + 1 and surfaces[xz] >= Gen.SEA_LEVEL + 2:
            print("ROUTE ", gen.seed_value, " mine=", entry, " surface=", cur, " steps=", visited[cur], " rises=", jump_counts[cur], " examined=", head)
            return true
        for direction in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
            for dy in [0, -1, 1]:
                var next: Vector3i = cur + direction + Vector3i.UP * dy
                if next.x < lower.x or next.x >= upper.x or next.z < lower.y or next.z >= upper.y or next.y < 4 or next.y >= 122 or visited.has(next) or not _stand(next):
                    continue
                if (dy == 1 and _block(cur + Vector3i.UP * 2) != Ids.AIR) or (dy == -1 and _block(next + Vector3i.UP * 2) != Ids.AIR):
                    continue
                queue.append(next)
                visited[next] = visited[cur] + 1
                jump_counts[next] = jump_counts[cur] + int(dy > 0)
    print("NO ROUTE ", gen.seed_value, " mine=", entry, " examined=", head, " max_y=", max_y)
    return false
