extends SceneTree
## Exercita o pedestal do Prisma e sua chegada leste, sem criar save ou inimigo.
const Site = preload("res://scripts/voxel/vitral_reward_site.gd")
const Arena = preload("res://scripts/voxel/vitral_arena_plan.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const REGION := Vector2i(-4, 3)
const ENTRY := Vector3i(-416, 11, 424)
const ORIGINAL := Vector3i(-421, 10, 423)

var reads := 0
var chunk_checks := 0
var failures := 0
var world: Node


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _run() -> void:
    var gen := Terrain.new(SEED, 1.0, false, 2)
    var plan := Crystal.plan(gen, REGION)
    world = load("res://scripts/voxel/voxel_world.gd").new()
    world._solid_tbl = Blocks.SOLID
    for z in range(25, 28):
        for x in range(-28, -25):
            var chunk := Chunk.new(x, z)
            gen.generate_chunk(chunk)
            chunk.state = 1
            chunk.simulating = true
            world.chunks[Vector2i(x, z)] = chunk
    var arena := Arena.resolve(world, plan)
    var original := Site.resolve(plan, _read, _active)
    _check(original.get("cell") == ORIGINAL and Vector3i((arena.get("pedestal", Vector3.ZERO) as Vector3).floor()) == ORIGINAL
        and original.get("approach") == Vector3i(-420, 10, 423),
        "vitória usa o pedestal do desafio, com aproximação pela chegada leste da Catedral")
    print("Consultas na referência: ", reads, " voxels, ", chunk_checks, " colunas ativas")
    _check(reads <= 36 and chunk_checks <= 5, "não verifica a arena inteira")
    if not original.has("cell") or arena.is_empty():
        world.free()
        quit(1)
        return
    var watch: AABB = original.watch
    _check(watch.has_point(Vector3(ORIGINAL + Vector3i.DOWN)) and
        not watch.has_point(Vector3(ORIGINAL + Vector3i(9, 0, 0))),
        "watch inclui o apoio e exclui alterações distantes")
    _check(_walk_to(original.approach), "VoxelBody chega a pé da entrada até o alcance do pedestal")

    var center: Vector3i = plan.center
    var blockers := {}
    for offset: Vector2i in Arena.OFFSETS:
        var boss_cell := center + Vector3i(offset.x, 0, offset.y)
        blockers[boss_cell] = _put(boss_cell, Ids.WATER)
    _check(Arena.resolve(world, plan).is_empty() and
        Site.resolve(plan, _read, _active) == original, "todas as arenas 9×9 inaptas não retiram recompensa pendente")
    for cell: Vector3i in blockers:
        _put(cell, blockers[cell])

    var flooded_approach: Vector3i = original.approach
    var old_approach := _put(flooded_approach, Ids.WATER)
    var new_approach := Site.resolve(plan, _read, _active)
    _check(new_approach.get("cell") == ORIGINAL and new_approach.get("approach") != flooded_approach,
        "entrada inundada usa o vizinho seco da mesma altura")
    _put(flooded_approach, old_approach)

    var original_floor := ORIGINAL + Vector3i.DOWN
    var support := _put(original_floor, Ids.AIR)
    var fallback := Site.resolve(plan, _read, _active)
    _check(fallback.has("cell") and fallback.get("cell") == Vector3i(-421, 10, 424) and fallback.get("watch") == watch
        and int(fallback.get("cell", Vector3i.ZERO).y) == ORIGINAL.y, "minerar apoio muda para patamar seco e não afunda no buraco")
    if fallback.has("cell"):
        print("Patamar alternativo: ", fallback.cell, "; aproximação ", fallback.approach)
        _check(_walk_to(fallback.approach), "VoxelBody chega ao segundo pedestal mesmo com apoio antigo minerado")
    _put(original_floor, support)

    var old_air := _put(ORIGINAL, Ids.WATER)
    _check(Site.resolve(plan, _read, _active).get("cell") != ORIGINAL, "água na célula veda o local antigo")
    _put(ORIGINAL, old_air)
    _check(Site.resolve(plan, _read, _active) == original, "restauração do piso recupera a seleção original")

    var active_chunk = world.chunks[Vector2i(-27, 26)]
    active_chunk.simulating = false
    reads = 0
    _check(Site.resolve(plan, _read, _active) == {"watch": watch} and reads == 0,
        "chunk suspenso deixa apenas watch para evento de recarga")
    active_chunk.simulating = true
    _test_missing_floor(plan, watch)
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _test_missing_floor(plan: Dictionary, watch: AABB) -> void:
    var nowhere := func(_x: int, _y: int, _z: int) -> int: return Ids.AIR
    var flooded := func(_x: int, _y: int, _z: int) -> int: return Ids.WATER
    var no_data := func(_x: int, _y: int, _z: int) -> int: return -1
    var active := func(_x: int, _z: int) -> bool: return true
    _check(Site.resolve(plan, nowhere, active) == {"watch": watch}, "Catedral sem apoio não inventa pedestal")
    _check(Site.resolve(plan, flooded, active) == {"watch": watch}, "Catedral inundada não oferece coleta")
    _check(Site.resolve(plan, no_data, active) == {"watch": watch}, "voxel desconhecido não conta como apoio")


func _read(x: int, y: int, z: int) -> int:
    reads += 1
    return world.get_block(x, y, z)


func _active(x: int, z: int) -> bool:
    chunk_checks += 1
    return world.is_simulation_active(x, z)


func _put(at: Vector3i, block: int) -> int:
    var chunk = world.chunks[Vector2i(at.x >> 4, at.z >> 4)]
    var i := (at.x & 15) + ((at.z & 15) << 4) + (at.y << 8)
    var previous: int = chunk.blocks[i]
    chunk.blocks[i] = block
    return previous


func _walk_to(approach: Vector3i) -> bool:
    var body := Body.new()
    body.pos = _feet(ENTRY)
    for waypoint: Vector3i in [Vector3i(-417, 10, 424), Vector3i(-420, 10, 424), approach]:
        var target := _feet(waypoint)
        var reached := false
        for _tick in 240:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.052)
            step.y = -0.12
            body.move(world, step)
            if delta.length() < 0.025 and absf(target.y - body.pos.y) < 0.05 and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos):
            print("Rota de coleta parou: ", waypoint, " em ", body.pos)
            return false
    return true


func _feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.001, 0.5)
