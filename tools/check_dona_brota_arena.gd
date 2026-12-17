extends SceneTree
## Verificação local da arena e do acesso Nordeste. Não inicia o combate.
const Arena = preload("res://scripts/voxel/dona_brota_arena.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const GROTTO := Vector2i(-2, 3)
const APPROACH := Vector3i(-208, 15, 438)
const EXPECTED_BOSS := Vector3i(-214, 15, 442)
const EXPECTED_START := Vector3i(-209, 15, 438)
const EXPECTED_PEDESTAL := Vector3i(-212, 15, 446)

var generator = Terrain.new(SEED, 1.0, false, 2)
var chunks := {}
var overrides := {}
var reads := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _run() -> void:
    var grotto := Roots.plan(generator, GROTTO)
    var arena := Arena.plan(grotto, _block_at)
    _check(arena.get("boss") == EXPECTED_BOSS, "base plana selecionada sem afundar no centro")
    _check(arena.get("start") == EXPECTED_START, "foco acessível pela chegada Nordeste")
    _check(arena.get("pedestal") == EXPECTED_PEDESTAL, "pedestal separado do foco e da chefe")
    _check(reads <= 650, "quantidade de leituras limitada na seleção de referência")
    if arena.is_empty():
        quit(1)
        return
    var area: AABB = arena.bounds
    for cell: Vector3i in [APPROACH, EXPECTED_BOSS, EXPECTED_START, EXPECTED_PEDESTAL]:
        _check(area.has_point(_point(cell)), "AABB de duelo contém %s" % cell)

    var ready_calls := [0]
    var not_ready := func(_x: int, _z: int) -> bool:
        ready_calls[0] += 1
        return false
    reads = 0
    _check(Arena.plan(grotto, _block_at, not_ready).is_empty() and reads == 0 and ready_calls[0] == 1,
        "chunk fora da simulação impede acesso ao terreno provisório")

    overrides[EXPECTED_START] = Ids.WATER
    _check(Arena.plan(grotto, _block_at).is_empty(), "água veda início em piso inseguro")
    overrides.clear()
    overrides[EXPECTED_PEDESTAL + Vector3i.UP] = Ids.COBBLE
    _check(Arena.plan(grotto, _block_at).is_empty(), "obstáculo sobre pedestal não permite duelo")
    overrides.clear()
    overrides[APPROACH + Vector3i.DOWN] = -1
    _check(Arena.plan(grotto, _block_at).is_empty(), "voxel sem dados não é classificado como piso")
    overrides.clear()
    _check(Arena.plan(grotto, _block_at) == arena, "seleção independente da ordem de consultas")
    _check(_walk_actual(), "colisão real permite caminhar do corredor até o foco e o pedestal")

    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _block_at(x: int, y: int, z: int) -> int:
    reads += 1
    var p := Vector3i(x, y, z)
    if overrides.has(p):
        return overrides[p]
    var key := Vector2i(x >> 4, z >> 4)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        chunk.state = 1
        chunks[key] = chunk
    return chunks[key].blocks[(x & 15) + ((z & 15) << 4) + (y << 8)]


func _point(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.001, 0.5)


func _walk_actual() -> bool:
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world._solid_tbl = BlockDB.SOLID
    world.chunks = chunks
    var body := Body.new()
    body.pos = _point(APPROACH)
    for waypoint: Vector3i in [EXPECTED_START, Vector3i(-209, 15, 446), EXPECTED_PEDESTAL]:
        var target := _point(waypoint)
        for tick in 220:
            var delta := target - body.pos
            delta.y = 0.0
            var move := delta.limit_length(0.05)
            move.y = -0.13
            body.move(world, move)
            if delta.length() < 0.02 and absf(body.pos.y - target.y) < 0.05:
                break
            if tick == 219:
                world.free()
                return false
    var ok := body.on_floor and not body.overlaps(world, body.pos)
    world.free()
    return ok
