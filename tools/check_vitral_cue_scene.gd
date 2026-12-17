extends "res://tools/check_vitral_seal_scene.gd"
## Cena real Godot 4.7.2. Input normal de invocação, pausa, ataque, esquiva
## e coleta; amostras de malha/material são headless, não são pixels/GPU.
## Não força fase, HP, posição ou progresso do aviso.

var active_ticks := 0
var cue_actor: Node3D
var cues: Array[Dictionary] = []
var initial_whole := true
var monotonic := true
var finish_timings := true
var no_extra_light := true
var impact_style_ok := true
var no_other_field := true
var stable_node_and_mesh := true
var watch_light_ids: Array[int] = []
var watch_floor := {}
var checks_covered := false


func cue_light_ids() -> Array[int]:
    var lights: Array[int] = []
    for node: Node in game.find_children("*","Light3D",true,false):
        if not node.is_queued_for_deletion():
            lights.append(node.get_instance_id())
    lights.sort()
    return lights


func sample_floor(around: Vector3) -> Dictionary:
    var data := {}
    var cell := Vector3i(around.floor())
    for dx in range(-4,5):
        for dz in range(-4,5):
            var p := cell + Vector3i(dx,0,dz)
            data[p] = [game.world.get_block(p.x,p.y,p.z),game.world.local_light(p),
                game.world.emitter_light(p),game.world.allows_hostile_light(p)]
    return data


func has_no_extra_light(point: Vector3) -> bool:
    return cue_light_ids() == watch_light_ids and sample_floor(point) == watch_floor


func cue_mesh() -> MeshInstance3D:
    if not is_instance_valid(encounter):
        return null
    return encounter.warning as MeshInstance3D


func cue_material() -> ShaderMaterial:
    var node := cue_mesh()
    return node.material_override as ShaderMaterial if is_instance_valid(node) else null


func progress_uniform() -> float:
    var m := cue_material()
    if not is_instance_valid(m):
        return -1.0
    var p: Variant = m.get_shader_parameter("warning_progress")
    return float(p) if typeof(p) in [TYPE_FLOAT,TYPE_INT] else -1.0


func mode_uniform() -> bool:
    var m := cue_material()
    if not is_instance_valid(m):
        return false
    var value: Variant = m.get_shader_parameter("refraction")
    return (typeof(value) == TYPE_BOOL and value) or (typeof(value) in [TYPE_INT,TYPE_FLOAT] and float(value) > 0.5)


func no_live_cue_animation() -> bool:
    var node := cue_mesh()
    if not is_instance_valid(node):
        return true
    var tween: Variant = node.get("_animation")
    return tween == null or (tween is Tween and (not tween.is_valid() or not tween.is_running()))


func entire_cross_on_floor(at: Vector3, length: float, width: float) -> bool:
    var node := cue_mesh()
    if not is_instance_valid(node) or node.mesh == null or node.mesh.get_surface_count() != 1:
        return false
    var arrays := node.mesh.surface_get_arrays(0)
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    if points.size() < 12 or (not indices.is_empty() and indices.size() != 30):
        return false
    var min_x := INF
    var max_x := -INF
    var min_z := INF
    var max_z := -INF
    var narrow_width := false
    for p in points:
        var vertex: Vector3 = node.to_global(p) - at
        if vertex.y < -0.01 or vertex.y > 0.09                 or (absf(vertex.x) > width + 0.01 and absf(vertex.z) > width + 0.01):
            return false
        narrow_width = narrow_width or absf(absf(vertex.x) - width) < 0.015 and absf(absf(vertex.z) - width) < 0.015
        min_x = minf(min_x,vertex.x)
        max_x = maxf(max_x,vertex.x)
        min_z = minf(min_z,vertex.z)
        max_z = maxf(max_z,vertex.z)
    return narrow_width and absf(min_x + length) < 0.04 and absf(max_x - length) < 0.04         and absf(min_z + length) < 0.04 and absf(max_z - length) < 0.04


