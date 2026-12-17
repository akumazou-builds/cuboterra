extends "res://tools/bench_vitral.gd"
## Serviço de controle do aviso com ator, arena e sinal originais. Nenhum save.
const CrossSource = preload("res://scripts/entities/vitral_visual.gd")


func _check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ", label)
    super._check(ok, label)


func _step_to(actor: Node3D, phase: StringName, limit: int = 190) -> bool:
    for _i in limit:
        if not is_instance_valid(actor) or actor.is_queued_for_deletion():
            break
        if actor.phase == phase:
            return true
        actor._physics_process(DT)
    return false


func _physics_wait(frames: int) -> void:
    for _i in frames:
        await physics_frame


func _progress(cue: MeshInstance3D) -> float:
    return float(cue.material_override.get_shader_parameter("warning_progress"))


func _take_actor(encounter: Node3D) -> Node3D:
    var actor: Node3D = encounter.boss
    if is_instance_valid(actor):
        actor.set_physics_process(false)
    return actor


func _scenario(game: VitralFixture) -> void:
    var encounter := game.vitral_encounter
    var world := game.world
    game.player.move(CRYSTAL_FEET)
    if not is_instance_valid(encounter.pedestal) or not _invocar(game, encounter.pedestal.global_position):
        _check(false, "invocação real pelo foco da Catedral")
        return
    var actor := _take_actor(encounter)
    var spot := _target(world, encounter.duel_bounds, actor.global_position)
    var suspended := Vector3(encounter.duel_bounds.end.x + 0.15, spot.y, spot.z)
    game.player.move(spot)
    _take_actor(encounter)
    if not _step_to(actor, &"windup") or not _visible_warning(encounter):
        _check(false, "aviso aparece a partir do sinal de preparação real")
        return
    var cue: MeshInstance3D = encounter.warning
    var tween: Tween = cue._animation
    var shape: ArrayMesh = cue.mesh
    var material := cue.material_override
    _check(tween != null and tween.is_running() and is_zero_approx(_progress(cue))
        and shape.get_surface_count() == 1 and not cue.is_processing() and not cue.is_physics_processing(),
        "preparação cria um único relógio de Tween e um lote, sem processo do aviso")
    _check(is_equal_approx(cue.material_override.get_shader_parameter("half_length"), actor.cross_half_length)
        and is_equal_approx(cue.material_override.get_shader_parameter("half_width"), actor.CROSS_HALF_WIDTH)
        and cue.global_position.is_equal_approx(actor.attack_center + Vector3.UP * cue.ABOVE_FLOOR),
        "centro e duas semimedidas vêm do sinal original sem alterar o envelope da cruz")
    var counts: Vector3i = world.counters()
    await _physics_wait(9)
    var progress := _progress(cue)
    _check(progress > 0.0 and progress < 0.3 and tween != null
        and is_equal_approx(progress, tween.get_total_elapsed_time() / actor.WINDUP_TIME)
        and cue.mesh == shape and counts == world.counters(),
        "uniforme usa a duração original do sinal, sem ler terreno ou mudar a cruz")

    paused = true
    await _physics_wait(11)
    _check(is_equal_approx(progress, _progress(cue)) and actor.phase == &"windup",
        "preparação visual congela junto à pausa da árvore")
    paused = false
    await _physics_wait(4)
    _check(_progress(cue) > progress and cue.mesh == shape, "preparação retoma no mesmo aviso")
    _check(_step_to(actor, &"refraction") and encounter.warning == cue and cue.is_visible_in_tree()
        and cue._animation == null and not tween.is_valid() and cue.mesh == shape
        and cue.material_override != material and cue.material_override.get_shader_parameter("refraction") == true,
        "refração fixa troca só o material e extingue o relógio no mesmo nó")
    _check(_step_to(actor, &"exposed") and encounter.warning == cue and not cue.visible
        and cue._animation == null, "a janela aberta limpa a faixa sem realocar o nó")

    if not _step_to(actor, &"windup"):
        _check(false, "segunda preparação reproduzível")
        return
    tween = cue._animation
    game.player.move(suspended)
    _check(encounter.boss == actor and encounter.warning == cue and not cue.visible
        and cue._animation == null and not tween.is_valid() and not actor.is_physics_processing(),
        "sair do duelo mata o Tween e suspende o chefe sem descartar o aviso")
    await _physics_wait(12)
    game.player.move(spot)
    _take_actor(encounter)
    _check(_step_to(actor, &"windup") and encounter.warning == cue and _progress(cue) <= 0.01,
        "retorno reusa a mesma malha e reinicia só o novo aviso")
    tween = cue._animation
    var chunk_key := Vector2i(floori(spot.x) >> 4, floori(spot.z) >> 4)
    world.simulation_deactivated.emit(chunk_key)
    _check(encounter.warning == null and encounter.boss == null and not cue.visible
        and not tween.is_valid() and game.mobs.encounter_actor == null,
        "perder o chunk cancela e descarta efeitos do duelo antes do próximo quadro")
    await process_frame
    world.simulation_activated.emit(chunk_key)
    if encounter.arena.is_empty():
        _check(false, "arena original restaurada após reativar o chunk")
        return

    var retired := {"cue": null}
    var remove_during_add := func(child: Node) -> void:
        if child is CrossSource.CrossVisual:
            retired.cue = child
            encounter._remove_boss()
    encounter.child_entered_tree.connect(remove_during_add)
    encounter._summon()
    actor = _take_actor(encounter)
    _step_to(actor, &"windup")
    encounter.child_entered_tree.disconnect(remove_during_add)
    _check(encounter.boss == null and encounter.warning == null and is_instance_valid(retired.cue)
        and retired.cue.is_queued_for_deletion() and not retired.cue.visible and retired.cue._animation == null,
        "retirada no próprio add_child não exibe nem agenda o aviso de ator já descartado")
    await process_frame

    var withdraw_on_show := func(child: Node) -> void:
        if child is CrossSource.CrossVisual:
            child.visibility_changed.connect(func() -> void:
                if child.visible:
                    game.player.move(suspended)
            , CONNECT_ONE_SHOT)
    encounter.child_entered_tree.connect(withdraw_on_show)
    encounter._summon()
    actor = _take_actor(encounter)
    _step_to(actor, &"windup")
    encounter.child_entered_tree.disconnect(withdraw_on_show)
    cue = encounter.warning
    _check(is_instance_valid(cue) and not cue.visible and cue._animation == null
        and not actor.is_physics_processing(),
        "retirada no visibility_changed oculta o aviso e também mata seu Tween")

    game.player.move(spot)
    _take_actor(encounter)
    if not _step_to(actor, &"windup"):
        _check(false, "preparação após retirada reentrante")
        return
    var stale := _boss_script.new() as Node3D
    var active_paint := cue.material_override
    var active_clock: Tween = cue._animation
    encounter._on_phase_changed(&"dead", stale)
    encounter._show_refraction(actor.global_position, 2.0, 0.6, stale)
    stale.free()
    _check(cue.visible and cue._animation == active_clock and cue.material_override == active_paint
        and cue.material_override.get_shader_parameter("refraction") == false,
        "limpeza e refração de outro ator não alteram o aviso novo")
    if not _step_to(actor, &"exposed"):
        _check(false, "janela de vitória após retomada")
        return
    actor.hurt(1000.0, spot)
    _check(encounter.warning == null and cue.is_queued_for_deletion() and not cue.visible
        and cue._animation == null and game.mobs.encounter_actor == null,
        "vitória remove a faixa e o registro sem interromper a queda finita")
    await process_frame
    _check(game.saves == 1 and game.events == 1, "aviso animado não adiciona save nem evento de combate")
