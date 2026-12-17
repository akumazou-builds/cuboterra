extends "res://tools/check_barao_scene.gd"
## Jogo via Input normal, Godot 4.7.2 headless. Não compara pixels/GPU.
## O spawn de QA no corredor e kit de ferro/escudo são as únicas preparações.

var active_frames := 0
var active_alert := 0
var first_crest := true
var armed_actor: Node3D
var warning_shape := {}
var crest_shape := {}
var overlap := {}
var raw_hits: Array[Dictionary] = []
var measured_windups := 0
var fixed_geometry := true
var real_crest_only := true
var monotonic_warning := true
var last_windup_travel := 0.0
var blocked_epoch := -1
var guarded_crossing := false
var air_min := 10.0
var basin_edits: Array[Vector3i] = []


func trace_basin_edit(p: Vector3i, old_id: int, new_id: int) -> void:
    if old_id != new_id and p.x >= BASIN_MIN.x and p.x <= BASIN_MAX.x and p.y >= BASIN_MIN.y \
            and p.y <= BASIN_MAX.y and p.z >= BASIN_MIN.z and p.z <= BASIN_MAX.z:
        basin_edits.append(p)


func cue_board() -> MeshInstance3D:
    return baron.warning as MeshInstance3D if is_instance_valid(baron) else null


func cue_snapshot() -> Dictionary:
    var board := cue_board()
    if not is_instance_valid(board) or board.mesh == null:
        return {}
    var mat := board.material_override as ShaderMaterial
    if not is_instance_valid(mat):
        return {}
    var tween: Tween = board.get("_animation") as Tween
    return {
        "node": board.get_instance_id(), "mesh": board.mesh.get_instance_id(),
        "material": mat.get_instance_id(), "xform": board.global_transform,
        "live": board.is_visible_in_tree(), "crest": mat.get_shader_parameter("crest"),
        "travel": float(mat.get_shader_parameter("travel")) if mat.get_shader_parameter("travel") != null else -1.0,
        "tween": tween.get_instance_id() if is_instance_valid(tween) else 0,
    }


func cue_extent(is_wave: bool) -> bool:
    var board := cue_board()
    if not is_instance_valid(board) or board.mesh == null or board.mesh.get_surface_count() != 1:
        return false
    var data := board.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
    if vertices.is_empty() or vertices.size() != uv.size():
        return false
    var low := Vector3.INF
    var high := -Vector3.INF
    for i in vertices.size():
        var v := vertices[i]
        var far_at_max_tween := v.z + (0.135 * uv[i].x if not is_wave else 0.0)
        if far_at_max_tween > 1.001 or v.y < -0.001 or v.y > 0.125:
            return false
        low = low.min(v)
        high = high.max(v)
    return (is_equal_approx(low.x, -1.0) and is_equal_approx(high.x, 1.0)
        and is_equal_approx(low.z, -1.0 if is_wave else 0.0) and is_equal_approx(high.z, 1.0))


func tick_baron_cue() -> void:
    if paused:
        return
    active_frames += 1
    if is_instance_valid(game) and is_instance_valid(game.stats):
        air_min = minf(air_min, game.stats.air)
    if not is_instance_valid(armed_actor) or armed_actor.phase != &"windup" or warning_shape.is_empty():
        return
    var state := cue_snapshot()
    monotonic_warning = (monotonic_warning and not state.is_empty() and state.live
        and float(state.travel) + 0.001 >= last_windup_travel and state.travel <= 1.001)
    fixed_geometry = (fixed_geometry and not state.is_empty() and state.crest == false
        and state.node == warning_shape.node and state.mesh == warning_shape.mesh
        and state.material == warning_shape.material and state.xform == warning_shape.xform)
    if not state.is_empty():
        last_windup_travel = state.travel


func baron_actual_phase(phase: StringName) -> void:
    if phase == &"wave" and warning_epochs > 0:
        var state := cue_snapshot()
        real_crest_only = real_crest_only and not state.is_empty() and state.crest == false and first_crest
    if phase == &"exposed" and warning_epochs > 0:
        var state := cue_snapshot()
        real_crest_only = real_crest_only and (state.is_empty() or (not state.live and state.tween == 0
            and state.crest == false and state.travel == 0.0))


func observe_baron(actor: Node3D) -> void:
    armed_actor = actor
    super.observe_baron(actor)
    actor.phase_changed.connect(baron_actual_phase)


func cue_baron_added(node: Node) -> void:
    if node.has_signal("crest_advanced"):
        observe_baron.call_deferred(node)


