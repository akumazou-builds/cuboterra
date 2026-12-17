extends "res://tools/check_ferrum_seal_scene.gd"
## Cena real 4.7.2 com input normal de pausa, vitória e selo. Observa
## uniforms/arrays no headless; não diz como pixels ou contraste aparecem.
## As três placas conservam o timing/raio/dano prévios e nenhuma edição
## direta de estado do chefe, da física ou de terreno é usada.
const DISC_SUPPORT := 0
const NUMBER_SUPPORT := 2

var live_frames := 0
var observed_ferrum: Node3D
var cue_shapes_ok := true
var seq_shader_ok := true
var cue_hides_ok := true
var fade_ok := true
var number_tags_ok := true
var core_untouched := true
var unchanged_scene_light := true
var matched_flash_pause := false
var planned_set: Array[Vector3] = []
var timing_tail_count := 0
var finished_flashes := 0
var suspended_frames := 0
var active_fade_index := -1
var latest_fade := 0.0
var prior_lights: Array[int] = []
var measurements: Array[Dictionary] = []
var cue_complete := false


func fixed_scene_lights() -> Array[int]:
    var nodes: Array[int] = []
    for child: Node in game.find_children("*","Light3D",true,false):
        if not child.is_queued_for_deletion():
            nodes.append(child.get_instance_id())
    nodes.sort()
    return nodes


func plate_mesh() -> MeshInstance3D:
    if not is_instance_valid(encounter):
        return null
    return encounter.warning as MeshInstance3D


func plate_material() -> ShaderMaterial:
    var mesh := plate_mesh()
    return mesh.material_override as ShaderMaterial if is_instance_valid(mesh) else null


func plate_uniform(label: String) -> Variant:
    var mat := plate_material()
    return mat.get_shader_parameter(label) if is_instance_valid(mat) else null


func shader_next() -> int:
    var a: Variant = plate_uniform("next_index")
    return int(a) if typeof(a) in [TYPE_INT,TYPE_FLOAT] else -10


func shader_current() -> int:
    var a: Variant = plate_uniform("impact_index")
    return int(a) if typeof(a) in [TYPE_INT,TYPE_FLOAT] else -10


func shader_spent() -> int:
    var a: Variant = plate_uniform("spent_mask")
    return int(a) if typeof(a) in [TYPE_INT,TYPE_FLOAT] else -10


func shader_fade() -> float:
    var a: Variant = plate_uniform("impact_fade")
    return float(a) if typeof(a) in [TYPE_INT,TYPE_FLOAT] else -1.0


func seconds_active(start: int, end: int) -> float:
    return float(end - start) / Engine.physics_ticks_per_second


func plate_light_data(pts: PackedVector3Array) -> Dictionary:
    var sample := {}
    for p: Vector3 in pts:
        var at := Vector3i(p.floor())
        sample[at] = [game.world.local_light(at),game.world.emitter_light(at),
            game.world.allows_hostile_light(at)]
    return sample


func correct_disc_geometry(points: PackedVector3Array, radius: float) -> bool:
    var board := plate_mesh()
    if not is_instance_valid(board) or board.mesh == null or board.mesh.get_surface_count() != 1:
        return false
    var data := board.mesh.surface_get_arrays(0)
    var positions: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
    if positions.is_empty() or uv.size() != positions.size() or points.size() != 3:
        return false
    var max_radii: Array[float] = [0.0,0.0,0.0]
    var found_numbers := {}
    for i in positions.size():
        var index := floori(uv[i].x)
        var shape := floori(uv[i].y)
        if index < 0 or index > 2:
            return false
        var world_pos := board.to_global(positions[i])
        var p: Vector3 = points[index]
        var separation := planar(world_pos,p)
        if separation > radius + 0.035 or world_pos.y < p.y - 0.008 or world_pos.y > p.y + 0.15:
            return false
        if shape == DISC_SUPPORT:
            max_radii[index] = maxf(max_radii[index],separation)
        elif shape == NUMBER_SUPPORT:
            found_numbers[index] = true
    for r in max_radii:
        if absf(r-radius) > 0.035:
            return false
    return found_numbers.size() == 3


