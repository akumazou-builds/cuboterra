extends "res://tools/bench_ferrum.gd"
## Sinais do controlador e ator reais sobre chunks gerados, sem saves.
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/check_ferrum_cue_controller.gd
const FerrumCue = preload("res://scripts/entities/ferrum_visual.gd")
const CueIds = preload("res://scripts/core/ids.gd")


func _check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ", label)
    super._check(ok, label)


func _iron_fixture(saved: Dictionary) -> FerrumFixture:
    # O bench conta/bloqueia gravações de produção. Só este comando
    # explícito da fixture usa set_block real sobre chunks descartáveis.
    _world_script.source_code += """
func fixture_edit(at: Vector3i, id: int) -> bool:
    return super.set_block(at.x, at.y, at.z, id)
"""
    if _world_script.reload() != OK:
        _check(false, "instrumentação da edição de solo")
    return super._iron_fixture(saved)


func _advance(actor: Node3D, reached: Callable, limit: int = 360) -> bool:
    for _i in limit:
        if reached.call():
            return true
        if not is_instance_valid(actor) or actor.is_queued_for_deletion():
            return false
        actor._physics_process(DT)
    return bool(reached.call())


func _ticks_for_cue(frames: int) -> void:
    for _i in frames:
        await physics_frame


func _ready_cue(encounter: Node3D) -> bool:
    return _overlay_visible(encounter) and encounter.warning.next_index == 0


func _cleared_cue(cue: MeshInstance3D) -> bool:
    return (is_instance_valid(cue) and not cue.visible and cue._animation == null
        and cue._current == -1 and cue.next_index == -1 and is_zero_approx(cue.impact_fade))


func _summon_from_altar(game: FerrumFixture, safe: Vector3) -> Node3D:
    if not _activate_ferrum(game):
        return null
    game.player.move(safe)
    var actor: Node3D = game.ferrum_encounter.boss
    actor.set_physics_process(false)
    return actor


