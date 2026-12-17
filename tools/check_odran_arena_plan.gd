extends "res://tools/check_silent_lake_water.gd"
## Testa terreno, geometria do anel, caminho e pórtico, sem iniciar combate.
const Garden = preload("res://scripts/voxel/petrified_garden_plan.gd")
const Arena = preload("res://scripts/voxel/odran_arena_plan.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const ROOM := Vector2i(0, 1)
const ARRIVAL := Vector3i(41, 15, 202)
const ALTAR := Vector3(51.5, 15, 201.5)
const BOSS := Vector3(54.5, 15, 201.5)
const RESTORE := Vector3(54.5, 15, 202.5)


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


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis sob /tmp.")
        quit(1)
        return
    var enabled := Terrain.new(SEED, 1.0, false, 2, 1)
    var legacy := Terrain.new(SEED, 1.0, false, 2, 0)
    var garden := Garden.plan(enabled, ROOM)
    if not check(not garden.is_empty() and Garden.plan(legacy, ROOM) == garden, "Jardim natural em layout2 atual e legado"):
        quit(1)
        return
    center = garden.center
    make_chunks(enabled, legacy)
    var world := world_for_stream()
    for key: Vector2i in all_keys:
        install(world, key, true)
    check(drain(world).x >= 0, "gravidade e água assentaram no Jardim")
    var counted := CountedWorld.new()
    counted.world = world
    var before := _hash(world)
    var a := Arena.resolve(counted, garden)
    check(a.get("boss") == BOSS and a.get("pedestal") == ALTAR and a.get("approach") == Vector3(50.5, 15, 201.5),
        "arena leste tem altar, centro e saída secos depois dos ticks")
    check(before == _hash(world), "consulta preserva voxels, biomas e luz")
    print("ODRAN consultas ", counted.reads, " voxels, ", counted.readiness, " prontidão")
    check(counted.reads <= 230 and counted.readiness <= 8, "inspeção limitada à ala e ao altar cerimonial")
    if not a.is_empty():
        _verify_ring(world, a)
        _walk_routes(world, a)
        _verify_changes(world, a, garden)
        _verify_restore(world, a, garden)
        var old_world := world_for_stream(0)
        for key: Vector2i in all_keys:
            install(old_world, key, true, legacy_chunks)
        check(drain(old_world).x >= 0 and Arena.resolve(old_world, garden) == a,
            "mesma arena em terreno legado de layout2 sem opt-in dos Lagos")
        old_world.free()
    counted.free()
    world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Arena do Odran: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _verify_ring(world: Node, a: Dictionary) -> void:
    var center_: Vector3 = a.ring_origin
    var bounds: AABB = a.bounds
    var disk: bool = center_ == BOSS and a.ring_radius == a.ring_range and float(a.ring_radius) <= 3.1
    for i in 32:
        var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / 32.0)
        for step in range(0, 7):
            var p := center_ + dir * float(a.ring_radius) * float(step) / 6.0
            var c := Vector3i(p.floor())
            disk = disk and bounds.has_point(p) and world.is_solid(c.x, c.y - 1, c.z)
            for dy in 3:
                disk = disk and world.get_block(c.x, c.y + dy, c.z) == Ids.AIR
    check(disk, "disco inteiro de raio 2,65 fica sobre piso seco firme e livre")
    var attacks: Array[Vector3] = a.attack_positions
    var axis: Vector3 = a.gap_axis
    var risk := center_ + Vector3.BACK * 2.0
    var torso: Vector3 = a.boss + Vector3.UP * 1.15
    var safe := attacks.size() == 2 and axis == Vector3.LEFT
    for i in attacks.size():
        var p := attacks[i]
        var v := p - center_
        var gap := axis if i == 0 else -axis
        var eye := p + Vector3.UP * 1.62
        var d := torso - eye
        safe = safe and is_equal_approx(v.length(), risk.distance_to(center_)) and _clear_for_body(p, a, gap)
        safe = safe and not _clear_for_body(p, a, -gap)
        safe = safe and d.length() < 5.0 and world.raycast(eye, d.normalized(), d.length(), true).is_empty()
    check(safe and not _clear_for_body(risk, a, axis) and not _clear_for_body(risk, a, -axis),
        "mira livre nos dois vãos opostos, testemunha de dano ao mesmo raio sem mudar a posição vertical")


