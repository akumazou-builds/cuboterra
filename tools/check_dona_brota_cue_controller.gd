extends "res://tools/bench_dona_brota.gd"
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/check_dona_brota_cue_controller.gd
## Controlador, ator e solo locais reais; a fixture não grava saves.
var _errors := 0


class BrotaFixture extends GameFixture:
    var encounter: Node3D
    var plan: Dictionary
    var saves := 0
    var events := 0

    func save_game() -> bool:
        saves += 1
        return true

    func count_event(_text: String) -> void:
        events += 1

    func move(feet: Vector3) -> void:
        player.global_position = feet
        player.moved_cell.emit(feet)


func _check(ok: bool, note: String) -> void:
    if ok:
        print("PASS ", note)
    else:
        _errors += 1
        push_error(note)


func _fixture() -> BrotaFixture:
    var game := BrotaFixture.new()
    var gen := Terrain.new(SEED, 1.0, false, 2)
    game.plan = RootPlan.plan(gen, REGION)
    root.add_child(game)
    var counted := GDScript.new()
    counted.source_code = """
extends "res://scripts/voxel/voxel_world.gd"
var sampled := 0
var edited := 0

func get_block(x: int, y: int, z: int) -> int:
    sampled += 1
    return super.get_block(x, y, z)

func set_block(_x: int, _y: int, _z: int, _id: int, _before_write: Callable = Callable()) -> bool:
    edited += 1
    return false
"""
    if counted.reload() != OK:
        return game
    game.world = counted.new()
    for node: Node in [game.world, game.player, game.stats, game.root_grotto, game.mobs]:
        game.add_child(node)
    game.world.set_process(false)
    game.world.generator = gen
    game.world.seed_value = SEED
    game.world._solid_tbl = Blocks.SOLID
    var center: Vector3i = game.plan.center
    var key := Vector2i(center.x >> 4, center.z >> 4)
    for x in range(key.x - 1, key.x + 2):
        for z in range(key.y - 1, key.y + 2):
            var chunk := Chunk.new(x, z)
            gen.generate_chunk(chunk)
            chunk.state = 1
            chunk.simulating = true
            game.world.chunks[Vector2i(x, z)] = chunk
    game.encounter = load(ENCOUNTER_PATH).new()
    game.add_child(game.encounter)
    game.encounter.setup(game)
    game.root_grotto.interior_entered.emit(REGION, game.plan)
    return game


func _invocation(game: BrotaFixture, feet: Vector3) -> Node3D:
    var room := game.encounter
    if not is_instance_valid(room.marker):
        return null
    game.move(feet)
    var base: Vector3i = room.arena.pedestal
    var focus := Vector3(base) + Vector3(0.5, 0.15, 0.5)
    if not room.use_in_view(focus + Vector3.BACK * 2.0, Vector3.FORWARD, 3.0,
            {"pos": base - Vector3i.UP, "dist": 2.0}):
        return null
    var actor: Node3D = room.boss
    if is_instance_valid(actor):
        actor.set_physics_process(false)
    return actor


func _tick_to(actor: Node3D, phase: StringName, limit: int = 360) -> bool:
    for _i in limit:
        if not is_instance_valid(actor) or actor.is_queued_for_deletion():
            return false
        if actor.phase == phase:
            return true
        actor._physics_process(DT)
    return actor.phase == phase


func _reenter(game: BrotaFixture) -> void:
    game.root_grotto.interior_exited.emit()
    await process_frame
    game.root_grotto.interior_entered.emit(REGION, game.plan)


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    var game := _fixture()
    if is_instance_valid(game.encounter):
        await _scenario(game)
    else:
        _check(false, "instrumentação do controlador")
    game.queue_free()
    await process_frame
    await create_timer(0.15).timeout
    print("BROTA_CUE_CONTROLLER failures=", _errors)
    quit(int(_errors != 0))


func _ticks(frames: int) -> void:
    for _i in frames:
        await physics_frame


func _visible(cue: MeshInstance3D) -> bool:
    return is_instance_valid(cue) and cue.visible


func _travel(cue: MeshInstance3D) -> float:
    return float(cue.material_override.get_shader_parameter("travel"))


func _refuge(game: BrotaFixture, bounds: AABB, from: Vector3) -> Vector3:
    for delta: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
        var feet := from + delta * 2.0
        var at := Vector3i(feet.floor())
        if (bounds.has_point(feet) and Blocks.is_solid_block(game.world.get_block(at.x, at.y - 1, at.z))
                and game.world.get_block(at.x, at.y, at.z) == Ids.AIR
                and game.world.get_block(at.x, at.y + 1, at.z) == Ids.AIR):
            return feet
    return Vector3.INF


