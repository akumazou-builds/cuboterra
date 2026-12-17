extends "res://tools/check_silent_lake_water.gd"
## Prova a geometria, física e linhas de visão da arena proposta.
## Não instancia o chefe ou aplica dano.
const Arena = preload("res://scripts/voxel/ardelume_arena_plan.gd")
const Furnaces = preload("res://scripts/voxel/earth_furnace_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const ROOM := Vector2i(-1, 4)
const ARRIVAL := Vector3i(-103, 16, 560)
const ALTAR := Vector3(-95.5, 14, 558.5)
const BOSS := Vector3(-89.5, 14, 560.5)
const APPROACH := Vector3(-96.5, 14, 558.5)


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
        push_error("Use perfis XDG descartáveis sob /tmp.")
        quit(1)
        return
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var legacy := Terrain.new(SEED, 1.0, false, 2, 0)
    var cavern := Furnaces.plan(gen, ROOM)
    if not check(not cavern.is_empty() and Furnaces.plan(legacy, ROOM) == cavern,
            "mesma câmara das Fornalhas, inclusive em mundo antigo layout2"):
        quit(1)
        return
    center = cavern.center
    make_chunks(gen, legacy)
    var world := world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    check(drain(world).x >= 0, "água e gravidade assentadas na janela da arena")
    var counted := CountedWorld.new()
    counted.world = world
    var before := _hash(world)
    var a := Arena.resolve(counted, cavern)
    check(a.get("pedestal") == ALTAR and a.get("boss") == BOSS and a.get("approach") == APPROACH,
        "altar acessível no oeste e chefe no lado oposto do patamar")
    check(before == _hash(world), "consulta não modifica voxels, biomas ou luz")
    print("ARDELUME consultas ", counted.reads, " voxels, ", counted.ready_reads, " prontidão")
    check(counted.reads <= 215 and counted.ready_reads <= 4, "sonda limitada ao quadrado e suas duas saídas")
    if not a.is_empty():
        _verify_fan(world, a, cavern)
        _verify_steps(world, a)
        _verify_changes(world, a, cavern)
        var old_world := world_for_stream(0)
        for key: Vector2i in all_keys:
            install(old_world, key, true, legacy_chunks)
        check(drain(old_world).x >= 0 and Arena.resolve(old_world, cavern) == a,
            "mesma arena depois de reabrir terreno compatível sem layout dos Lagos")
        old_world.free()
    counted.free()
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Arena do Ardelume: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _verify_fan(world: Node, a: Dictionary, cavern: Dictionary) -> void:
    var origin: Vector3 = a.fan_origin
    var axis: Vector3 = a.fan_axis
    var bounds: AABB = a.bounds
    var sector_ok: bool = origin == a.boss and axis == Vector3.LEFT and a.fan_half_angle == a.half_angle
    for degrees in range(-10, 11):
        var angle := float(degrees) / 10.0 * float(a.fan_half_angle)
        var dir := axis.rotated(Vector3.UP, angle)
        for step in range(0, 13):
            var p := origin + dir * (float(step) / 12.0 * float(a.fan_range))
            var c := Vector3i(p.floor())
            sector_ok = sector_ok and bounds.has_point(p) and world.is_solid(c.x, c.y - 1, c.z)
            for dy in 3:
                sector_ok = sector_ok and world.get_block(c.x, c.y + dy, c.z) == Ids.AIR
    check(sector_ok and _in_fan(Vector3(-93.5, 14, 560.5), a),
        "todo leque e uma testemunha de dano estão no piso firme, seco e livre do AABB")
    var flanks: bool = a.attack_positions.size() == 2 and a.exit_positions.size() == 2
    var torso: Vector3 = a.boss + Vector3.UP * 1.20
    for p: Vector3 in a.attack_positions:
        var eye := p + Vector3.UP * 1.62
        var d := torso - eye
        flanks = flanks and d.length() < 5.0 and _clear_for_body(p, a)
        flanks = flanks and world.raycast(eye, d.normalized(), d.length(), true).is_empty()
    for p: Vector3 in a.exit_positions:
        flanks = flanks and not bounds.has_point(p) and _clear_for_body(p, a)
        flanks = flanks and Vector2(p.x - center.x - 0.5, p.z - center.z - 0.5).length() < float(cavern.radius) + 2.0
    check(flanks, "dois flancos fora do leque acertam o chefe a menos de 5 m, e saídas mantêm o tema")


func _verify_steps(world: Node, a: Dictionary) -> void:
    var body := Body.new()
    body.pos = _feet(ARRIVAL)
    var route: Array[Vector3i] = []
    for x in range(-102, -96):
        route.append(Vector3i(x, 15 if x <= -99 else 14, 560))
    route.append_array([Vector3i(-97, 14, 559), Vector3i(-97, 14, 558), Vector3i(-96, 14, 558)])
    var approach := true
    for target in route:
        approach = approach and _walk_to(world, body, target)
    check(approach and (a.bounds as AABB).has_point(body.pos), "VoxelBody chega desde a galeria oeste ao altar sem salto")
    var flanks := true
    var route_flanks: Array[Vector3i] = [
        Vector3i(-96, 14, 557), Vector3i(-93, 14, 557), Vector3i(-93, 14, 558), Vector3i(-91, 14, 558),
        Vector3i(-93, 14, 558), Vector3i(-93, 14, 557), Vector3i(-96, 14, 557), Vector3i(-96, 14, 563),
        Vector3i(-93, 14, 563), Vector3i(-93, 14, 562), Vector3i(-91, 14, 562),
        Vector3i(-93, 14, 562), Vector3i(-93, 14, 563), Vector3i(-96, 14, 563),
        Vector3i(-96, 14, 562), Vector3i(-97, 14, 562),
    ]
    for target in route_flanks:
        flanks = flanks and _walk_to(world, body, target, a)
    check(flanks and not (a.bounds as AABB).has_point(body.pos),
        "VoxelBody percorre ambos os caminhos de esquiva inteiros fora do calor e sai a pé")


func _verify_changes(world: Node, original: Dictionary, plan: Dictionary) -> void:
    var floor_cell := Vector3i(-94, 13, 560)
    var old := _put(world, floor_cell, Ids.AIR)
    check(Arena.resolve(world, plan) != original, "minerar abaixo da trajetória invalida o leque anterior")
    _put(world, floor_cell, old)
    var sector_cell := Vector3i(-94, 14, 560)
    var air := _put(world, sector_cell, Ids.WATER)
    check(Arena.resolve(world, plan) != original, "água na faixa invalida o leque de piso seco")
    _put(world, sector_cell, air)
    var exit_head := Vector3i(-97, 15, 562)
    var passable := _put(world, exit_head, Ids.STONE)
    check(Arena.resolve(world, plan) != original, "saída bloqueada não mantém a arena anterior")
    _put(world, exit_head, passable)
    var ready = world.chunks[Vector2i(-7, 34)]
    ready.simulating = false
    check(Arena.resolve(world, plan).is_empty(), "chunk ainda não simulado adia o desafio")
    ready.simulating = true
    check(Arena.resolve(world, plan) == original, "reabrir saída/terreno recupera exatamente a disposição")


func _in_fan(p: Vector3, a: Dictionary) -> bool:
    var delta: Vector3 = p - a.fan_origin
    delta.y = 0.0
    var d := delta.length()
    return d <= float(a.fan_range) and (d < 0.001 or delta.dot(a.fan_axis) >= d * cos(a.fan_half_angle))


func _clear_for_body(p: Vector3, a: Dictionary) -> bool:
    if _in_fan(p, a):
        return false
    for i in 16:
        var angle := TAU * float(i) / 16.0
        if _in_fan(p + Vector3(cos(angle), 0, sin(angle)) * 0.3, a):
            return false
    return true


func _walk_to(world: Node, body: RefCounted, cell: Vector3i, safe: Dictionary = {}) -> bool:
    var target := _feet(cell)
    for i in 160:
        var delta: Vector3 = target - body.pos
        delta.y = 0.0
        var step := delta.limit_length(0.052)
        step.y = -0.13
        body.move(world, step)
        if not safe.is_empty() and not _clear_for_body(body.pos, safe):
            print("ARDELUME aproximação do calor em ", body.pos)
            return false
        if delta.length() < 0.023 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
            return not body.overlaps(world, body.pos)
    print("ARDELUME caminho parou em ", body.pos, " para ", target)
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
        h.update(generated.biomes)
        h.update(generated.top_hard)
        h.update(generated.top_soft)
        h.update(generated.top_occupied)
    return h.finish()


func _feet(c: Vector3i) -> Vector3:
    return Vector3(c) + Vector3(0.5, 0.001, 0.5)