func _walk_routes(world: Node, a: Dictionary) -> void:
    var body := Body.new()
    body.pos = _feet(ARRIVAL)
    var approach := true
    for c: Vector3i in [Vector3i(41, 15, 203), Vector3i(43, 15, 203),
            Vector3i(43, 15, 202), Vector3i(50, 15, 202), Vector3i(50, 15, 201), Vector3i(51, 15, 201)]:
        approach = approach and _walk_to(world, body, c)
    check(approach and (a.bounds as AABB).has_point(body.pos),
        "VoxelBody chega do rito ao altar leste sem pisar no rito ou saltar")
    var west := approach and _walk_to(world, body, Vector3i(52, 15, 201), a, Vector3.LEFT) and         _walk_to(world, body, Vector3i(51, 15, 201), a, Vector3.LEFT)
    var east := west
    for c: Vector3i in [Vector3i(51, 15, 198), Vector3i(57, 15, 198), Vector3i(57, 15, 201), Vector3i(56, 15, 201)]:
        east = east and _walk_to(world, body, c, a, Vector3.RIGHT)
    check(east and (a.bounds as AABB).has_point(body.pos),
        "troca de abertura: jogador contorna o anel a pé dentro da arena sem abrir mão dos dois vãos")


func _verify_changes(world: Node, original: Dictionary, garden: Dictionary) -> void:
    var floor_cell := Vector3i(54, 14, 201)
    var old := _put(world, floor_cell, Ids.AIR)
    check(Arena.resolve(world, garden) != original, "apoio de Odran minerado invalida a arena anterior")
    _put(world, floor_cell, old)
    var ring_cell := Vector3i(54, 15, 203)
    var air := _put(world, ring_cell, Ids.WATER)
    check(Arena.resolve(world, garden) != original, "anel em piso alagado não reaproveita a mesma arena")
    _put(world, ring_cell, air)
    var conflict := garden.duplicate(true)
    conflict["ritual_sites"] = [Vector3i(56, 15, 202)]
    check(Arena.resolve(world, conflict) != original, "cerimônia real deslocada para leste não sobrepõe arena")
    var half = world.chunks[Vector2i(3, 12)]
    half.simulating = false
    check(Arena.resolve(world, garden).is_empty(), "chunk não ativo suspende disposição provisória")
    half.simulating = true
    check(Arena.resolve(world, garden) == original, "terreno e chunks restaurados devolvem o plano exato")


func _verify_restore(world: Node, a: Dictionary, garden: Dictionary) -> void:
    var before := _hash(world)
    var site := Arena.restore_site(world, garden)
    check(site.get("position") == RESTORE and a.restore_position == RESTORE and before == _hash(world),
        "pórtico 2,4×2,3 usa posição própria, espaço 3×3 e nenhuma edição")
    var corner := Vector3i(51, 14, 198)
    var wall := _put(world, corner, Ids.AIR)
    check(Arena.resolve(world, garden) != a and Arena.restore_site(world, garden) == site,
        "só o pórtico é validado depois da vitória, mesmo com arena toda inutilizável")
    _put(world, corner, wall)
    var floor_cell := Vector3i(54, 14, 202)
    var support := _put(world, floor_cell, Ids.AIR)
    check(Arena.restore_site(world, garden).get("position") != RESTORE,
        "sem apoio do próprio pórtico, não instala na mesma coluna")
    _put(world, floor_cell, support)
    check(Arena.restore_site(world, garden) == site, "restaurar o apoio do pórtico devolve exatamente seu lugar")


func _in_ring(p: Vector3, a: Dictionary, gap: Vector3) -> bool:
    var delta: Vector3 = p - a.ring_origin
    delta.y = 0.0
    var d := delta.length()
    return d <= float(a.ring_radius) and (d < 0.001 or delta.dot(gap) < d * cos(a.gap_half_angle))


func _clear_for_body(p: Vector3, a: Dictionary, gap: Vector3) -> bool:
    if _in_ring(p, a, gap):
        return false
    for i in 16:
        var angle := TAU * float(i) / 16.0
        if _in_ring(p + Vector3(cos(angle), 0, sin(angle)) * 0.3, a, gap):
            return false
    return true


func _walk_to(world: Node, body: RefCounted, cell: Vector3i, arena: Dictionary = {}, gap := Vector3.ZERO) -> bool:
    var target := _feet(cell)
    for i in 170:
        var delta: Vector3 = target - body.pos
        delta.y = 0.0
        var step := delta.limit_length(0.052)
        step.y = -0.13
        body.move(world, step)
        if not arena.is_empty() and not _clear_for_body(body.pos, arena, gap):
            print("ODRAN percurso entrou no anel em ", body.pos)
            return false
        if delta.length() < 0.023 and absf(body.pos.y - target.y) < 0.05 and body.on_floor:
            return not body.overlaps(world, body.pos)
    print("ODRAN percurso parou em ", body.pos, " para ", target)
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