func _scenario(game: BrotaFixture) -> void:
    var room := game.encounter
    if not is_instance_valid(room.marker):
        _check(false, "arena natural da Gruta")
        return
    var bounds: AABB = room.arena.bounds
    var at := Vector3(room.arena.boss) + Vector3(0.5, 0.0, 0.5)
    var inside := _target_for(game.world, bounds, at)
    var safe := _refuge(game, bounds, inside)
    var outside := Vector3(bounds.end.x + 0.2, inside.y, inside.z)
    if not safe.is_finite():
        _check(false, "solos secos para impacto e esquiva")
        return

    for name_in_tree: String in ["AvisoDaErupcao", "RaizesDaErupcao"]:
        var cancelled := {"cue": null}
        var actor := _invocation(game, inside)
        if actor == null:
            _check(false, "invocação pelo foco")
            return
        var cut := func(child: Node) -> void:
            if child.name == name_in_tree:
                cancelled.cue = child
                room._drop_boss()
        room.child_entered_tree.connect(cut)
        _tick_to(actor, &"eruption")
        room.child_entered_tree.disconnect(cut)
        _check(room.boss == null and room.warning == null and room.eruption == null
            and room._eruption_tween == null and game.mobs.encounter_actor == null
            and is_instance_valid(cancelled.cue) and not cancelled.cue.visible
            and cancelled.cue.is_queued_for_deletion() and game.player.hits == 0,
            "saída durante add_child descarta %s sem iniciar efeito ou dano" % name_in_tree)
        await _reenter(game)

    var actor := _invocation(game, inside)
    if actor == null:
        _check(false, "novo desafio após os descartes")
        return
    actor.telegraph.emit(inside, actor.ERUPTION_RADIUS, actor.WINDUP_TIME)
    actor.eruption_at.emit(inside, actor.ERUPTION_RADIUS)
    _check(actor.phase == &"idle" and room.warning == null and room.eruption == null,
        "aviso e erupção fora das respectivas fases não alocam efeitos")
    var witness := {"warning": [], "eruption": []}
    actor.telegraph.connect(func(p: Vector3, r: float, d: float) -> void: witness.warning = [p, r, d])
    actor.eruption_at.connect(func(p: Vector3, r: float) -> void: witness.eruption = [p, r])
    if not _tick_to(actor, &"windup") or not _visible(room.warning):
        _check(false, "aviso real da guardiã")
        return
    var cue: MeshInstance3D = room.warning
    var band := cue.mesh
    var circle_clock: Tween = cue._animation
    var locked: Vector3 = witness.warning[0]
    var radius: float = witness.warning[1]
    var duration: float = witness.warning[2]
    _check(locked.is_equal_approx(inside) and is_equal_approx(duration, 1.10)
        and cue.global_position.is_equal_approx(locked + Vector3.UP * 0.035)
        and cue.scale.is_equal_approx(Vector3(radius, 1.0, radius))
        and circle_clock != null and circle_clock.is_valid() and band.get_surface_count() == 1
        and not cue.is_processing() and not cue.is_physics_processing(),
        "círculo usa centro e raio travados e o aviso real de 1,10 s")
    var reads: int = game.world.sampled
    await _ticks(9)
    var travel := _travel(cue)
    var before: float = actor._phase_time
    actor.set_physics_process(true)
    paused = true
    await _ticks(11)
    _check(travel > 0.0 and travel < 1.0 and is_equal_approx(travel, _travel(cue))
        and is_equal_approx(travel, circle_clock.get_total_elapsed_time() / duration)
        and is_equal_approx(before, actor._phase_time) and actor.phase == &"windup" and game.world.sampled == reads,
        "pausa congela o círculo e a preparação reais sem ler voxels")
    paused = false
    await _ticks(4)
    actor.set_physics_process(false)
    _check(_travel(cue) > travel and cue.mesh == band and game.world.sampled == reads,
        "retomada continua o destaque e reaproveita a malha")

    game.move(safe)
    actor.set_physics_process(false)
    if not _tick_to(actor, &"eruption") or not _visible(room.eruption):
        _check(false, "a erupção legítima aparece depois do aviso")
        return
    var roots: MeshInstance3D = room.eruption
    var root_shape := roots.mesh
    var eruption_clock: Tween = room._eruption_tween
    _check(witness.eruption == [locked, radius] and roots.global_position.is_equal_approx(locked)
        and roots.scale.is_equal_approx(Vector3(radius, 0.75, radius)) and not _visible(cue)
        and cue._animation == null and not circle_clock.is_valid()
        and eruption_clock != null and eruption_clock.is_valid() and game.player.hits == 0,
        "a raiz nasce no ponto anunciado apesar da esquiva, desfazendo o círculo")
    await _ticks(3)
    var height := roots.scale.y
    var elapsed := eruption_clock.get_total_elapsed_time()
    actor.set_physics_process(true)
    paused = true
    await _ticks(16)
    _check(height > 0.75 and height <= 1.0 and is_equal_approx(height, roots.scale.y)
        and is_equal_approx(elapsed, eruption_clock.get_total_elapsed_time()) and roots.visible,
        "a raiz congela no alto durante a pausa sem concluir cedo")
    paused = false
    await _ticks(10)
    _check(roots.visible and roots.scale.y < height and roots.mesh == root_shape,
        "a raiz recolhe após a subida original de .07 s")
    await _ticks(13)
    actor.set_physics_process(false)
    _check(not roots.visible and is_equal_approx(roots.scale.y, 0.06) and room._eruption_tween == null
        and not eruption_clock.is_valid() and room.eruption == roots and roots.mesh == root_shape,
        "depois de .27 s de recolhimento, some sem relógio residual ou nova malha")

    game.move(inside)
    actor.set_physics_process(false)
    if not _tick_to(actor, &"windup"):
        _check(false, "novo círculo na mesma luta")
        return
    var hits: int = game.player.hits
    var escape_during_signal := {"seen": false}
    actor.eruption_at.connect(func(_point: Vector3, _radius: float) -> void:
        escape_during_signal.seen = true
        game.move(outside)
    , CONNECT_ONE_SHOT)
    _tick_to(actor, &"eruption")
    _check(escape_during_signal.seen and game.player.hits == hits and room.boss == actor
        and room.warning == cue and room.eruption == roots and not _visible(cue) and not _visible(roots)
        and not actor.is_physics_processing() and room._eruption_tween == null,
        "saída no sinal da erupção, antes do dano, suspende tudo sem descartar as malhas")
    game.move(inside)
    actor.set_physics_process(false)
    if not _tick_to(actor, &"windup"):
        _check(false, "retomada antes de reabrir a erupção")
        return
    _check(room.warning == cue and cue.mesh == band and _travel(cue) <= 0.01,
        "o círculo após retorno reinicia sem realocar")
    var cancel_on_show := func() -> void:
        if roots.visible:
            game.move(outside)
    roots.visibility_changed.connect(cancel_on_show, CONNECT_ONE_SHOT)
    _tick_to(actor, &"eruption")
    _check(not _visible(roots) and not actor.is_physics_processing() and room._eruption_tween == null
        and game.player.hits == hits,
        "retirada síncrona no show não deixa Tween oculto nem acerto")

    game.move(inside)
    actor.set_physics_process(false)
    if not _tick_to(actor, &"windup"):
        _check(false, "aviso antes de trocar dono")
        return
    game.move(safe)
    actor.set_physics_process(false)
    if not _tick_to(actor, &"eruption") or not _visible(roots):
        _check(false, "erupção antes de trocar dono")
        return
    var stale := actor
    var stale_warning := cue
    var stale_roots := roots
    var stale_clock: Tween = room._eruption_tween
    var replacement := {"actor": null, "warning": null, "roots": null}
    stale_roots.visibility_changed.connect(func() -> void:
        if not stale_roots.visible:
            game.move(inside)
            room._summon()
            replacement.actor = room.boss
            replacement.actor.set_physics_process(false)
            _tick_to(replacement.actor, &"windup")
            replacement.warning = room.warning
            game.move(safe)
            replacement.actor.set_physics_process(false)
            _tick_to(replacement.actor, &"eruption")
            replacement.roots = room.eruption
    , CONNECT_ONE_SHOT)
    room._drop_boss()
    actor = replacement.actor
    cue = replacement.warning
    roots = replacement.roots
    if not (is_instance_valid(actor) and is_instance_valid(cue) and is_instance_valid(roots)
            and cue != stale_warning and roots != stale_roots and room.boss == actor
            and room.warning == cue and room.eruption == roots and _visible(roots)
            and stale_warning.is_queued_for_deletion() and stale_roots.is_queued_for_deletion()
            and room._eruption_tween != null and not stale_clock.is_valid() and game.mobs.encounter_actor == actor):
        _check(false, "aposentadoria síncrona não descarta o círculo e a raiz do novo dono")
        return
    _check(true, "aposentadoria síncrona não descarta o círculo e a raiz do novo dono")
    eruption_clock = room._eruption_tween
    stale.telegraph.emit(locked, radius, duration)
    stale.telegraph_cleared.emit()
    stale.eruption_at.emit(inside + Vector3.RIGHT, radius)
    _check(room._eruption_tween == eruption_clock and _visible(roots) and not _visible(cue),
        "sinais tardios do ator anterior não mudam os efeitos atuais")
    if not _tick_to(actor, &"exposed"):
        _check(false, "guarda abre na recuperação original")
        return
    actor.hurt(1000.0, safe)
    _check(actor.hp <= 0.0 and room.warning == null and room.eruption == null and room._eruption_tween == null
        and cue.is_queued_for_deletion() and roots.is_queued_for_deletion()
        and not eruption_clock.is_valid() and game.mobs.encounter_actor == null,
        "vitória encerra aviso e erupção pendente no mesmo evento")
    actor.defeated.emit()
    await process_frame
    _check(game.saves == 1 and game.events == 1 and game.player.hits == 0 and game.world.edited == 0,
        "a vitória registra e salva uma vez, sem dano na esquiva nem edição de solo")
