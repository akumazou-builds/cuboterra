extends "res://tools/check_silent_lake_water.gd"
## Usa chunks naturais e deixa a gravidade assentar. Não cria ou controla chefe.
const Arena = preload("res://scripts/voxel/ferrum_arena_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const RUST_REGION := Vector2i(-2, 4)
const ARRIVAL := Vector3i(-195, 10, 568)
const ALTAR := Vector3(-194.5, 9, 571.5)
const BOSS := Vector3(-192.5, 9, 576.5)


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
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var rust := Rust.plan(gen, RUST_REGION)
    if not check(not rust.is_empty(), "fixture é a Galeria Ferruginosa conhecida"):
        quit(1)
        return
    center = rust.center
    make_chunks(gen, gen)
    var world := world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    check(drain(world).x >= 0, "gravidade e fluidos assentaram em terreno gerado")
    var counted := CountedWorld.new()
    counted.world = world
    var before := _hash(world)
    var a := Arena.resolve(counted, rust)
    check(a.get("pedestal") == ALTAR and a.get("boss") == BOSS and a.get("approach") == Vector3(-194.5, 9, 570.5),
        "altar perto da galeria de chegada e chefe no chão Y9 a leste da depressão")
    check(_hash(world) == before, "resolver não altera nenhum byte dos chunks")
    print("FERRÚM consultas ", counted.reads, " voxels, ", counted.ready_reads, " prontidão")
    check(counted.reads <= 230 and counted.ready_reads <= 8, "sondagem limitada ao cruzamento de dois patamares")
    if not a.is_empty():
        _verify_strikes(a)
        _verify_walk(world, a)
        _verify_changes(world, a, rust)
    counted.free()
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Arena do Ferrúm: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _verify_strikes(a: Dictionary) -> void:
    var strikes: Array[Vector3] = a.strikes
    var bounds: AABB = a.bounds
    var radius: float = a.radius
    var separated := strikes.size() == 3
    var inside := true
    var refuge := not bounds.has_point(a.approach) and bounds.has_point(a.pedestal)
    for i in strikes.size():
        var c := strikes[i]
        inside = inside and bounds.has_point(c - Vector3(radius, 0, radius))
        inside = inside and bounds.has_point(c + Vector3(radius, 0, radius))
        for j in range(i + 1, strikes.size()):
            separated = separated and c.distance_to(strikes[j]) >= 2.6
        for z in range(571, 578):
            refuge = refuge and Vector3(-195.5, 9.0, z + 0.5).distance_to(c) > radius + 0.3
        for p: Vector3 in a.attack_positions:
            refuge = refuge and bounds.has_point(p) and p.distance_to(c) > radius + 0.3
    check(separated and inside, "três discos espaçados no mínimo 2,6 blocos, todos dentro do AABB")
    check(refuge, "faixa oeste contínua e dois pontos de ataque não interceptam nenhum impacto")


func _verify_walk(world: Node, a: Dictionary) -> void:
    var body := Body.new()
    body.pos = Vector3(ARRIVAL) + Vector3(0.5, 0.001, 0.5)
    var walk := true
    for w: Vector3i in [Vector3i(-195, 9, 569), Vector3i(-195, 9, 570), Vector3i(-195, 9, 571),
            Vector3i(-196, 9, 571), Vector3i(-196, 9, 575), Vector3i(-196, 9, 577),
            Vector3i(-194, 9, 577), Vector3i(-196, 9, 577), Vector3i(-196, 9, 572), Vector3i(-197, 9, 572)]:
        if not _walk_to(world, body, w):
            walk = false
            break
    check(walk and not (a.bounds as AABB).has_point(body.pos),
        "VoxelBody entra a pé, passa por ambos os pontos de ataque e sai pelo oeste sem salto")
    var valid_rays := true
    var torso: Vector3 = a.boss + Vector3.UP * 1.25
    for p: Vector3 in a.attack_positions:
        var eye := p + Vector3.UP * 1.62
        var delta := torso - eye
        valid_rays = valid_rays and delta.length() < 5.0 and world.raycast(eye, delta.normalized(), delta.length(), true).is_empty()
    check(valid_rays, "miras reais dos dois pontos seguros até o torso têm alcance menor que cinco blocos")


func _verify_changes(world: Node, original: Dictionary, plan: Dictionary) -> void:
    var boss_floor := Vector3i(-193, 8, 576)
    var old := _put(world, boss_floor, Ids.AIR)
    check(Arena.resolve(world, plan) != original, "apoio minerado invalida a arena anterior")
    _put(world, boss_floor, old)
    var strike_cell := Vector3i(-192, 9, 572)
    var air := _put(world, strike_cell, Ids.WATER)
    check(Arena.resolve(world, plan) != original, "não autoriza impacto em água onde era piso seco")
    _put(world, strike_cell, air)
    var exit_head := Vector3i(-197, 10, 572)
    var passable := _put(world, exit_head, Ids.STONE)
    check(Arena.resolve(world, plan) != original, "saída obstruída não conserva o mesmo confronto")
    _put(world, exit_head, passable)
    var held = world.chunks[Vector2i(-13, 35)]
    held.simulating = false
    check(Arena.resolve(world, plan).is_empty(), "um chunk fora de simulação adia a arena")
    held.simulating = true
    check(Arena.resolve(world, plan) == original, "recompor terreno e chunks restaura o plano exato")


func _walk_to(world: Node, body: RefCounted, cell: Vector3i) -> bool:
    var target := Vector3(cell) + Vector3(0.5, 0.001, 0.5)
    for i in 160:
        var delta: Vector3 = target - body.pos
        delta.y = 0.0
        var step := delta.limit_length(0.052)
        step.y = -0.13
        body.move(world, step)
        if delta.length() < 0.023 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
            return not body.overlaps(world, body.pos)
    print("FERRÚM caminhada parou em ", body.pos, " para ", target)
    return false


func _put(world: Node, cell: Vector3i, new_id: int) -> int:
    var chunk = world.chunks[key_of(cell.x, cell.z)]
    var idx := (cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)
    var old_id: int = chunk.blocks[idx]
    chunk.blocks[idx] = new_id
    return old_id


func _hash(world: Node) -> PackedByteArray:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    for generated: RefCounted in world.chunks.values():
        h.update(generated.blocks)
    return h.finish()