func register_wave(start: Vector3, axis: Vector3, length: float, half_width: float, seconds: float) -> void:
    super.register_wave(start, axis, length, half_width, seconds)
    active_alert = active_frames
    first_crest = true
    last_windup_travel = 0.0
    warning_shape = cue_snapshot()
    crest_shape = {}
    fixed_geometry = (fixed_geometry and not warning_shape.is_empty() and warning_shape.live
        and warning_shape.crest == false and warning_shape.travel == 0.0 and warning_shape.tween != 0
        and absf(half_width - 0.48) < 0.001 and is_equal_approx(seconds, 1.16) and cue_extent(false)
        and (cue_board().global_position - start).is_equal_approx(Vector3.UP * 0.029))


func register_crest(p: Vector3, axis: Vector3, half_width: float, half_depth: float, progress: float) -> void:
    super.register_crest(p, axis, half_width, half_depth, progress)
    var state := cue_snapshot()
    if first_crest:
        first_crest = false
        crest_shape = state
        var dt := float(active_frames - active_alert) / Engine.physics_ticks_per_second
        measured_windups += 1
        real_crest_only = (real_crest_only and absf(dt - 1.16) <= 0.035
            and last_windup_travel >= 0.85 and cue_extent(true))
        print("BARÃO CUE aviso=", warning_epochs, " t ativo=", dt, " faixa=", warning_shape.get("mesh"),
            " crista=", state.get("mesh"))
    var lane := p - wave_start
    var lane_centers := wave_length - 2.0 * half_depth
    fixed_geometry = (fixed_geometry and not state.is_empty() and not warning_shape.is_empty()
        and state.live and state.crest == true and state.tween == 0 and state.node == warning_shape.node
        and state.mesh != warning_shape.mesh and state.mesh == crest_shape.mesh
        and state.material == warning_shape.material and absf(state.travel - progress) < 0.001
        and is_equal_approx(half_depth, 0.30)
        and absf(lane.dot(axis) - (half_depth + lane_centers * progress)) < 0.035
        and (cue_board().global_position - p).is_equal_approx(Vector3.UP * 0.029))
    var player: Vector3 = game.player.global_position
    var delta := player - p
    var under: bool = (game.player.in_water and absf(delta.dot(axis)) <= half_depth + 0.10
        and absf(delta.x * axis.z - delta.z * axis.x) <= half_width and inside_announced_strip(player))
    overlap = {"t": active_frames, "under": under, "hp": game.stats.health,
        "gear": game.inventory.armor_reduction(), "run": warning_epochs}
    if blocked_epoch == warning_epochs and under and game.player.guard_slot == 1:
        guarded_crossing = true


func on_baron_player_hurt() -> void:
    super.on_baron_player_hurt()
    if not overlap.is_empty() and overlap.t == active_frames and overlap.under:
        raw_hits.append({"actual": float(overlap.hp) - float(game.stats.health),
            "expected": 5.0 * (1.0 - float(overlap.gear)), "run": warning_epochs})


func freeze_baron(actor: Node3D, phase: StringName) -> bool:
    var start := cue_snapshot()
    if not result(actor.phase == phase and not start.is_empty() and start.live
            and start.crest == (phase == &"wave") and start.travel > 0.01,
            "efeito já está avançando antes do Pause (%s)" % phase):
        return false
    await press_baron("pause")
    var frozen := cue_snapshot()
    var frames := active_frames
    var waves := crest_frames
    var count_notices := warning_epochs
    var previous_hurt := hurt_events
    var clock: float = actor.get("_remaining")
    var air: float = game.stats.air
    if not result(paused and game.pause_menu.visible and actor.phase == phase and not frozen.is_empty()
            and frozen.node == start.node and frozen.mesh == start.mesh and frozen.tween == start.tween,
            "Esc pausa %s sem trocar nó, lote ou Tween" % phase):
        return false
    await ticks(93)
    if not result(paused and cue_snapshot() == frozen and active_frames == frames and crest_frames == waves
            and warning_epochs == count_notices and hurt_events == previous_hurt and game.stats.air == air
            and actor.phase == phase and actor.get("_remaining") == clock,
            "1,55 s de menu não avança onda, cronômetro, dano ou oxigênio"):
        return false
    await press_baron("pause")
    await ticks(5)
    var next := cue_snapshot()
    if not result(not paused and not game.pause_menu.visible and actor.phase == phase and not next.is_empty()
            and next.mesh == frozen.mesh and next.node == frozen.node and next.travel > frozen.travel
            and next.tween == frozen.tween, "Esc retoma o mesmo lote e a fase torna a avançar"):
        return false
    return result((phase == &"windup" and next.tween != 0 and crest_frames == waves)
        or (phase == &"wave" and next.tween == 0 and crest_frames > waves and next.xform.origin != frozen.xform.origin),
        "movimento retoma por Tween só no aviso; crista segue exclusivamente os sinais reais")