func on_plate_tick() -> void:
    if paused:
        return
    live_frames += 1
    if not is_instance_valid(observed_ferrum) or observed_ferrum.hp <= 0.0:
        return
    if not observed_ferrum.is_physics_processing() and not encounter.duel_bounds.has_point(game.player.global_position):
        suspended_frames += 1
        var w := plate_mesh()
        cue_hides_ok = cue_hides_ok and (not is_instance_valid(w) or not w.is_visible_in_tree())
    if measurements.is_empty() or not warning_visible() or active_fade_index < 0:
        return
    var p := shader_fade()
    fade_ok = fade_ok and p >= 0.0 and p <= 1.001 and p <= latest_fade + 0.001
    latest_fade = p
    if p <= 0.001:
        finished_flashes += 1
        active_fade_index = -1


func alert_ferrum(points: PackedVector3Array, radius: float, duration: float, spacing: float) -> void:
    super.alert_ferrum(points,radius,duration,spacing)
    alerts.back()["live"] = live_frames
    active_fade_index = -1
    latest_fade = 0.0
    var board := plate_mesh()
    var ordered: Array[Vector3] = []
    for p: Vector3 in points:
        ordered.append(p)
    ordered.sort()
    if planned_set.is_empty():
        planned_set = ordered
    cue_shapes_ok = cue_shapes_ok and ordered == planned_set and is_equal_approx(radius,1.1)         and correct_disc_geometry(points,radius)
    number_tags_ok = number_tags_ok and has_numbered_mesh()
    seq_shader_ok = seq_shader_ok and shader_next() == 0 and shader_current() == -1 and shader_fade() <= 0.001 and shader_spent() == 0
    core_untouched = core_untouched and is_equal_approx(duration,1.1) and is_equal_approx(spacing,0.56)
    measurements.append({
        "params": [shader_next()], "spent": [shader_spent()],
        "frames": [],"hp": -1.0,"damage": 0.0,"hits": 0,
        "node": board.get_instance_id() if is_instance_valid(board) else 0,
        "mesh": board.mesh.get_instance_id() if is_instance_valid(board) and board.mesh != null else 0,
        "transform": board.global_transform if is_instance_valid(board) else Transform3D.IDENTITY,
        "light": plate_light_data(points),
    })


func impact_ferrum(index: int, center: Vector3, radius: float) -> void:
    super.impact_ferrum(index,center,radius)
    impacts.back()["live"] = live_frames
    if measurements.is_empty():
        return
    var data: Dictionary = measurements.back()
    var board := plate_mesh()
    var next := shader_next()
    var current := shader_current()
    var fade := shader_fade()
    data.params.append(next)
    data.spent.append(shader_spent())
    data.frames.append(live_frames)
    data.hp = game.stats.health
    seq_shader_ok = seq_shader_ok and current == index and next == (index + 1 if index < 2 else -1)
    seq_shader_ok = seq_shader_ok and fade > 0.97 and shader_spent() == ((1 << (index + 1)) - 1)
    var same_mesh: bool = is_instance_valid(board) and board.get_instance_id() == data.node         and board.mesh.get_instance_id() == data.mesh and board.global_transform.is_equal_approx(data.transform)
    cue_shapes_ok = cue_shapes_ok and same_mesh and correct_disc_geometry(alerts.back().points,radius)
    unchanged_scene_light = unchanged_scene_light and fixed_scene_lights() == prior_lights         and plate_light_data(alerts.back().points) == data.light
    latest_fade = fade
    active_fade_index = index
    print("FERRUM CUE placa=", index, " próxima=", next, " fade=", fade,
        " t=", seconds_active(alerts.back().live,live_frames))


func timed_ferrum_phase(phase: StringName) -> void:
    if phase != &"exposed" or measurements.is_empty():
        return
    var data: Dictionary = measurements.back()
    if data.frames.size() != 3:
        core_untouched = false
        return
    var then := seconds_active(data.frames.back(),live_frames)
    timing_tail_count += 1
    core_untouched = core_untouched and absf(then - 0.24) < 0.046
    seq_shader_ok = seq_shader_ok and data.params == [0,1,2,-1] and data.spent == [0,1,3,7]
    var board := plate_mesh()
    cue_hides_ok = cue_hides_ok and (not is_instance_valid(board) or (not board.is_visible_in_tree()
        and shader_fade() <= 0.001 and shader_next() == -1 and shader_current() == -1 and shader_spent() == 0))
    print("FERRUM CUE término da sequência ",data.params," janela abriu após ",then)


