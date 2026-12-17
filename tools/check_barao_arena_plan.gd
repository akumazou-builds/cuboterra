extends "res://tools/check_silent_lake_water.gd"
## Reutiliza geração e ticks reais da bacia. O teste da arena não instancia
## o chefe: certifica pisos, raios de combate e o circuito de água.
const Arena = preload("res://scripts/voxel/barao_arena_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const ALTAR := Vector3(825.5, 8.0, -41.5)
const BOSS := Vector3(824.5, 8.0, -49.5)


class CountedWorld extends Node:
    var world: Node
    var reads := 0
    var ready_reads := 0

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        return world.get_block(x, y, z)

    func is_simulation_active(x: int, z: int) -> bool:
        ready_reads += 1
        return world.is_simulation_active(x, z)


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use um perfil XDG descartável sob /tmp.")
        quit(1)
        return
    var enabled := Terrain.new(SEED, 1.0, false, 2, 1)
    var legacy := Terrain.new(SEED, 1.0, false, 2, 0)
    center = Network.center(REGION.x, REGION.y, SEED)
    lake = Plan.plan(enabled, REGION)
    make_chunks(enabled, legacy)
    var world := world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    var after := drain(world)
    check(after.x >= 0 and world.get_block(824, 8, -42) == Ids.GRAVEL,
        "gravidade assentou o cascalho real da margem sul")
    var counted := CountedWorld.new()
    counted.world = world
    var before := _hash(world)
    var arena := Arena.resolve(counted, lake)
    check(arena.get("pedestal") == ALTAR and arena.get("boss") == BOSS,
        "margem do lado leste e chefe no lado oposto, depois dos ticks")
    check(_hash(world) == before, "consulta não altera água, cascalho nem qualquer outro bloco")
    print("ARENA consultas ", counted.reads, " voxels; ", counted.ready_reads, " chunks")
    check(counted.reads <= 210 and counted.ready_reads <= 4, "sonda limitada à própria bacia e saídas")
    if not arena.is_empty():
        _verify_lane(world, arena)
        _verify_access(world, arena)
        _verify_changes(world, arena)
    counted.free()
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Arena do Barão: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _verify_lane(world: Node, a: Dictionary) -> void:
    var axis: Vector3 = a.lane_axis
    var start: Vector3 = a.wave_from
    var end: Vector3 = a.wave_to
    var length := start.distance_to(end)
    var cross := Vector3(-axis.z, 0, axis.x)
    check(is_equal_approx(length, 6.0) and axis == (end - start).normalized() and axis == Vector3.BACK,
        "onda longitudinal com seis blocos entre os centros extremos")
    var wet := true
    for offset: float in a.lane_offsets:
        for i in 7:
            var c := Vector3i((start + axis * i + cross * offset).floor())
            wet = wet and world.get_block(c.x, c.y - 1, c.z) == Ids.WATER and world.get_block(c.x, c.y - 2, c.z) == Ids.WATER
    check(wet and a.half_width < 0.7, "três pistas cheias, cada faixa deixa o centro adjacente mais 0,3 bloco de margem")
    var bounds: AABB = a.bounds
    check(bounds.has_point(ALTAR) and bounds.has_point(BOSS)
        and not bounds.has_point(Vector3(824.5, 8.0, -50.5))
        and not bounds.has_point(Vector3(828.5, 7.0, -43.5)),
        "zona do duelo não inclui saídas externas secas")


func _verify_access(world: Node, a: Dictionary) -> void:
    var altar := _walk(world, Vector3i(825, 8, -42), [Vector3i(825, 7, -41), Vector3i(825, 7, -40)])
    var north := _walk(world, Vector3i(823, 8, -50), [Vector3i(823, 8, -51)])
    var west := _walk(world, Vector3i(821, 8, -44), [Vector3i(820, 7, -44)])
    var east := _walk(world, Vector3i(827, 8, -44), [Vector3i(828, 7, -44)])
    check(altar and north and west and east, "VoxelBody sai a pé pelo altar, pelo norte ou por ambos os flancos")
    var torso: Vector3 = a.boss + Vector3.UP * 1.15
    var rays := true
    for x: float in [823.5, 825.5]:
        var eye := Vector3(x, 8.75, -45.5)
        var delta := torso - eye
        rays = rays and delta.length() < 5.0 and world.raycast(eye, delta.normalized(), delta.length(), true).is_empty()
    check(rays, "dois ângulos de ataque desde a água cabem em 5 blocos e têm mira livre")


func _verify_changes(world: Node, original: Dictionary) -> void:
    var focal := Vector3i(824, 7, -46)
    var src := _put(world, focal, Ids.AIR)
    check(Arena.resolve(world, lake).is_empty(), "fonte drenada desativa o duelo")
    _put(world, focal, src)
    var floor_cell := Vector3i(823, 5, -46)
    var support := _put(world, floor_cell, Ids.AIR)
    check(Arena.resolve(world, lake).is_empty(), "sem fundo firme não há arena")
    _put(world, floor_cell, support)
    var east := Vector3i(828, 8, -44)
    var head := _put(world, east, Ids.STONE)
    check(Arena.resolve(world, lake).is_empty(), "sem folga no egresso lateral o desafio não arma")
    _put(world, east, head)
    var altar_cell := Vector3i(825, 8, -42)
    var free := _put(world, altar_cell, Ids.WATER)
    var fallback := Arena.resolve(world, lake)
    check(fallback.get("pedestal") == Vector3(823.5, 8.0, -41.5), "altar inundado muda para o patamar seco do outro lado")
    _put(world, altar_cell, free)
    var half = world.chunks[Vector2i(51, -4)]
    half.simulating = false
    check(Arena.resolve(world, lake).is_empty(), "trecho descarregado não abre confronto provisório")
    half.simulating = true
    check(Arena.resolve(world, lake) == original, "revalidação determinística quando os trechos/voxels retornam")


func _put(world: Node, cell: Vector3i, new_id: int) -> int:
    var chunk = world.chunks[key_of(cell.x, cell.z)]
    var idx := (cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)
    var old_id: int = chunk.blocks[idx]
    chunk.blocks[idx] = new_id
    return old_id


func _hash(world: Node) -> PackedByteArray:
    var hash_ := HashingContext.new()
    hash_.start(HashingContext.HASH_SHA256)
    for generated: RefCounted in world.chunks.values():
        hash_.update(generated.blocks)
    return hash_.finish()


func _walk(world: Node, start: Vector3i, waypoints: Array) -> bool:
    var body := Body.new()
    body.pos = Vector3(start) + Vector3(0.5, 0.001, 0.5)
    for cell: Vector3i in waypoints:
        var target := Vector3(cell) + Vector3(0.5, 0.001, 0.5)
        var reached := false
        for i in 110:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.05)
            step.y = -0.13
            body.move(world, step)
            if delta.length() < 0.024 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos):
            print("ARENA caminho parou em ", body.pos, " para ", target)
            return false
    return true
