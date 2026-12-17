extends "res://tools/bench_ardelume.gd"
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/check_ardelume_cue_controller.gd
## Controlador e ataque reais em chunks gerados, sem save.
const FanSource = preload("res://scripts/entities/ardelume_visual.gd")
const CueIds = preload("res://scripts/core/ids.gd")


func _check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ", label)
    super._check(ok, label)


func _ember_fixture(saved: Dictionary) -> EmberFixture:
    # Só a ação explícita de mineração do teste pode escrever no chunk.
    _world_script.source_code += """
func fixture_edit(at: Vector3i, id: int) -> bool:
    return super.set_block(at.x, at.y, at.z, id)
"""
    if _world_script.reload() != OK:
        _check(false, "instrumentação de edição")
    return super._ember_fixture(saved)


func _tick_to(actor: Node3D, phase: StringName, budget: int = 380) -> bool:
    for _i in budget:
        if not is_instance_valid(actor) or actor.is_queued_for_deletion():
            return false
        if actor.phase == phase:
            return true
        actor._physics_process(DT)
    return actor.phase == phase


func _wait_for_fan_tween(ticks: int) -> void:
    for _i in ticks:
        await physics_frame


func _fan_param(cue: MeshInstance3D, uniform_name: String) -> Variant:
    return cue.material_override.get_shader_parameter(uniform_name)


func _fan_cleared(cue: MeshInstance3D) -> bool:
    return is_instance_valid(cue) and not cue.visible and cue._animation == null


func _activate_at(game: EmberFixture, facing: Vector3) -> Node3D:
    if not _activate_ember(game):
        return null
    game.player.move(facing)
    var actor: Node3D = game.ardelume_encounter.boss
    actor.set_physics_process(false)
    return actor