func _exercise_ferrum(game: FerrumFixture) -> void:
    var encounter := game.ferrum_encounter
    var world := game.world
    game.player.move(RUST_FEET, true)
    var safe_spots := _certified_safe_cells(world, encounter.arena)
    if safe_spots.is_empty() or not is_instance_valid(encounter.pedestal):
        _check(false, "patamar natural e altar")
        return
    var safe := safe_spots[0]
    var suspended := Vector3(encounter.duel_bounds.end.x + 0.15, safe.y, safe.z)
    var retired := {"cue": null}
    var remove_on_add := func(child: Node) -> void:
        if child is FerrumCue.PatternVisual:
            retired.cue = child
            encounter._remove_boss()
    encounter.child_entered_tree.connect(remove_on_add)
    var actor := _summon_from_altar(game, safe)
    if actor == null:
        _check(false, "invocação via foco em Ferruginosas")
        return
    _advance(actor, func() -> bool: return actor.phase == &"windup")
    encounter.child_entered_tree.disconnect(remove_on_add)
    _check(encounter.boss == null and encounter.warning == null and _cleared_cue(retired.cue)
        and retired.cue.is_queued_for_deletion() and game.mobs.encounter_actor == null,
        "saída no add_child cancela e descarta as placas do ator removido")
    game.player.move(RUST_FEET + Vector3.UP * 64.0, true)
    await process_frame
    game.player.move(RUST_FEET, true)

    var reentrant := {"seen": false}
    var suspend_on_add := func(child: Node) -> void:
        if child is FerrumCue.PatternVisual:
            reentrant.seen = true
            game.player.move(suspended)
            game.player.move(safe)
    encounter.child_entered_tree.connect(suspend_on_add)
    actor = _summon_from_altar(game, safe)
    if actor == null:
        _check(false, "reentrada na galeria disponível")
        return
    _advance(actor, func() -> bool: return reentrant.seen)
    encounter.child_entered_tree.disconnect(suspend_on_add)
    var cue: MeshInstance3D = encounter.warning
    _check(actor.phase == &"idle" and encounter.boss == actor and _cleared_cue(cue),
        "sair e retornar no mesmo sinal não exibe a preparação antiga")
    actor.set_physics_process(false)

    var declared := {"points": PackedVector3Array(), "radius": 0.0, "duration": 0.0, "spacing": 0.0}
    var strikes: Array[int] = []
    actor.telegraph.connect(func(p: PackedVector3Array, radius: float, duration: float, spacing: float) -> void:
        declared.points = p
        declared.radius = radius
        declared.duration = duration
        declared.spacing = spacing)
    actor.impact_at.connect(func(index: int, _point: Vector3, _radius: float) -> void: strikes.append(index))
    if not _advance(actor, func() -> bool: return _ready_cue(encounter)):
        _check(false, "preparação real deu origem às placas")
        return
    var shape := cue.mesh
    _check(encounter.warning == cue and _warning_discs_match(cue, declared.points, declared.radius)
        and is_equal_approx(declared.duration, actor.WINDUP_TIME)
        and is_equal_approx(declared.spacing, actor.PULSE_SPACING)
        and cue._current == -1 and cue._animation == null and not cue.is_processing()
        and not cue.is_physics_processing(),
        "primeira placa indicada sem segundo nó/tick e com os três discos do sinal real")

    if not _advance(actor, func() -> bool: return strikes.size() == 1):
        _check(false, "primeiro impacto do ator")
        return
    var clock: Tween = cue._animation
    _check(strikes == [0] and cue._current == 0 and cue.next_index == 1 and clock != null
        and clock.is_valid() and is_equal_approx(cue.impact_fade, 1.0) and cue.mesh == shape,
        "primeiro impacto só avança uma placa e inicia um fade na mesma malha")
    var counts: Vector3i = world.counters()
    await _ticks_for_cue(3)
    var fade: float = cue.impact_fade
    paused = true
    await _ticks_for_cue(12)
    _check(fade > 0.0 and fade < 1.0 and is_equal_approx(cue.impact_fade, fade)
        and cue._animation == clock and strikes == [0] and world.counters() == counts,
        "pausa congela o brilho sem mudar ordem nem ler o mundo")
    paused = false
    await _ticks_for_cue(12)
    _check(cue._animation == null and not clock.is_valid() and is_zero_approx(cue.impact_fade)
        and cue._current == 0 and cue.next_index == 1 and world.counters() == counts,
        "retomada conclui só o fade, sem antecipar o próximo impacto")
    _check(_advance(actor, func() -> bool: return strikes.size() == 2) and cue._current == 1
        and cue.next_index == 2 and cue.mesh == shape and cue._animation != null,
        "segundo impacto autêntico avança à terceira placa")
    _check(_advance(actor, func() -> bool: return strikes.size() == 3) and strikes == [0, 1, 2]
        and cue._current == 2 and cue.next_index == -1 and cue.mesh == shape,
        "terceiro impacto conclui a ordem sem quarto alvo")
    _check(_advance(actor, func() -> bool: return actor.phase == &"exposed")
        and encounter.warning == cue and _cleared_cue(cue),
        "abertura esconde as placas e cancela qualquer Tween ainda pendente")
    if not _advance(actor, func() -> bool: return strikes.size() == 4):
        _check(false, "um segundo ciclo reutiliza o aviso")
        return

    clock = cue._animation
    game.player.move(suspended)
    _check(encounter.boss == actor and encounter.warning == cue and not actor.is_physics_processing()
        and _cleared_cue(cue) and clock != null and not clock.is_valid(),
        "suspender durante o impacto mata o fade e retém o nó escondido")
    game.player.move(safe)
    actor.set_physics_process(false)
    _check(_advance(actor, func() -> bool: return _ready_cue(encounter))
        and cue.mesh == shape and cue._current == -1,
        "volta à arena reabre o aviso do zero usando a mesma malha")

    var at := Vector3i(Vector3(declared.points[0]).floor()) + Vector3i.DOWN
    var original_id: int = world.get_block(at.x, at.y, at.z)
    var mined: bool = world.fixture_edit(at, CueIds.AIR)
    _check(mined and encounter.warning == null and encounter.boss == null and _cleared_cue(cue)
        and cue.is_queued_for_deletion() and game.mobs.encounter_actor == null,
        "minerar o piso certificado invalida o duelo e descarta todas as placas")
    var restored: bool = world.fixture_edit(at, original_id)
    await process_frame

    actor = _summon_from_altar(game, safe)
    if not restored or actor == null or not _advance(actor, func() -> bool: return _ready_cue(encounter)):
        _check(false, "piso restaurado permite começar nova preparação")
        return
    cue = encounter.warning
    var stale_actor := actor
    var stale_cue := cue
    var replacement := {"actor": null, "cue": null}
    stale_cue.visibility_changed.connect(func() -> void:
        if not stale_cue.visible:
            # Estresse síncrono: outra invocação antes do retorno da remoção.
            encounter._summon()
            replacement.actor = encounter.boss
            replacement.actor.set_physics_process(false)
            _advance(replacement.actor, func() -> bool: return replacement.actor.phase == &"windup")
            replacement.cue = encounter.warning
    , CONNECT_ONE_SHOT)
    encounter._remove_boss()
    actor = replacement.actor
    cue = replacement.cue
    if not (is_instance_valid(actor) and is_instance_valid(cue) and cue != stale_cue
            and encounter.boss == actor and encounter.warning == cue and _ready_cue(encounter)
            and _cleared_cue(stale_cue) and stale_cue.is_queued_for_deletion()
            and game.mobs.encounter_actor == actor and world.contacts.locations.size() == 1):
        _check(false, "limpeza síncrona preserva um novo dono e descarta só as placas antigas")
        return
    _check(true, "limpeza síncrona preserva um novo dono e descarta só as placas antigas")
    stale_actor.impact_at.emit(0, cue._points[0], cue._radius)
    stale_actor.telegraph.emit(cue._points, cue._radius, actor.WINDUP_TIME, actor.PULSE_SPACING)
    stale_actor.cleared.emit()
    _check(_ready_cue(encounter) and cue._animation == null and cue._current == -1,
        "sinais tardios de outro ator não alteram as placas novas")
    await process_frame
    if not _advance(actor, func() -> bool: return actor.phase == &"exposed"):
        _check(false, "guarda abriu depois dos três pulsos")
        return
    actor.hurt(1000.0, safe)
    _check(actor.hp <= 0.0 and encounter.warning == null and _cleared_cue(cue)
        and cue.is_queued_for_deletion() and game.mobs.encounter_actor == null,
        "derrota descarta as placas e libera slot antes da queda")
    await process_frame
    _check(game.saves == 1 and game.events == 1 and game.player.hits == 0 and world.desired_writes == 0,
        "o efeito não altera dano da esquiva, eventos ou número de gravações")