func phase_baron(actor: Node3D, want: StringName, max_frames := 350) -> bool:
    for i in max_frames:
        if not is_instance_valid(actor) or game.stats.dead:
            return false
        if actor.phase == want:
            return true
        await physics_frame
    return false


func check_baron_menu(actor: Node3D) -> bool:
    if not result(await phase_baron(actor, &"windup") and warning_epochs == 1,
            "observa a primeira preparação logo depois da invocação"):
        return false
    await ticks(16)
    if not await freeze_baron(actor, &"windup") or not await phase_baron(actor, &"wave"):
        return false
    await ticks(11)
    if not await freeze_baron(actor, &"wave"):
        return false
    return result(await phase_baron(actor, &"exposed") and hurt_events == 0 and not game.player.in_water,
        "primeira onda encerra e expõe o Barão; não acerta quem observa da margem seca")


func swim_back_to_bank() -> bool:
    var p = game.player
    var target := feet(CROSS_STEP)
    for i in 228:
        var settled := walk_steer(target)
        if p.in_water or not p.body.on_floor:
            Input.action_press("jump")
        else:
            Input.action_release("jump")
            if settled:
                release_lake_inputs()
                return not game.stats.dead
        if game.stats.dead:
            break
        await physics_frame
    release_lake_inputs()
    print("BARÃO CUE retorno à margem falhou: ", p.global_position, " água=", p.in_water)
    return false


func block_baron_wave(actor: Node3D) -> bool:
    # A primeira luta deixou o jogador na margem, recuperando ar de forma
    # natural; nada recarrega HP, armadura, timing ou posições.
    await ticks(25)
    if not result(await wade_to_baron_axis(), "volta pela água à faixa de prova, antes de erguer o escudo"):
        return false
    await press_baron("slot_2")
    look_at_baron_target(actor.global_position + Vector3.UP)
    Input.action_press("use")
    await ticks(4)
    var initial: int = game.inventory.get_stack(1).durability
    var prior_hurt := hurt_events
    if not result(game.player.guard_slot == 1 and game.player.in_water, "escudo do kit erguido segurando RMB após teclar 2"):
        Input.action_release("use")
        return false
    var n := warning_epochs
    for i in 390:
        if actor.phase == &"windup" and inside_announced_strip(game.player.global_position):
            blocked_epoch = warning_epochs
        var shield = game.inventory.get_stack(1)
        if not is_instance_valid(actor) or game.stats.dead or shield == null or shield.durability != initial:
            break
        if warning_epochs > n + 1:
            break
        await physics_frame
    Input.action_release("use")
    var still = game.inventory.get_stack(1)
    if not result(still != null and still.durability == initial - 3 and guarded_crossing
            and prior_hurt == hurt_events and game.player.in_water,
            "crista cruza a faixa com o jogador na água: escudo frontal gasta 3 de durabilidade, sem dano"):
        print("BARÃO CUE escudo: início=", initial, " fim=", still.durability if still != null else -1,
            " época=", blocked_epoch, " cruzou=", guarded_crossing, " dano=", hurt_events - prior_hurt)
        return false
    await press_baron("slot_1")
    return result(await swim_back_to_bank(), "nada e sobe à margem de novo sem afogar ou voar")