func track_ferrum(actor: Node3D) -> void:
    observed_ferrum = actor
    super.track_ferrum(actor)
    actor.phase_changed.connect(timed_ferrum_phase)


func observe_ferrum_cue_hurt() -> void:
    on_player_hurt()
    if not is_instance_valid(observed_ferrum) or observed_ferrum.phase != &"pulse" or measurements.is_empty():
        return
    var record: Dictionary = measurements.back()
    if not record.frames.is_empty() and int(record.frames.back()) == live_frames:
        record.hits += 1
        record.damage = float(record.hp) - float(game.stats.health)


func correct_sequence(seq: Array[Dictionary], alert: Dictionary) -> bool:
    if seq.size() != 3 or alert.points.size() != 3:
        return false
    for i in 3:
        var step: Dictionary = seq[i]
        if step.index != i or not step.center.is_equal_approx(alert.points[i])                 or not is_equal_approx(step.radius,float(alert.radius)):
            return false
        var scheduled := float(alert.duration) + float(i) * float(alert.spacing)
        if absf(seconds_active(alert.live,step.live) - scheduled) > 0.045:
            return false
    return true


func freeze_flash_by_menu(run: int) -> bool:
    # O primeiro impulso e o dano nativo já foram processados: o Pause
    # só é pressionado da próxima amostra do SceneTree, fora da emissão.
    for i in 102:
        if pattern_events(run).size() == 1:
            break
        await physics_frame
    if not result(pattern_events(run).size() == 1 and shader_current() == 0 and shader_next() == 1
            and shader_fade() > 0.24, "primeira placa gastou; o clarão acende e o destaque já aponta à placa 2"):
        return false
    await press("pause")
    if not result(paused and game.pause_menu.visible,"menu Pause aberto com Input durante o clarão"):
        return false
    var frozen_fade := shader_fade()
    var before := live_frames
    var instance := plate_mesh().get_instance_id()
    await ticks(76)
    if not result(paused and pattern_events(run).size() == 1 and live_frames == before
            and frozen_fade > 0.0 and is_equal_approx(shader_fade(),frozen_fade)
            and shader_current() == 0 and shader_next() == 1 and plate_mesh().get_instance_id() == instance,
            "1,27 s no menu não avança ataque nem brilho curto, e preserva o próximo indicador"):
        return false
    await press("pause")
    await ticks(2)
    matched_flash_pause = not paused and not game.pause_menu.visible and shader_fade() < frozen_fade         and shader_fade() >= 0.0 and pattern_events(run).size() == 1 and shader_next() == 1
    return result(matched_flash_pause,"retomar pelo menu faz o mesmo clarão terminar, sem pular placa")


func positive_cycle(actor: Node3D) -> bool:
    if alerts.is_empty() and actor.phase == &"windup":
        if not await wait_open_guard(actor) or not await walk_ferrum([FIRST_PLATE]):
            return false
    var before := player_hurt_events
    var expected: float = 5.0 * (1.0 - game.inventory.armor_reduction())
    if not result(not alerts.is_empty() or await wait_alert_after(0),"anúncio real tem três números e primeira placa em foco"):
        return false
    var run := alerts.size()
    var info: Dictionary = alerts.back()
    if not result(info.points.size() == 3 and planar(info.pos,info.points[0]) <= float(info.radius),
            "controle positivo fica na primeira placa em vez da zona de esquiva"):
        return false
    if not await freeze_flash_by_menu(run):
        return false
    if not result(await wait_open_guard(actor,390),"terminam três impactos e a janela vulnerável abre depois da pausa"):
        return false
    var data: Dictionary = measurements.back()
    if not result(correct_sequence(pattern_events(run),info) and data.params == [0,1,2,-1],
            "três impactos espaçados mudam a próxima de 0→1→2→nenhuma no relógio ativo"):
        return false
    return result(player_hurt_events == before + 1 and data.hits == 1 and absf(float(data.damage)-expected) < 0.08,
        "ficar em cima recebe 5 HP brutos uma única vez, descontada a armadura normal")


