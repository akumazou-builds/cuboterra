extends "res://tools/check_ferrum_cue_controller.gd"
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/check_ferrum_cache_controller.gd
## Use -- --baseline com o visual anterior (sem cache das três rotações).
## Chunks reais em memória; observa IDs/WeakRefs sem segurar uma ArrayMesh.


func _until_cache_check(check: Callable, limit: int = 380) -> bool:
    for _i in limit:
        if check.call():
            return true
        await physics_frame
    return bool(check.call())


func _cache_sweep(refs: Dictionary, alive: bool) -> bool:
    for entry: WeakRef in refs.values():
        if (entry.get_ref() != null) != alive:
            return false
    return true


func _capture_ref(cue: MeshInstance3D, refs: Dictionary) -> int:
    if not is_instance_valid(cue) or not cue.mesh is ArrayMesh:
        return 0
    var id := cue.mesh.get_instance_id()
    if not refs.has(id):
        refs[id] = weakref(cue.mesh)
    return id


func _brief_unload_wait() -> void:
    await process_frame
    await physics_frame
    await process_frame


func _exercise_ferrum(game: FerrumFixture) -> void:
    var baseline := "--baseline" in OS.get_cmdline_user_args()
    var encounter := game.ferrum_encounter
    var world := game.world
    var above := RUST_FEET + Vector3.UP * 64.0
    game.player.move(RUST_FEET, true)
    var refuges := _certified_safe_cells(world, encounter.arena)
    if refuges.is_empty() or not _activate_ferrum(game):
        _check(false, "seed 1557406479 tem palco seco e invocação via foco")
        return
    var safe := refuges[0]
    var actor: Node3D = encounter.boss
    var beside := Vector3(encounter.duel_bounds.end.x + 0.15, safe.y, safe.z)
    var pads := PackedVector3Array(encounter.arena.strikes)
    var log := {"announced": 0, "first": Vector3.INF, "last_index": -1, "exact": true, "order": PackedVector3Array()}
    var refs := {}
    var ids: Array[int] = []
    var single := true
    var idle := true
    var visible: MeshInstance3D
    actor.telegraph.connect(func(points: PackedVector3Array, radius: float, _warmup: float, _gap: float) -> void:
        log.announced += 1
        log.first = points[0]
        log.order = points
        log.exact = log.exact and _warning_discs_match(encounter.warning, points, radius))
    actor.impact_at.connect(func(index: int, _p: Vector3, _r: float) -> void: log.last_index = index)

    for turn in 6:
        var nearest := turn % pads.size()
        game.player.move(pads[nearest] + Vector3.UP * 0.001)
        if not await _until_cache_check(func() -> bool: return log.announced == turn + 1 and _ready_cue(encounter), 80):
            _check(false, "preparação natural número %d" % (turn + 1))
            return
        if visible == null:
            visible = encounter.warning
        single = single and log.first == pads[nearest] and encounter.warning == visible
        ids.append(_capture_ref(encounter.warning, refs))

        var running: Tween
        if turn == 2:
            game.player.move(safe)
            if not await _until_cache_check(func() -> bool: return log.last_index == 0, 140):
                _check(false, "pulso físico antes de suspender")
                return
            running = visible._animation
        game.player.move(beside)
        var reads: Vector3i = world.counters()
        await _ticks_for_cue(12)
        idle = (idle and world.counters() == reads and _cleared_cue(visible)
            and encounter.boss == actor and encounter.warning == visible
            and not actor.is_physics_processing() and world.contacts.locations.is_empty()
            and (turn != 2 or (running != null and not running.is_valid())))
    var stable := ids.slice(0, 3) == ids.slice(3, 6)
    _check(single and log.exact and game.player.hits == 0 and not ids.has(0),
        "seis avisos físicos seguem a placa mais próxima e preservam os discos, o nó e a esquiva")
    _check(refs.size() == (6 if baseline else 3) and stable != baseline,
        "base reconstrói seis malhas; cache reutiliza exatamente as três rotações")
    _check(idle and (baseline or _cache_sweep(refs, true)),
        "suspensão conserva a mesma instância/cache sem brilho, contatos ou leituras")
    print("FERRUM_CACHE_IDS baseline=", baseline, " rotations=", ids, " unique=", refs.size())

    game.player.move(above, true)
    await _brief_unload_wait()
    _check(encounter.boss == null and encounter.warning == null and not is_instance_valid(visible)
        and _cache_sweep(refs, false), "sair da região libera as malhas sem esperar outro duelo")
    game.player.move(RUST_FEET, true)
    if not _activate_ferrum(game):
        _check(false, "a galeria permite nova invocação")
        return
    game.player.move(pads[0] + Vector3.UP * 0.001)
    if not await _until_cache_check(func() -> bool: return _ready_cue(encounter), 80):
        _check(false, "novo duelo começa com a mesma ordem")
        return
    visible = encounter.warning
    var after_leave := {}
    var after_leave_id := _capture_ref(visible, after_leave)
    _check(after_leave_id != 0 and not refs.has(after_leave_id),
        "revisitar o mesmo piso e mesma ordem cria cache de um novo dono")

    game.player.move(safe)
    actor = encounter.boss
    if not await _until_cache_check(func() -> bool: return visible._animation != null, 140):
        _check(false, "primeiro pulso para testar invalidação do piso")
        return
    var clock: Tween = visible._animation
    var support := Vector3i(pads[0].floor()) + Vector3i.DOWN
    var old: int = world.get_block(support.x, support.y, support.z)
    var mined: bool = world.fixture_edit(support, CueIds.AIR)
    _check(mined and _cleared_cue(visible) and not clock.is_valid()
        and encounter.warning == null and game.mobs.encounter_actor == null,
        "mineração nativa do piso cancela o impacto no mesmo evento")
    await _brief_unload_wait()
    _check(_cache_sweep(after_leave, false), "invalidação também libera malhas sem esperar que o piso volte")
    if not world.fixture_edit(support, old) or not _activate_ferrum(game):
        _check(false, "apoio reposto restaura desafio novo")
        return
    game.player.move(safe)
    if not await _until_cache_check(func() -> bool: return _ready_cue(encounter), 80):
        _check(false, "aviso válido depois de restaurar apoio")
        return

    var stale: Node3D = encounter.boss
    var stale_cue := encounter.warning as MeshInstance3D
    var stale_refs := {}
    var stale_id := _capture_ref(stale_cue, stale_refs)
    var old_order: PackedVector3Array = stale_cue._points
    var old_radius: float = stale_cue._radius
    var replacement := {"actor": null, "cue": null, "refs": {}, "id": 0}
    stale_cue.visibility_changed.connect(func() -> void:
        if not stale_cue.visible:
            encounter._summon()
            replacement.actor = encounter.boss
            replacement.actor.set_physics_process(false)
            _advance(replacement.actor, func() -> bool: return _ready_cue(encounter))
            replacement.cue = encounter.warning
            replacement.id = _capture_ref(replacement.cue, replacement.refs)
    , CONNECT_ONE_SHOT)
    encounter._remove_boss()
    actor = replacement.actor
    visible = replacement.cue
    if not is_instance_valid(actor) or not is_instance_valid(visible):
        _check(false, "a remoção reentrante permitiu inscrição do novo dono")
        return
    stale.telegraph.emit(old_order, old_radius, stale.WINDUP_TIME, stale.PULSE_SPACING)
    stale.impact_at.emit(0, old_order[0], old_radius)
    stale.cleared.emit()
    _check(stale_id != 0 and replacement.id != 0 and replacement.id != stale_id
        and not refs.has(replacement.id) and not after_leave.has(replacement.id)
        and encounter.boss == actor and encounter.warning == visible and _ready_cue(encounter)
        and visible._animation == null and game.mobs.encounter_actor == actor,
        "reinscrição síncrona isola malha e dono novos dos sinais do ator retirado")
    await _brief_unload_wait()
    _check(_cache_sweep(stale_refs, false) and _cache_sweep(replacement.refs, true),
        "descarte do cache anterior não solta a malha de quem tomou o slot no mesmo sinal")
    actor.set_physics_process(true)
    if not await _until_cache_check(func() -> bool: return actor.phase == &"exposed"):
        _check(false, "novo dono completa três pulsos antes de abrir guarda")
        return
    actor.hurt(1000.0, safe)
    _check(actor.hp <= 0.0 and encounter.warning == null and game.mobs.encounter_actor == null,
        "vitória libera o registro do aviso sem interromper queda")
    await _brief_unload_wait()
    _check(_cache_sweep(replacement.refs, false) and game.events == 1 and game.saves == 1
        and world.desired_writes == 0 and game.player.hits == 0,
        "derrota libera o cache, mantém o terreno e grava só a vitória")