func leave_baron_crest(actor: Node3D) -> bool:
    var bounds: AABB = baron.arena.bounds
    var hp: float = actor.hp
    var border: Array[Vector3i] = TO_OUTSIDE.slice(0, TO_OUTSIDE.size() - 1)
    if not result(await steady_steps(border), "caminha na margem leste até a saída seca"):
        return false
    var warning := warning_epochs
    for i in 450:
        if actor.phase == &"wave" and warning_epochs > warning:
            break
        await physics_frame
    var n_hurt := hurt_events
    var n_clear := clear_events
    if not result(actor.phase == &"wave" and warning_epochs > warning and last_progress < 0.25
            and cue_snapshot().get("crest") == true, "saída começa com uma crista avançando, não só o aviso"):
        return false
    if not result(await steady_steps([TO_OUTSIDE.back()], 38, 1.10) and not bounds.has_point(game.player.global_position)
            and not game.player.in_water and not warning_visible_now() and not actor.is_physics_processing(),
            "cruza a borda a pé e pousa seco; a crista se apaga"):
        return false
    var marks := crest_frames
    if not result(last_progress < 0.94 and clear_events > n_clear, "onda foi cancelada antes de viajar toda a faixa"):
        return false
    await ticks(96)
    if not result(crest_frames == marks and n_hurt == hurt_events and live_baron() == actor
            and is_equal_approx(actor.hp, hp) and not warning_visible_now(),
            "fora do duelo não há crista atrasada nem dano; mesmo chefe e HP"):
        return false
    var back: Array[Vector3i] = TO_OUTSIDE.duplicate()
    back.reverse()
    back.append(CROSS_STEP)
    return result(await steady_steps(back, 30) and bounds.has_point(game.player.global_position)
        and live_baron() == actor and actor.is_physics_processing() and is_equal_approx(actor.hp, hp)
        and not is_instance_valid(baron.pedestal), "retorno a pé reativa o mesmo Barão sem novo altar ou respawn")


func check_baron_cue() -> bool:
    if not result(await setup_lake_world(false), "abriu o mundo descartável com o Lago natural ativo"):
        return false
    settings.auto_jump = true
    observe_player()
    phase_awareness()
    physics_frame.connect(tick_baron_cue)
    battle_kit()
    game.inventory.slots[1] = Stack.new(Ids.SHIELD, 1)
    game.inventory.changed.emit()
    if not result(await walk_to_bank(false) and await wait_lake_views(game.root_grotto) and await arena_ready()
            and live_baron() == null, "galeria leste termina no altar opcional, sem chefe automático"):
        return false
    var original := await stable_basin_sample()
    if not result(original.size() == 315 and count_pool_sources(original) == POOL_SOURCE_COUNT,
            "bacia estável tem 62 fontes reais antes do duelo"):
        return false
    if not result(await steady_steps(FROM_BANK_TO_ALTAR), "posição de mira seca alcançada a pé"):
        return false
    game.world.block_changed.connect(trace_basin_edit)
    baron.child_entered_tree.connect(cue_baron_added)
    await use_baron_at(baron.pedestal.global_position + Vector3.UP * 0.19)
    var actor := live_baron()
    if not result(is_instance_valid(actor) and game.mobs.encounter_actor == actor,
            "RMB voluntário invoca o Barão pela mira da cena"):
        return false
    if not await check_baron_menu(actor):
        return false
    if not result(await wade_to_baron_axis() and await baron_duel(actor, true)
            and hit_once_in_strip and escaped_strip and crest_passed_while_wet_and_lateral
            and defense_observed and exposed_damage > 0.0,
            "fica no eixo, esquiva lateral no mesmo alcance ainda na água e golpeia só após expor a guarda"):
        return false
    if not result(raw_hits.size() == 1 and absf(float(raw_hits[0].actual) - float(raw_hits[0].expected)) < 0.08,
            "controle sem escudo confirma exatamente uma pancada de 5 HP brutos"):
        return false
    if not await block_baron_wave(actor) or not await leave_baron_crest(actor):
        return false
    if not result(fixed_geometry and real_crest_only and straight_monotonic and visual_tracks and monotonic_warning
            and measured_windups >= 4 and maximum_travel > 5.9,
            "faixa inteira de 1,16 s e crista de largura/alcance fixos, associadas aos sinais originais"):
        print("BARÃO CUE flags: forma=", fixed_geometry, " origem crista=", real_crest_only,
            " faixa=", straight_monotonic, " view=", visual_tracks, " monotônico=", monotonic_warning,
            " avanços=", measured_windups, " alcance=", maximum_travel)
        return false
    var after := await stable_basin_sample()
    return result(air_min > 0.0 and hurt_events == 1 and movements_teleported == 0
        and not game.player.flying and not game.stats.dead and after == original
        and count_pool_sources(after) == POOL_SOURCE_COUNT and basin_edits.is_empty(),
        "a natação não afoga, sem TP nem escrita nos 315 voxels e 62 fontes da bacia")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    result(await check_baron_cue(), "fixture passa pelas duas pausas, controle de dano, esquiva, escudo e saída")
    if paused:
        await press_baron("pause")
    release_lake_inputs()
    Input.action_release("use")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Onda do Barão na cena: ", failures, " falhas; ", warning_epochs, " avisos; ", crest_frames,
        " amostras de crista; ar mínimo=", snappedf(air_min, 0.01))
    quit(int(failures != 0))