func sample_cue_physics() -> void:
    # Frame global de física avança mesmo no PauseMenu; o contador ativo
    # mede só ticks no relógio do jogo, sem que a pausa altere o intervalo.
    if paused:
        return
    active_ticks += 1
    if cues.is_empty() or not is_instance_valid(cue_actor) or cue_actor.phase != &"windup" or not cue_epoch_has_warning:
        return
    var sample: Dictionary = cues.back()
    var node := cue_mesh()
    if not is_instance_valid(node) or not node.is_visible_in_tree() or mode_uniform():
        monotonic = false
        return
    var p := progress_uniform()
    monotonic = monotonic and p >= 0.0 and p <= 1.0001 and p >= float(sample.progress) - 0.0001
    stable_node_and_mesh = stable_node_and_mesh and node.get_instance_id() == sample.node         and node.mesh.get_instance_id() == sample.mesh and node.global_transform.is_equal_approx(sample.xform)
    sample.progress = p
    sample.samples += 1
    sample.top = maxf(float(sample.top),p)


func vitral_telegraph(point: Vector3, length: float, width: float, duration: float) -> void:
    super.vitral_telegraph(point,length,width,duration)
    var node := cue_mesh()
    var p := progress_uniform()
    no_extra_light = no_extra_light and has_no_extra_light(point)
    initial_whole = initial_whole and is_instance_valid(node) and node.is_visible_in_tree() and not mode_uniform()         and p >= 0.0 and p <= 0.04 and entire_cross_on_floor(point,length,width)
    cues.append({
        "start":active_ticks, "duration":duration,"progress":p,"top":p,"samples":0,
        "node":node.get_instance_id() if is_instance_valid(node) else 0,
        "mesh":node.mesh.get_instance_id() if is_instance_valid(node) and node.mesh != null else 0,
        "xform":node.global_transform if is_instance_valid(node) else Transform3D.IDENTITY,
        "impact":-1,"exposure":-1,"idle":-1,"before_hp":-1.0,"damage":0.0,"harmed":0,
    })


func vitral_impact(point: Vector3, length: float, width: float) -> void:
    if not cue_epoch_has_warning or cues.is_empty():
        return
    # O shader pode trocar parâmetro ou instância de material. A identidade
    # importante é a malha e o nó, não o ID do recurso de apresentação.
    impact_count += 1
    geometry_kept = geometry_kept and warning_count > last_impact_warning and point.is_equal_approx(center)         and is_equal_approx(length,half_length) and is_equal_approx(width,half_width)
    last_impact_warning = warning_count
    observe_vitral_cue(point)
    var sample: Dictionary = cues.back()
    var node := cue_mesh()
    sample.impact = active_ticks
    sample.before_hp = game.stats.health
    stable_node_and_mesh = stable_node_and_mesh and is_instance_valid(node) and node.get_instance_id() == sample.node         and node.mesh.get_instance_id() == sample.mesh and node.global_transform.is_equal_approx(sample.xform)
    impact_style_ok = impact_style_ok and mode_uniform() and no_live_cue_animation()
    finish_timings = finish_timings and absf(seconds_since(sample.start,active_ticks) - 1.24) < 0.05         and is_equal_approx(float(sample.duration),1.24) and sample.samples > 55 and sample.top > 0.90
    no_other_field = no_other_field and entire_cross_on_floor(point,length,width)
    no_extra_light = no_extra_light and has_no_extra_light(point)
    print("CUE impacto aviso=",warning_count," t=",seconds_since(sample.start,sample.impact)," progresso=",sample.top)


func seconds_since(a: int, b: int) -> float:
    return float(b - a) / Engine.physics_ticks_per_second