func cue_ferrum_fight() -> bool:
    if not result(await wait_ferrum() and not pending_reward() and reward_node() == null and active_boss() == null,
            "Galeria seca habilita só o altar voluntário antes de vencer"):
        return false
    kit_full()
    if not result(await walk_ferrum(TO_ALTAR_APPROACH) and await walk_ferrum([INSIDE_EDGE,FIRST_PLATE]),
            "caminha até o altar e a primeira placa em piso seco"):
        return false
    original_altar = encounter.pedestal.global_position
    prior_lights = fixed_scene_lights()
    encounter.child_entered_tree.connect(track_ferrum_on_entry)
    await use_at(original_altar + Vector3.UP * 0.26)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and is_equal_approx(actor.hp,48.0) and count_ferrum() == 1,
            "uso mirando chama um único Ferrúm, com a mesma vida inicial 48"):
        return false
    if not await positive_cycle(actor) or not await dodge_and_strike(actor):
        return false
    if not result(escaped_ferrum_cue(), "o teste de esquiva viu exatamente as três placas e passou vivo sem impacto adicional"):
        return false
    if not await pause_reenter(actor):
        return false
    if not result(suspended_frames > 40 and cue_hides_ok,
            "saída a pé mantém aviso oculto e sem impacto atrasado; o próximo ciclo recomeça limpo"):
        return false
    if not result(await finish_ferrum_fight(actor) and max_hit > 0.0,
            "vence Ferrúm por ataques reais em janelas de exposição"):
        return false
    await process_frame
    if not result(cue_shapes_ok and seq_shader_ok and number_tags_ok and feedback_ok and core_untouched
            and fade_ok and finished_flashes >= 5 and timing_tail_count >= 2 and cue_hides_ok and unchanged_scene_light,
        "números e raios fixos em um lote; placas gastas/destaque/flash separam estados sem luz ou volume novos"):
        return false
    return result(pending_reward() and not stamp(game.meta) and amount_seals() == 0
        and arena_terrain() == initial_terrain and no_loose_seals(),
        "vitória deixa Magnetita pendente como antes e mantém os 405 voxels da arena")


func escaped_ferrum_cue() -> bool:
    if measurements.size() < 2:
        return false
    var b: Dictionary = measurements.back()
    return b.frames.size() == 3 and int(b.hits) == 0 and b.params == [0,1,2,-1]


func ferrum_cue_main() -> void:
    if not result(await new_reward_world(false),"mundo descartável Sobrevivência/Pacífico na galeria natural"):
        return
    encounter = game.get("ferrum_encounter")
    game.player.teleported.connect(on_ferrum_teleport)
    game.player.hurt.connect(observe_ferrum_cue_hurt)
    physics_frame.connect(on_plate_tick)
    if not result(await walk_ferrum(Rust.RUST_ROUTE,1) and await wait_gallery(),
            "entra nas Galerias Ferruginosas a pé e sem teleporte"):
        return
    await ticks(26)
    initial_terrain = arena_terrain()
    if not await cue_ferrum_fight():
        return
    await check_fresh_reward()
    var disk: Dictionary = root.get_node("SaveManager").load_meta(world_id)
    cue_complete = result(claim_cycle_seen and opened_pending and opened_collected and stamp(disk) and won(disk)
        and saved_seal_amount(disk) == 1 and amount_seals() == 1 and not pending_reward() and active_boss() == null
        and reward_node() == null and teleports == 0 and arena_terrain() == initial_terrain,
        "o mesmo save reaberto conserva vitória e um Selo da Magnetita, sem respawn nem duplicação")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await ferrum_cue_main()
    if paused:
        await press("pause")
    stop_motion()
    result(cue_complete,"fixture percorreu combate, pausa, selo e reabertura; sem falha silenciosa")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Aviso de Ferrúm na cena: ",failures," falhas; ",alerts.size()," avisos, ",impacts.size(),
        " impactos, ",finished_flashes," clarões concluídos")
    quit(int(failures != 0))
