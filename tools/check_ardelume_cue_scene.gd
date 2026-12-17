extends "res://tools/check_ardelume_scene.gd"
## Godot 4.7.2, cronômetro físico ativo, controles normais após o spawn.
## Leituras de geometria e uniforms em headless, sem julgamento de pixels.

var active_frames := 0
var observed_actor: Node3D
var uniform_ok := true
var static_warning_ok := true
var monotonic_windup := true
var state_before_sweep_ok := true
var crest_meshes := {}
var warning_meshes := {}
var active_windups := 0
var completed_sweeps := 0
var suspended_checks := 0
var last_travel := 0.0
var native_hits: Array[Dictionary] = []


func fan_board() -> MeshInstance3D:
    return encounter.warning as MeshInstance3D if is_instance_valid(encounter) else null


func uniform(key: String) -> Variant:
    var board := fan_board()
    var mat := board.material_override as ShaderMaterial if is_instance_valid(board) else null
    return mat.get_shader_parameter(key) if is_instance_valid(mat) else null


func uniform_number(key: String) -> float:
    var value: Variant = uniform(key)
    return float(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else -1.0


func frame_seconds(ticks_count: int) -> float:
    return float(ticks_count) / Engine.physics_ticks_per_second


func stamp_fan() -> Dictionary:
    var board := fan_board()
    if not is_instance_valid(board) or board.mesh == null:
        return {}
    var animation: Tween = board.get("_animation") as Tween
    return {
        "visible": board.is_visible_in_tree(), "node": board.get_instance_id(),
        "mesh": board.mesh.get_instance_id(), "transform": board.global_transform,
        "material": board.material_override.get_instance_id(),
        "travel": uniform_number("travel"), "inner": uniform_number("radius_in"),
        "outer": uniform_number("radius_out"), "angle": uniform_number("half_angle"),
        "crest": uniform("crest"), "tween": animation.get_instance_id() if is_instance_valid(animation) else 0,
    }


func full_mesh_encoding(include_inner: bool) -> bool:
    var board := fan_board()
    if not is_instance_valid(board) or board.mesh == null or board.mesh.get_surface_count() != 1:
        return false
    var data := board.mesh.surface_get_arrays(0)
    var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
    var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    if uv.is_empty() or uv.size() != vertices.size():
        return false
    var left := false
    var right := false
    var inside := false
    var outside := false
    for i in uv.size():
        var t := uv[i]
        if t.x < -0.001 or t.x > 1.001 or t.y < -0.001 or t.y > 1.001:
            return false
        left = left or t.x < 0.001
        right = right or t.x > 0.999
        inside = inside or t.y < 0.001
        outside = outside or t.y > 0.999
        if vertices[i].y < -0.001 or vertices[i].y > 0.12:
            return false
    return left and right and outside and (inside or not include_inner)


func match_footprint(origin: Vector3, axis: Vector3, inner: float, outer: float, angle: float) -> bool:
    var board := fan_board()
    if not is_instance_valid(board) or not board.is_visible_in_tree():
        return false
    return (absf(uniform_number("radius_in") - inner) < 0.001
        and absf(uniform_number("radius_out") - outer) < 0.001
        and absf(uniform_number("half_angle") - angle) < 0.001
        and board.global_transform.basis.z.is_equal_approx(axis)
        and (board.global_position - origin).is_equal_approx(Vector3.UP * 0.030)
        and board.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func announced_ard(origin: Vector3, axis: Vector3, reach: float, half_angle: float, duration: float) -> void:
    super.announced_ard(origin, axis, reach, half_angle, duration)
    var fan: Dictionary = notices.back()
    var state := stamp_fan()
    fan["start_active"] = active_frames
    fan["warn"] = state
    fan["crest"] = {}
    fan["previous_hp"] = game.stats.health
    fan["previous_gear"] = game.inventory.armor_reduction()
    last_travel = 0.0
    var arena: Dictionary = encounter.arena
    static_warning_ok = (static_warning_ok and state.get("crest") == false and state.get("tween", 0) != 0
         and absf(float(state.get("travel", -1.0))) <= 0.001 and full_mesh_encoding(false)
         and match_footprint(origin, axis, 0.0, reach, half_angle) and is_equal_approx(duration, 1.28)
         and origin.is_equal_approx(arena.fan_origin) and axis.is_equal_approx(arena.fan_axis)
         and is_equal_approx(reach, float(arena.fan_range)) and is_equal_approx(half_angle, float(arena.fan_half_angle)))
    if state.has("mesh"):
        warning_meshes[state.mesh] = true


func tick_active_fan() -> void:
    if paused:
        return
    active_frames += 1
    if not is_instance_valid(observed_actor) or notices.is_empty():
        return
    if not observed_actor.is_physics_processing() and not encounter.duel_bounds.has_point(game.player.global_position):
        var hidden := stamp_fan()
        uniform_ok = uniform_ok and (hidden.is_empty() or (not hidden.visible
            and hidden.travel == 0.0 and hidden.tween == 0 and hidden.crest == false))
        suspended_checks += 1
    if observed_actor.phase != &"windup":
        return
    var fan: Dictionary = notices.back()
    if not warning_visible():
        return
    var sample := stamp_fan()
    # Se o sinal acabou de ser cancelado, o próximo tick normal já não
    # estará em windup; nenhuma varredura ou escrita ocorre no jogo.
    static_warning_ok = (static_warning_ok and not sample.is_empty() and fan.warn.has("mesh")
         and sample.mesh == fan.warn.mesh and sample.transform == fan.warn.transform
         and sample.material == fan.warn.material and sample.crest == false
         and match_footprint(fan.origin, fan.axis, 0.0, fan.reach, fan.half_angle))
    var travel := uniform_number("travel")
    monotonic_windup = (monotonic_windup and travel >= 0.0 and travel <= 1.001
         and travel + 0.001 >= last_travel)
    last_travel = travel


func ard_phase(phase: StringName) -> void:
    if phase == &"sweep" and not notices.is_empty():
        # O ator publica a fase antes de sweep_advanced; a malha de
        # crista não pode trocar pela fase sozinha nem por Tween.
        state_before_sweep_ok = (state_before_sweep_ok and warning_visible()
             and uniform("crest") == false and int(notices.back().samples) == 0)
    if phase != &"exposed" or notices.is_empty():
        return
    var fan: Dictionary = notices.back()
    var board := fan_board()
    uniform_ok = uniform_ok and not warning_visible() and (not is_instance_valid(board)
        or board.get("_animation") == null) and absf(previous_radius - float(fan.reach)) < 0.001
    completed_sweeps += 1


func connect_ard(actor: Node3D) -> void:
    observed_actor = actor
    super.connect_ard(actor)
    actor.phase_changed.connect(ard_phase)


func arc_advanced(origin: Vector3, axis: Vector3, inner: float, outer: float, half_angle: float, progress: float) -> void:
    if notices.is_empty():
        uniform_ok = false
        return
    var fan: Dictionary = notices.back()
    var first := int(fan.samples) == 0
    if first:
        var active_delta := active_frames - int(fan.start_active)
        # O teste-base usa get_physics_frames, que continua no Pause.
        # Corrige só a amostra do observador, nunca o relógio do ator.
        fan.frame = Engine.get_physics_frames() - active_delta
        active_windups += 1
        uniform_ok = (uniform_ok and absf(frame_seconds(active_delta) - 1.28) <= 0.034
             and last_travel > 0.85 and full_mesh_encoding(true))
        fan.crest = stamp_fan()
        if fan.crest.has("mesh"):
            crest_meshes[fan.crest.mesh] = true
        print("ARDELUME CUE ", notices.size(), " cronômetro ativo=", frame_seconds(active_delta),
            " aviso=", fan.warn.get("mesh"), " crista=", fan.crest.get("mesh"))
    super.arc_advanced(origin, axis, inner, outer, half_angle, progress)
    var state := stamp_fan()
    uniform_ok = (uniform_ok and not state.is_empty() and fan.crest.has("mesh") and fan.warn.has("mesh")
         and state.crest == true and state.tween == 0 and state.mesh == fan.crest.mesh
         and state.node == fan.warn.node and state.mesh != fan.warn.mesh
         and state.material == fan.warn.material and state.transform == fan.warn.transform
         and match_footprint(origin, axis, inner, outer, half_angle) and absf(state.travel - progress) < 0.001
         and absf(progress - outer / float(fan.reach)) < 0.002
        and absf(inner - maxf(0.0, outer - 0.58)) < 0.001)


func observe_ard_hurt() -> void:
    super.observe_ard_hurt()
    if not notices.is_empty() and is_instance_valid(observed_actor) and observed_actor.phase == &"sweep":
        var fan: Dictionary = notices.back()
        native_hits.append({"actual": float(fan.previous_hp) - float(game.stats.health),
            "expected": 5.0 * (1.0 - float(fan.previous_gear)), "run": notices.size()})


func freeze_via_menu(actor: Node3D, expected_phase: StringName) -> bool:
    var before := stamp_fan()
    if not result(actor.phase == expected_phase and not before.is_empty() and before.visible
            and before.crest == (expected_phase == &"sweep") and before.travel > 0.01,
            "aviso/crista já progrediu antes de pausar (%s)" % expected_phase):
        print("ARDELUME CUE fase real=", actor.phase, " estado=", before)
        return false
    await press("pause")
    var frozen := stamp_fan()
    var frame := active_frames
    var n := sweep_samples
    var timer: float = actor.get("_remaining")
    var boss_progress: float = actor.sweep_progress
    var hurt := player_hurt_events
    var notice_count := notices.size()
    if not result(paused and game.pause_menu.visible and actor.phase == expected_phase
            and frozen.node == before.node and frozen.mesh == before.mesh
            and frozen.tween == before.tween and frozen.crest == before.crest,
            "Input abre o menu durante %s sem trocar o aviso ou a crista" % expected_phase):
        return false
    await ticks(94)
    if not result(paused and active_frames == frame and sweep_samples == n and notices.size() == notice_count
            and stamp_fan() == frozen and actor.phase == expected_phase and actor.get("_remaining") == timer
            and actor.sweep_progress == boss_progress and player_hurt_events == hurt,
            "1,57 s no Pause: cronômetro, geometria, Tween/crista e dano não avançam"):
        return false
    await press("pause")
    await ticks(5)
    var resumed := stamp_fan()
    if not result(not paused and not game.pause_menu.visible and actor.phase == expected_phase
            and not resumed.is_empty() and resumed.node == frozen.node and resumed.mesh == frozen.mesh
            and resumed.tween == frozen.tween and resumed.travel > frozen.travel,
            "retomar pelo Input avança a mesma fase no mesmo nó"):
        return false
    return result((expected_phase == &"windup" and n == sweep_samples and resumed.tween != 0)
        or (expected_phase == &"sweep" and sweep_samples > n and resumed.outer > frozen.outer
            and resumed.tween == 0), "avanço retoma pela fonte correta: Tween no aviso, sinais na crista")


func check_both_pauses(actor: Node3D) -> bool:
    if not result(not notices.is_empty() or await wait_ard_notice(0), "observador recebe aviso da invocação real"):
        return false
    await ticks(16)
    if not await freeze_via_menu(actor, &"windup"):
        return false
    for i in 150:
        if actor.phase == &"sweep":
            break
        await physics_frame
    await ticks(12)
    return await freeze_via_menu(actor, &"sweep")


func exit_during_sweep(actor: Node3D) -> bool:
    # pause_ard() já entra de novo na soleira sudoeste por Input.
    var hp: float = actor.hp
    var hurt := player_hurt_events
    for i in 315:
        if actor.phase == &"sweep":
            break
        await physics_frame
    if not result(actor.phase == &"sweep" and uniform("crest") == true and uniform_number("radius_out") < 0.75,
            "segundo ensaio de saída começa com a crista real ainda perto da origem"):
        return false
    var interrupted: Dictionary = notices.back()
    if not result(await walk_ferrum([ARD_EGRESS]) and not encounter.duel_bounds.has_point(game.player.global_position)
            and furnace_here(), "atravessa a soleira do leque ativo a pé, sem sair das Fornalhas"):
        return false
    var n := sweep_samples
    if not result(not warning_visible() and not actor.is_physics_processing() and previous_radius < float(interrupted.reach) - 0.30
            and player_hurt_events == hurt and fan_board().get("_animation") == null,
            "saída cancela a crista antes do limite e descarta o estado visual pendente"):
        return false
    await ticks(100)
    if not result(sweep_samples == n and not warning_visible() and player_hurt_events == hurt,
            "ficar fora não emite outro arco nem acerta o jogador"):
        return false
    var initial := notices.size()
    if not result(await walk_ferrum([ARD_TO_RETREAT.back()]) and active_boss() == actor and ardelume_count() == 1
            and is_equal_approx(actor.hp, hp) and not is_instance_valid(encounter.pedestal),
            "volta a pé: mesma instância e HP, sem segundo altar"):
        return false
    return result((notices.size() > initial or await wait_ard_notice(initial)) and uniform("crest") == false
        and int(notices.back().samples) == 0, "na reentrada, só um aviso inteiro, sem crista herdada")


func check_ardelume_cue() -> bool:
    if not result(await new_ardelume_world(), "mundo descartável Sobrevivência/Pacífico abre no corredor oeste"):
        return false
    watch_player_ard()
    physics_frame.connect(tick_active_fan)
    if not result(await walk_ferrum(Furnaces.FURNACE_ROUTE.slice(0, 8), 1) and await wait_ardelume(true)
            and ardelume_count() == 0, "chega às Fornalhas naturais a pé e vê só o altar opcional"):
        return false
    equip_kit()
    if not result(await walk_ferrum(ARD_TO_APPROACH) and await walk_ferrum(ARD_TO_INSIDE),
            "caminha até o lado interno do altar pela soleira seca"):
        return false
    var bounds: AABB = encounter.duel_bounds
    watch_terrain = AABB(Vector3(floorf(bounds.position.x) - 1.0, floorf(bounds.position.y),
        floorf(bounds.position.z) - 1.0), Vector3(ceilf(bounds.size.x) + 2.0, 6.0, ceilf(bounds.size.z) + 2.0))
    await ticks(24)
    var original_voxels := ard_terrain(watch_terrain)
    var original_lights := ard_lights()
    encounter.child_entered_tree.connect(actor_added_ard)
    await use_at(encounter.pedestal.global_position + Vector3.UP * 0.22)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and ardelume_count() == 1 and game.mobs.encounter_actor == actor
            and is_equal_approx(actor.hp, 50.0), "RMB mirando invoca um único Ardelume com 50 HP"):
        return false
    if not await check_both_pauses(actor) or not await ard_pulse_then_dodge(actor):
        return false
    if not result(native_hits.size() == 1 and absf(float(native_hits[0].actual) - float(native_hits[0].expected)) < 0.08,
            "controle no eixo recebe uma pancada de 5 HP brutos, com armadura normal"):
        return false
    if not await pause_ard(actor) or not await exit_during_sweep(actor):
        return false
    if not result(static_warning_ok and monotonic_windup and state_before_sweep_ok and uniform_ok and track_geometry
            and reuse_board and warning_meshes.size() == 1 and crest_meshes.size() == 1
            and active_windups >= 4 and completed_sweeps == 3 and furthest >= 5.60 and suspended_checks >= 180,
            "1,28 s ativo; aviso inteiro, crista no intervalo real, limpa na janela, dois lotes reutilizados"):
        print("ARDELUME CUE estado: aviso=", static_warning_ok, " monotônico=", monotonic_windup,
            " antes/crista=", state_before_sweep_ok, " uniforms=", uniform_ok, " base=", track_geometry,
            " nó=", reuse_board, " pausados fora=", suspended_checks, " completos=", completed_sweeps)
        return false
    return result(teleports == 0 and not game.player.flying and not game.stats.dead and changed_cells.is_empty()
        and ard_terrain(watch_terrain) == original_voxels and ard_lights() == original_lights
        and game.drops.get_child_count() == 0, "nenhum TP, luz nova, fogo, drop ou alteração nos %s voxels" % original_voxels.size())


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    result(await check_ardelume_cue(), "percurso de aviso, crista, dano, esquiva e saídas concluído")
    if paused:
        await press("pause")
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Aviso e crista de Ardelume: ", failures, " falhas; ", notices.size(), " avisos; ",
        sweep_samples, " amostras; ", active_windups, " intervalos ativos")
    quit(int(failures != 0))
