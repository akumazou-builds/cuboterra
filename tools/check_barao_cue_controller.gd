extends "res://tools/bench_barao.gd"
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/check_barao_cue_controller.gd
## Bacia gerada, ator/controlador reais e perfil descartável, sem saves.
const WaveCue = preload("res://scripts/entities/barao_visual.gd")
const CueIds = preload("res://scripts/core/ids.gd")


func _check(ok: bool, label: String) -> void:
    if ok:
        print("PASS ", label)
    super._check(ok, label)


func _wet_fixture(saved: Dictionary) -> BaronFixture:
    # A rotina real de edição fica disponível só para retirar/repor a fonte
    # desta fixture. Chamadas de produção continuam bloqueadas e contadas.
    _world_script.source_code += """
func fixture_edit(at: Vector3i, id: int) -> bool:
    return super.set_block(at.x, at.y, at.z, id)
"""
    if _world_script.reload() != OK:
        _check(false, "instrumentação da edição de água")
    return super._wet_fixture(saved)


func _seek_phase(actor: Node3D, phase: StringName, limit: int = 360) -> bool:
    for _i in limit:
        if not is_instance_valid(actor) or actor.is_queued_for_deletion():
            return false
        if actor.phase == phase:
            return true
        actor._physics_process(DT)
    return actor.phase == phase


func _settle_clock(ticks: int) -> void:
    for _i in ticks:
        await physics_frame


func _cleared_wave_cue(cue: MeshInstance3D) -> bool:
    return is_instance_valid(cue) and not cue.visible and cue._animation == null


func _shader_param(cue: MeshInstance3D, key: String) -> Variant:
    return cue.material_override.get_shader_parameter(key)


func _activate_from(game: BaronFixture, feet: Vector3) -> Node3D:
    if not _activate_baron(game):
        return null
    game.player.move(feet)
    var actor: Node3D = game.barao_encounter.boss
    actor.set_physics_process(false)
    return actor