func _exercise_ember(game: EmberFixture) -> void:
    var system := game.ardelume_encounter
    var world := game.world
    var first_feet := FURNACE_ENTRY
    game.player.move(first_feet, true)
    if not is_instance_valid(system.pedestal):
        _check(false, "altar da Fornalha natural")
        return
    var arena: Dictionary = system.arena
    var safe := Vector3(arena.attack_positions[0]) + Vector3.UP * 0.001
    var suspended := _outside_arena(game, system.duel_bounds, safe)
    var origin: Vector3 = arena.fan_origin
    var axis: Vector3 = arena.fan_axis
    var reach: float = arena.fan_range
    var angle: float = arena.fan_half_angle
    var actor := _activate_at(game, safe)
    if actor == null:
        _check(false, "invocação real via foco")
        return

    actor.telegraph.emit(origin, axis, reach, angle, actor.WINDUP_TIME)
    _check(actor.phase == &"idle" and system.warning == null,
        "telegraph fora de windup não cria aviso nem relógio")
    var retired := {"cue": null}
    var withdraw := func(child: Node) -> void:
        if child is FanSource.FanVisual:
            retired.cue = child
            system._remove_boss()
    system.child_entered_tree.connect(withdraw)
    _tick_to(actor, &"windup")
    system.child_entered_tree.disconnect(withdraw)
    _check(system.boss == null and system.warning == null and _fan_cleared(retired.cue)
        and retired.cue.is_queued_for_deletion() and game.mobs.encounter_actor == null,
        "saída síncrona no add_child descarta o aviso antes de agendar o Tween")
    game.player.move(first_feet + Vector3.UP * 64.0, true)
    await process_frame
    game.player.move(first_feet, true)

    var pending := {"entered": false}
    var cycle_on_add := func(child: Node) -> void:
        if child is FanSource.FanVisual:
            pending.entered = true
            game.player.move(suspended)
            game.player.move(safe)
    system.child_entered_tree.connect(cycle_on_add)
    actor = _activate_at(game, safe)
    if actor == null:
        _check(false, "reinvocação após saída")
        return
    actor._physics_process(DT)
    system.child_entered_tree.disconnect(cycle_on_add)
    var cue: MeshInstance3D = system.warning
    _check(pending.entered and actor.phase == &"idle" and system.boss == actor and _fan_cleared(cue),
        "sair e voltar dentro de add_child não exibe o aviso da ativação anterior")
    actor.set_physics_process(false)

    var observed := {"warning": [], "front": [], "mesh_ids": {}, "node_ids": {}}
    actor.telegraph.connect(func(at: Vector3, dir: Vector3, r: float, a: float, t: float) -> void:
        observed.warning = [at, dir, r, a, t])
    actor.sweep_advanced.connect(func(at: Vector3, dir: Vector3, i: float, o: float, a: float, p: float) -> void:
        observed.front = [at, dir, i, o, a, p])
    if not _tick_to(actor, &"windup") or not _overlay_visible(system):
        _check(false, "preparação real depois do retorno")
        return
    var prep_mesh: ArrayMesh = cue.mesh
    var paint := cue.material_override
    var clock: Tween = cue._animation
    _check(system.warning == cue and clock != null and clock.is_valid()
        and _fan_geometry(system, observed.warning, [], observed.node_ids, observed.mesh_ids)
        and is_equal_approx(observed.warning[4], actor.WINDUP_TIME)
        and _fan_param(cue, "crest") != true and not cue.is_processing() and not cue.is_physics_processing(),
        "leque usa a origem, eixo, alcance, ângulo e duração originais em uma superfície sem processo")
    actor.sweep_advanced.emit(origin, axis, 0.15, reach, angle, 0.83)
    _check(cue._animation == clock and cue.mesh == prep_mesh and _fan_param(cue, "crest") != true,
        "sweep fora de sua fase não encerra o aviso verdadeiro")

    var before: Vector3i = world.counters()
    await _wait_for_fan_tween(9)
    var travel: float = _fan_param(cue, "travel")
    actor.set_physics_process(true)
    var remaining: float = actor._remaining
    paused = true
    await _wait_for_fan_tween(12)
    _check(travel > 0.0 and travel < 1.0 and is_equal_approx(travel, _fan_param(cue, "travel"))
        and is_equal_approx(travel, clock.get_total_elapsed_time() / observed.warning[4])
        and actor.phase == &"windup" and is_equal_approx(remaining, actor._remaining)
        and cue._animation == clock and world.counters() == before,
        "relógio do aviso e preparação do ator congelam juntos sem consultas na pausa")
    paused = false
    await _wait_for_fan_tween(5)
    actor.set_physics_process(false)
    _check(_fan_param(cue, "travel") > travel and cue.mesh == prep_mesh and world.counters() == before,
        "retomada avança o brilho na mesma malha sem ler terreno")

    if not _tick_to(actor, &"sweep") or not _overlay_visible(system):
        _check(false, "a frente nasce depois da preparação")
        return
    var front_mesh: ArrayMesh = cue.mesh
    var valid: bool = (system.warning == cue and cue.material_override == paint and front_mesh != prep_mesh
        and not clock.is_valid() and cue._animation == null and _fan_param(cue, "crest") == true
        and _fan_geometry(system, observed.warning, observed.front, observed.node_ids, observed.mesh_ids))
    var last: float = _fan_param(cue, "travel")
    actor.telegraph.emit(origin, axis, reach, angle, actor.WINDUP_TIME)
    _check(cue._animation == null and cue.mesh == front_mesh and is_equal_approx(last, _fan_param(cue, "travel")),
        "telegraph atrasado não reinicia o aviso durante a frente real")
    for _i in 20:
        actor._physics_process(DT)
        var now: float = _fan_param(cue, "travel")
        valid = (valid and _fan_geometry(system, observed.warning, observed.front, observed.node_ids, observed.mesh_ids)
            and cue.mesh == front_mesh and cue._animation == null and now >= last)
        last = now
    _check(valid and observed.node_ids.size() == 1 and observed.mesh_ids.size() == 2 and last < 1.0,
        "cada avanço real atualiza apenas semimedidas e progresso, sem Tween ou malha nova")
    _check(_tick_to(actor, &"exposed") and system.warning == cue and _fan_cleared(cue),
        "guarda aberta limpa a frente sem criar outro nó")

    if not _tick_to(actor, &"windup") or not _overlay_visible(system):
        _check(false, "novo aviso antes de suspender")
        return
    clock = cue._animation
    game.player.move(suspended)
    _check(system.boss == actor and system.warning == cue and _fan_cleared(cue) and not clock.is_valid()
        and not actor.is_physics_processing() and world.contacts.locations.is_empty(),
        "sair só do duelo cancela Tween e contato, preservando o nó escondido")
    game.player.move(safe)
    actor.set_physics_process(false)
    var leave_on_show := func() -> void:
        if cue.visible:
            game.player.move(suspended)
    cue.visibility_changed.connect(leave_on_show, CONNECT_ONE_SHOT)
    actor._physics_process(DT)
    _check(system.boss == actor and _fan_cleared(cue) and not actor.is_physics_processing(),
        "retirada síncrona no show cancela o relógio que acabou de nascer")
    game.player.move(safe)
    actor.set_physics_process(false)
    if not _tick_to(actor, &"windup") or not _overlay_visible(system):
        _check(false, "volta ao duelo recupera o aviso")
        return
    _check(system.warning == cue and cue.mesh == prep_mesh and _fan_param(cue, "travel") <= 0.01,
        "retomada recria apenas o relógio e usa o mesmo setor")

    clock = cue._animation
    var at := Vector3i(origin.floor()) + Vector3i.DOWN
    var original_id: int = world.get_block(at.x, at.y, at.z)
    var mined: bool = world.fixture_edit(at, CueIds.AIR)
    _check(mined and system.boss == null and system.warning == null and _fan_cleared(cue)
        and not clock.is_valid() and cue.is_queued_for_deletion() and game.mobs.encounter_actor == null,
        "mineração do apoio natural invalida o aviso e o ator no mesmo evento")
    var restored: bool = world.fixture_edit(at, original_id)
    await process_frame
    actor = _activate_at(game, safe)
    if not restored or actor == null or not _tick_to(actor, &"windup"):
        _check(false, "restauração do apoio permite novo desafio")
        return
    cue = system.warning
    clock = cue._animation
    var key := Vector2i(at.x >> 4, at.z >> 4)
    world.stream(key, false)
    _check(system.boss == null and system.warning == null and _fan_cleared(cue)
        and not clock.is_valid() and game.mobs.encounter_actor == null,
        "desativar o chunk certificado solta o efeito sem aguardar o próximo quadro")
    await process_frame
    world.stream(key, true)
    actor = _activate_at(game, safe)
    if actor == null or not _tick_to(actor, &"windup"):
        _check(false, "reativar o chunk permite nova preparação")
        return

    var stale_actor := actor
    var stale_cue: MeshInstance3D = system.warning
    var stale_clock: Tween = stale_cue._animation
    var replacement := {"actor": null, "cue": null}
    stale_cue.visibility_changed.connect(func() -> void:
        if not stale_cue.visible:
            system._summon()
            replacement.actor = system.boss
            replacement.actor.set_physics_process(false)
            _tick_to(replacement.actor, &"windup")
            replacement.cue = system.warning
    , CONNECT_ONE_SHOT)
    system._remove_boss()
    actor = replacement.actor
    cue = replacement.cue
    if not (is_instance_valid(actor) and is_instance_valid(cue) and cue != stale_cue
            and system.boss == actor and system.warning == cue and _overlay_visible(system)
            and _fan_cleared(stale_cue) and stale_cue.is_queued_for_deletion() and not stale_clock.is_valid()
            and world.contacts.locations.size() == 1 and game.mobs.encounter_actor == actor):
        _check(false, "esconder o antigo aviso não descarta o novo dono reentrante")
        return
    _check(true, "esconder o antigo aviso não descarta o novo dono reentrante")
    clock = cue._animation
    stale_actor.telegraph.emit(origin, axis, reach, angle, stale_actor.WINDUP_TIME)
    stale_actor.sweep_advanced.emit(origin, axis, 0.18, reach, angle, 0.72)
    stale_actor.cleared.emit()
    _check(_overlay_visible(system) and cue._animation == clock and clock.is_valid()
        and cue.mesh == prep_mesh and _fan_param(cue, "crest") != true,
        "sinais tardios de outro ator não alteram o leque novo")

    await process_frame
    if not _tick_to(actor, &"exposed"):
        _check(false, "encontro novo abre a guarda naturalmente")
        return
    actor.hurt(1000.0, safe)
    _check(actor.hp <= 0.0 and system.warning == null and _fan_cleared(cue) and cue.is_queued_for_deletion()
        and game.mobs.encounter_actor == null, "vitória descarta o aviso antes da queda")
    await process_frame
    _check(game.saves == 1 and game.events == 1 and game.player.hits == 0 and world.desired_writes == 0,
        "nenhum dano na esquiva, nem terreno/registro extra por causa do aviso")