func cue_phase(name: StringName) -> void:
    if cues.is_empty():
        return
    var sample: Dictionary = cues.back()
    if name == &"exposed" and int(sample.impact) >= 0:
        sample.exposure = active_ticks
        var cross := cue_mesh()
        no_exposed_stripe = no_exposed_stripe and (not is_instance_valid(cross) or not cross.is_visible_in_tree())             and no_live_cue_animation()
        finish_timings = finish_timings and absf(seconds_since(sample.impact,sample.exposure) - 0.28) < 0.045
    if name == &"idle" and int(sample.exposure) >= 0 and int(sample.idle) < 0:
        sample.idle = active_ticks
        finish_timings = finish_timings and absf(seconds_since(sample.exposure,sample.idle) - 2.65) < 0.045


func on_cue_hurt() -> void:
    on_player_hurt()
    if not is_instance_valid(cue_actor) or cue_actor.phase != &"refraction" or cues.is_empty():
        return
    var sample: Dictionary = cues.back()
    if int(sample.impact) >= 0 and int(sample.exposure) < 0:
        sample.harmed += 1
        sample.damage = float(sample.before_hp) - float(game.stats.health)


func connect_cue_actor(actor: Node3D) -> void:
    cue_actor = actor
    watch_vitral(actor)
    actor.phase_changed.connect(cue_phase)


func cue_child_entered(node: Node) -> void:
    if node.has_signal("refraction_at"):
        connect_cue_actor.call_deferred(node)


func wait_actual_phase(target: StringName, limit := 500) -> bool:
    for i in limit:
        if not is_instance_valid(cue_actor) or game.stats.dead:
            return false
        if cue_actor.phase == target:
            return true
        await physics_frame
    return false


func wait_actual_notice(after: int, limit := 530) -> bool:
    for i in limit:
        if warning_count > after and is_instance_valid(cue_actor) and cue_actor.phase == &"windup":
            return true
        if game.stats.dead:
            return false
        await physics_frame
    return false


func check_pause_at_notice() -> bool:
    for i in 295:
        if is_instance_valid(cue_actor) and cue_actor.phase == &"windup" and progress_uniform() >= 0.24:
            break
        await physics_frame
    if not result(is_instance_valid(cue_actor) and cue_actor.phase == &"windup" and progress_uniform() >= 0.24
            and progress_uniform() < 0.70, "aviso cresce de zero com cruz inteira já visível no piso"):
        return false
    var seen := warning_count
    var timed := impact_count
    stop_motion()
    await press("pause")
    if not result(paused and game.pause_menu.visible, "pausa do jogo foi aberta pelo input real"):
        return false
    var snapshot_progress := progress_uniform()
    var snapshot_tick := active_ticks
    var snapshot_id := cue_mesh().get_instance_id()
    await ticks(96)
    if not result(paused and warning_count == seen and impact_count == timed and active_ticks == snapshot_tick
            and progress_uniform() >= 0.0 and is_equal_approx(progress_uniform(),snapshot_progress)
            and cue_mesh().get_instance_id() == snapshot_id and cue_actor.phase == &"windup",
            "1,6 s de menu pausado congela animação e telegráfo, sem avanço ou golpe"):
        return false
    await press("pause")
    await ticks(8)
    return result(not paused and not game.pause_menu.visible and cue_actor.phase == &"windup"
        and progress_uniform() > snapshot_progress and warning_count == seen and cue_mesh().get_instance_id() == snapshot_id,
        "retomar por Input continua do mesmo progresso e nó, sem reiniciar ou criar outro aviso")


func positive_cross_hit() -> bool:
    # Está no quadrante seguro durante a pausa. No ciclo seguinte fica
    # sobre um braço e não esquiva: o dano deve continuar vivo e único.
    if not await wait_actual_phase(&"exposed") or not await walk_vitral(TO_WARNING_AXIS):
        return false
    var serial := warning_count
    if not result(await wait_actual_notice(serial) and in_cross(game.player.global_position),
            "controle positivo fica de pé no braço da cruz anunciada"):
        return false
    var expect_damage: float = 6.0 * (1.0 - game.inventory.armor_reduction())
    var before_hurt := player_hurt_events
    if not await wait_actual_phase(&"exposed"):
        return false
    var sample: Dictionary = cues.back()
    return result(player_hurt_events == before_hurt + 1 and sample.harmed == 1
        and absf(float(sample.damage) - expect_damage) < 0.08,
        "ficar na faixa causa um único dano de refração, igual à regra de 6 HP antes da armadura")