func _exercise_baron(game: BaronFixture) -> void:
    var system := game.barao_encounter
    var world := game.world
    game.player.move(LAKE_SHORE, true)
    if not is_instance_valid(system.pedestal):
        _check(false, "lago gerado e altar real")
        return
    var bounds: AABB = system.duel_bounds
    var arena: Dictionary = system.arena
    var dry_safe := LAKE_SHORE
    var suspend_at := Vector3(bounds.end.x + 0.18, dry_safe.y, dry_safe.z)
    var launch: Vector3 = arena.wave_from
    var axis: Vector3 = launch.direction_to(arena.wave_to)
    var length: float = launch.distance_to(arena.wave_to)
    var width: float = arena.half_width
    var actor := _activate_from(game, dry_safe)
    if actor == null:
        _check(false, "invocação pela mira")
        return

    actor.telegraph.emit(launch, axis, length, width, actor.WINDUP_TIME)
    _check(actor.phase == &"idle" and system.warning == null, "telegraph fora de windup não cria faixa")
    var retired := {"cue": null}
    var retire_on_add := func(child: Node) -> void:
        if child is WaveCue.WaveVisual:
            retired.cue = child
            system._remove_boss()
    system.child_entered_tree.connect(retire_on_add)
    _seek_phase(actor, &"windup")
    system.child_entered_tree.disconnect(retire_on_add)
    _check(system.boss == null and system.warning == null and _cleared_wave_cue(retired.cue)
        and retired.cue.is_queued_for_deletion() and game.mobs.encounter_actor == null,
        "sair durante a criação não agenda animação nem deixa a faixa antiga")
    game.player.move(LAKE_SHORE + Vector3.UP * 64.0, true)
    await process_frame
    game.player.move(LAKE_SHORE, true)

    var round_trip := {"seen": false}
    var suspend_on_add := func(child: Node) -> void:
        if child is WaveCue.WaveVisual:
            round_trip.seen = true
            game.player.move(suspend_at)
            game.player.move(dry_safe)
    system.child_entered_tree.connect(suspend_on_add)
    actor = _activate_from(game, dry_safe)
    if actor == null:
        _check(false, "reinvocação legítima após sair do lago")
        return
    actor._physics_process(DT)
    system.child_entered_tree.disconnect(suspend_on_add)
    var cue: MeshInstance3D = system.warning
    _check(round_trip.seen and actor.phase == &"idle" and system.boss == actor and _cleared_wave_cue(cue),
        "sair e retornar no mesmo add_child invalida só a preparação anterior")
    actor.set_physics_process(false)

    var observed := {"warning": [], "crest": []}
    actor.telegraph.connect(func(s: Vector3, a: Vector3, l: float, w: float, seconds: float) -> void:
        observed.warning = [s, a, l, w, seconds])
    actor.crest_advanced.connect(func(c: Vector3, a: Vector3, w: float, d: float, p: float) -> void:
        observed.crest = [c, a, w, d, p])
    if not _seek_phase(actor, &"windup") or not _wave_visible(system):
        _check(false, "faixa baseada no primeiro telegraph legítimo")
        return
    var band: ArrayMesh = cue.mesh
    var paint := cue.material_override
    var clock: Tween = cue._animation
    var declared: Array = observed.warning
    _check(system.warning == cue and clock != null and clock.is_valid() and declared.size() == 5
        and is_equal_approx(declared[4], 1.16) and _shader_param(cue, "crest") != true
        and _matches_visual(system, declared[0], declared[1], declared[3], declared[2], false)
        and band.get_surface_count() == 1 and not cue.is_processing() and not cue.is_physics_processing(),
        "mesma faixa, direção, comprimento e largura do aviso real de 1,16 s, sem tick próprio")
    actor.crest_advanced.emit(launch, axis, width, actor.WAVE_HALF_DEPTH, 0.97)
    _check(cue.mesh == band and cue._animation == clock and _shader_param(cue, "crest") != true,
        "crista atrasada na preparação não cancela a faixa legítima")
    var counts: Vector3i = world.counters()
    await _settle_clock(11)
    var progress: float = _shader_param(cue, "travel")
    var remaining: float = actor._remaining
    actor.set_physics_process(true)
    paused = true
    await _settle_clock(12)
    _check(progress > 0.0 and progress < 1.0 and is_equal_approx(progress, clock.get_total_elapsed_time() / declared[4])
        and is_equal_approx(progress, _shader_param(cue, "travel")) and is_equal_approx(remaining, actor._remaining)
        and actor.phase == &"windup" and world.counters() == counts,
        "preparação do chefe e Tween de 1,16 s congelam juntos, sem consultas novas")
    paused = false
    await _settle_clock(5)
    actor.set_physics_process(false)
    _check(_shader_param(cue, "travel") > progress and cue.mesh == band and world.counters() == counts,
        "retomada continua no mesmo aviso")

    if not _seek_phase(actor, &"wave") or not _wave_visible(system):
        _check(false, "crista nasce do sinal real")
        return
    var crest: ArrayMesh = cue.mesh
    var front: Array = observed.crest
    var crest_ok: bool = (system.warning == cue and cue.material_override == paint and crest != band
        and cue._animation == null and not clock.is_valid() and _shader_param(cue, "crest") == true
        and _matches_visual(system, front[0], front[1], front[2], front[3], true))
    var last: float = _shader_param(cue, "travel")
    actor.telegraph.emit(declared[0], declared[1], declared[2], declared[3], declared[4])
    _check(cue.mesh == crest and cue._animation == null and is_equal_approx(last, _shader_param(cue, "travel")),
        "telegraph atrasado durante a onda não recria Tween")
    for _i in 20:
        actor._physics_process(DT)
        front = observed.crest
        var now: float = _shader_param(cue, "travel")
        crest_ok = (crest_ok and _matches_visual(system, front[0], front[1], front[2], front[3], true)
            and cue.mesh == crest and cue._animation == null and is_equal_approx(now, front[4]) and now >= last)
        last = now
    _check(crest_ok and last < 1.0 and crest.get_surface_count() == 1,
        "avanços mantêm caixa da crista, uma malha e progresso físico sem Tween extra")
    _check(_seek_phase(actor, &"exposed") and system.warning == cue and _cleared_wave_cue(cue),
        "fim da onda limpa as marcas antes de abrir a guarda")

    var wet_feet := launch - Vector3.UP * 0.30
    var left_on_crest := {"seen": false}
    var hits: int = game.player.hits
    game.player.move(wet_feet)
    actor.set_physics_process(false)
    actor.crest_advanced.connect(func(_c: Vector3, _a: Vector3, _w: float, _d: float, _p: float) -> void:
        left_on_crest.seen = true
        game.player.move(suspend_at)
    , CONNECT_ONE_SHOT)
    _seek_phase(actor, &"wave")
    _check(_wet_under(world, wet_feet) and left_on_crest.seen and game.player.hits == hits
        and system.boss == actor and system.warning == cue and _cleared_wave_cue(cue)
        and not actor.is_physics_processing() and world.contacts.locations.is_empty(),
        "sair no sinal da crista, a partir da água atingível, cancela efeito e dano no mesmo passo")
    game.player.move(dry_safe)
    actor.set_physics_process(false)
    if not _seek_phase(actor, &"windup") or not _wave_visible(system):
        _check(false, "retomar depois da retirada na crista")
        return
    clock = cue._animation
    _check(system.warning == cue and cue.mesh == band and clock != null and clock.is_valid()
        and _shader_param(cue, "travel") <= 0.01, "reentrada reutiliza o mesmo nó e reinicia só a nova preparação")
    game.player.move(suspend_at)
    _check(_cleared_wave_cue(cue) and not clock.is_valid() and not actor.is_physics_processing(),
        "suspensão no aquecimento invalida o Tween no mesmo evento")
    game.player.move(dry_safe)
    actor.set_physics_process(false)
    if not _seek_phase(actor, &"windup") or not _wave_visible(system):
        _check(false, "preparação antes de editar fonte")
        return

    clock = cue._animation
    var source := Vector3i(wet_feet.floor())
    var old: int = world.get_block(source.x, source.y, source.z)
    var drained: bool = world.fixture_edit(source, CueIds.AIR)
    _check(CueIds.is_water(old) and drained and system.boss == null and system.warning == null
        and _cleared_wave_cue(cue) and not clock.is_valid() and cue.is_queued_for_deletion()
        and game.mobs.encounter_actor == null, "retirar uma fonte real invalida a bacia, o ator e o aviso")
    var restored: bool = world.fixture_edit(source, old)
    await process_frame
    actor = _activate_from(game, dry_safe)
    if not restored or actor == null or not _seek_phase(actor, &"windup"):
        _check(false, "recolocar fonte torna o mesmo lago elegível")
        return
    cue = system.warning
    clock = cue._animation
    var key := Vector2i(source.x >> 4, source.z >> 4)
    world.stream(key, false)
    _check(system.boss == null and system.warning == null and _cleared_wave_cue(cue)
        and not clock.is_valid(), "desativação de chunk elimina o efeito antes do quadro seguinte")
    await process_frame
    world.stream(key, true)
    actor = _activate_from(game, dry_safe)
    if actor == null or not _seek_phase(actor, &"windup"):
        _check(false, "retorno do chunk permite reinvocar")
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
            _seek_phase(replacement.actor, &"windup")
            replacement.cue = system.warning
    , CONNECT_ONE_SHOT)
    system._remove_boss()
    actor = replacement.actor
    cue = replacement.cue
    if not (is_instance_valid(actor) and is_instance_valid(cue) and cue != stale_cue
            and system.boss == actor and system.warning == cue and _wave_visible(system)
            and _cleared_wave_cue(stale_cue) and stale_cue.is_queued_for_deletion() and not stale_clock.is_valid()
            and world.contacts.locations.size() == 1 and game.mobs.encounter_actor == actor):
        _check(false, "retirada síncrona preserva só o novo aviso")
        return
    _check(true, "retirada síncrona preserva só o novo aviso")
    clock = cue._animation
    stale_actor.telegraph.emit(declared[0], declared[1], declared[2], declared[3], declared[4])
    stale_actor.crest_advanced.emit(launch, axis, width, stale_actor.WAVE_HALF_DEPTH, 0.65)
    stale_actor.cleared.emit()
    _check(_wave_visible(system) and cue._animation == clock and clock.is_valid()
        and cue.mesh == band and _shader_param(cue, "crest") != true,
        "sinais atrasados do dono anterior não mexem no aviso novo")

    await process_frame
    if not _seek_phase(actor, &"exposed"):
        _check(false, "novo dono expõe guarda após onda real")
        return
    actor.hurt(1000.0, dry_safe)
    _check(actor.hp <= 0.0 and system.warning == null and _cleared_wave_cue(cue)
        and cue.is_queued_for_deletion() and game.mobs.encounter_actor == null,
        "derrota libera o aviso do duelo sem esperar a queda")
    await process_frame
    _check(game.saves == 1 and game.events == 1 and game.player.hits == 0 and world.desired_writes == 0,
        "o aviso não introduz dano, edição de água ou registro extra")
