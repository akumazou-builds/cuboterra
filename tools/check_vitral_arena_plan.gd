extends SceneTree
## Traz o piso natural do gerador à VoxelWorld e percorre seus quatro
## quadrantes com a colisão real. O teste não instancia o chefe.
const Arena = preload("res://scripts/voxel/vitral_arena_plan.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Cathedral = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const REGION := Vector2i(-4, 3)
const BOSS := Vector3(-424.5, 10, 425.5)
const PEDESTAL := Vector3(-420.5, 10, 423.5)
const APPROACH := Vector3(-419.5, 10, 423.5)


class CountedWorld extends Node:
    var world: Node
    var reads := 0
    var readiness := 0

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        return world.get_block(x, y, z)

    func is_simulation_active(x: int, z: int) -> bool:
        readiness += 1
        return world.is_simulation_active(x, z)


class MockWorld extends Node:
    const IDs = preload("res://scripts/core/ids.gd")
    var foot_cell := IDs.AIR
    var floor_block := IDs.STONE
    var overrides := {}

    func is_simulation_active(_x: int, _z: int) -> bool:
        return true

    func get_block(x: int, y: int, z: int) -> int:
        if overrides.has(Vector3i(x, y, z)):
            return overrides[Vector3i(x, y, z)]
        if y < 10:
            return floor_block
        return foot_cell if y == 10 else IDs.AIR


var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _run() -> void:
    var gen := Terrain.new(SEED, 1.0, false, 2)
    var cavern := Cathedral.plan(gen, REGION)
    var world: Node = load("res://scripts/voxel/voxel_world.gd").new()
    var counted := CountedWorld.new()
    counted.world = world
    world._solid_tbl = BlockDB.SOLID
    # Inclui a entrada leste de fora da Catedral, não só o piso da arena.
    for z in range(25, 28):
        for x in range(-28, -25):
            var chunk := Chunk.new(x, z)
            gen.generate_chunk(chunk)
            chunk.state = 1
            chunk.simulating = true
            world.chunks[Vector2i(x, z)] = chunk
    var hash_before := _hash_chunks(world)
    var arena := Arena.resolve(counted, cavern)
    _check(arena.get("boss") == BOSS, "base natural plana vizinha à depressão central")
    _check(arena.get("pedestal") == PEDESTAL and arena.get("approach") == APPROACH,
        "pedestal lateral com três colunas externas na chegada leste")
    print("Leituras reais: ", counted.reads, " voxels em ", counted.readiness, " verificações de chunks")
    _check(counted.reads <= 370 and counted.readiness <= 8, "custo limitado no caso de referência")
    if not arena.is_empty():
        var bounds: AABB = arena.bounds
        _check(arena.radius == 4.0 and bounds.has_point(BOSS) and bounds.has_point(PEDESTAL)
            and not bounds.has_point(APPROACH), "quadrado de quatro quadrantes e saída fora do alcance")
        _check(_walk_actual(world, bounds), "colisão VoxelBody: entrada, quatro quadrantes, saída e retorno sem salto")
        _check(Arena.resolve(counted, cavern) == arena, "mesmos pés e limites em consultas repetidas")
    _check(_hash_chunks(world) == hash_before, "gerador, colisão e decisão deixam os bytes intactos")
    var waiting = world.chunks[Vector2i(-28, 26)]
    waiting.simulating = false
    counted.reads = 0
    _check(Arena.resolve(counted, cavern).is_empty() and counted.reads == 0,
        "chunk não simulado não usa dados provisórios nem desloca o duelo")
    counted.free()
    world.free()
    _test_rejections(cavern)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _test_rejections(cavern: Dictionary) -> void:
    var world := MockWorld.new()
    _check(not Arena.resolve(world, cavern).is_empty(), "plano aceita chão inteiro sem depressão")
    world.floor_block = -1
    _check(Arena.resolve(world, cavern).is_empty(), "dado desconhecido nunca serve de apoio")
    world.floor_block = Ids.GRAVEL
    _check(Arena.resolve(world, cavern).is_empty(), "cascalho solto não serve de base")
    world.floor_block = Ids.STONE
    world.foot_cell = Ids.WATER
    _check(Arena.resolve(world, cavern).is_empty(), "água não pode ser pesquisada por baixo")
    world.foot_cell = Ids.AIR
    var center: Vector3i = cavern.center
    for offset: Vector2i in Arena.OFFSETS:
        world.overrides[Vector3i(center.x + offset.x + 2, 12, center.z + offset.y + 2)] = Ids.STONE
    _check(Arena.resolve(world, cavern).is_empty(), "parede alta em cada quadrante impede selecionar arena")
    world.overrides.clear()
    for offset: Vector2i in Arena.OFFSETS:
        var outward := offset.sign() if offset != Vector2i.ZERO else Vector2i.RIGHT
        var side := Vector2i(-outward.y, outward.x)
        var entry := Vector2i(center.x, center.z) + offset + outward * (Arena.RADIUS + 1) - side * 2
        world.overrides[Vector3i(entry.x, 9, entry.y)] = Ids.AIR
    _check(Arena.resolve(world, cavern).is_empty(), "saídas sem apoio não deixam o duelo inacessível")
    _check(Arena.resolve(world, {"center": center, "radius": 8}).is_empty(), "salão pequeno desativa o encontro")
    world.free()


func _hash_chunks(world: Node) -> PackedByteArray:
    var hash_ := HashingContext.new()
    hash_.start(HashingContext.HASH_SHA256)
    for chunk: RefCounted in world.chunks.values():
        hash_.update(chunk.blocks)
    return hash_.finish()


func _walk_actual(world: Node, bounds: AABB) -> bool:
    var body := Body.new()
    # Já na rampa natural, na aproximação da Catedral validada pelo teste
    # de cena. A pé desde aqui, sem coordenada de spawn dentro da arena.
    body.pos = Vector3(-415.5, 11.001, 424.5)
    var waypoints := [Vector3i(-417, 10, 424), Vector3i(-418, 10, 424),
        Vector3i(-420, 10, 424), Vector3i(-420, 10, 423), Vector3i(-421, 10, 423),
        Vector3i(-423, 10, 422), Vector3i(-427, 10, 422),
        Vector3i(-427, 10, 428), Vector3i(-422, 10, 428),
        Vector3i(-420, 10, 424), Vector3i(-422, 10, 424)]
    for cell: Vector3i in waypoints:
        var target := Vector3(cell) + Vector3(0.5, 0.001, 0.5)
        var reached := false
        for i in 240:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.052)
            step.y = -0.12
            body.move(world, step)
            if delta.length() < 0.023 and absf(target.y - body.pos.y) < 0.05 and body.on_floor:
                reached = true
                break
        if not reached or body.overlaps(world, body.pos) or bounds.has_point(body.pos) != bounds.has_point(target):
            print("Falha de percurso em ", cell, ", corpo ", body.pos)
            return false
    return true