func spark_defeat() -> bool:
    if not result(await ready_vitral() and await walk_vitral(TO_FOCUS) and active_boss() == null,
            "chega a pé ao foco opcional de Vitral sem invocação automática"):
        return false
    full_kit()
    intended_pedestal = encounter.pedestal.global_position
    var boss_floor: Vector3 = encounter.arena.boss
    watch_light_ids = cue_light_ids()
    watch_floor = sample_floor(boss_floor)
    encounter.child_entered_tree.connect(cue_child_entered)
    await use_at(intended_pedestal + Vector3.UP * 0.10)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and cue_actor == actor and local_vitral_actors() == 1,
            "RMB mirado invoca exatamente um Vitral e liga observadores de cena"):
        return false
    if not await check_pause_at_notice() or not await positive_cross_hit():
        return false
    if not result(await walk_vitral(TO_WARNING_AXIS) and await duel_vitral(actor,true) and escaped_cross
            and observed_attack > 0.0 and armor_held,
            "esquiva diagonal por Input evita a cruz, guarda rebate e janela aplica dano"):
        return false
    if not await retreat_and_return(actor):
        return false
    if not result(await duel_vitral(actor,false), "voltar reativa o mesmo Vitral; vitória por ataques normais"):
        return false
    await process_frame
    if not result(initial_whole and monotonic and stable_node_and_mesh and cue_reused and geometry_kept,
            "aviso progride monotonicamente, mantém cruz completa no piso e reutiliza o mesmo nó/malha"):
        return false
    var full_cycle := false
    for window: Dictionary in cues:
        if int(window.impact) >= 0 and int(window.exposure) >= 0 and int(window.idle) >= 0:
            full_cycle = true
            break
    if not result(full_cycle and finish_timings and no_exposed_stripe and impact_style_ok and no_other_field
            and no_extra_light and cue_light_ids() == watch_light_ids and impact_count >= 2,
            "1,24/0,28/2,65 s medidos no relógio ativo; impacto troca estado, janela limpa e sem luz/volume novo"):
        return false
    return result(vitral_victory(game.meta) and pending() and not claimed() and count_seals() == 0 and no_loose_seals(),
        "vitória e direito ao único Selo do Prisma intactos, sem autoentrega ou drop")


func cue_scene_main() -> void:
    if not result(await create_reward_world(false), "mundo descartável Sobrevivência/Pacífico CBT1/v3 na galeria leste"):
        return
    game.player.teleported.connect(on_vitral_teleport)
    game.player.hurt.connect(on_cue_hurt)
    physics_frame.connect(sample_cue_physics)
    settings.auto_jump = true
    if not result(await walk_vitral(ENTRY_ROUTE), "caminha pela galeria natural até a Catedral, sem voo"):
        return
    if not await spark_defeat():
        return
    await claim_won_reward()
    var disk: Dictionary = root.get_node("SaveManager").load_meta(world_id)
    checks_covered = result(vitral_victory(disk) and disk.get("vitral_seal",false) == true and saved_count(disk) == 1
        and claimed() and count_seals() == 1 and active_boss() == null and reward_node() == null and teleport_count == 0,
        "a mesma vitória e um selo único persistem após reabrir, sem respawn nem teleporte")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await cue_scene_main()
    if paused:
        await press("pause")
    stop_motion()
    result(checks_covered,"cenário cobriu visual, pausa, combate, selo e reload sem saída silenciosa")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("Aviso de Vitral na cena: ",failures," falhas; avisos=",warning_count," impactos=",impact_count)
    quit(int(failures != 0))
