extends "res://tools/check_dona_brota_scene.gd"
## Sobrevivência/Pacífico descartável, Godot 4.7.2 em relógio real.
## A única posição gravada no save é o início no corredor natural.

const EXIT_MARK := Vector3i(-210, 15, 438)
const INSIDE_NORTH := Vector3(-207.5, 15.02, 438.20)
const OUTSIDE_NORTH := Vector3(-207.5, 15.02, 437.5)

var active_frames := 0
var watched: Node3D
var samples: Array[Dictionary] = []
var measured_windows := 0
var measured_eruption := 0
var fixed_circle := true
var root_only_on_signal := true
var correct_timing := true
var visual_progress := true
var warning_mesh := 0
var teleports := 0
var terrain_edits := 0
var watched_bounds := AABB()
var hurt_samples: Array[Dictionary] = []


func create_disposable() -> bool:
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world("Dona Brota aviso QA", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var p := feet(APPROACH[0])
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func cue_visible(kind: StringName) -> bool:
    var cue: MeshInstance3D = encounter.get(kind)
    return is_instance_valid(cue) and cue.is_visible_in_tree()


func state_of(kind: StringName) -> Dictionary:
    var cue: MeshInstance3D = encounter.get(kind)
    if not is_instance_valid(cue) or cue.mesh == null:
        return {}
    var tween: Tween
    var travel := -1.0
    if kind == &"warning":
        tween = cue.get("_animation") as Tween
        var mat := cue.material_override as ShaderMaterial
        if is_instance_valid(mat):
            var value: Variant = mat.get_shader_parameter("travel")
            travel = float(value) if typeof(value) in [TYPE_FLOAT, TYPE_INT] else -1.0
    else:
        tween = encounter.get("_eruption_tween") as Tween
    return {"id": cue.get_instance_id(), "mesh": cue.mesh.get_instance_id(), "pos": cue.global_position,
        "scale": cue.scale, "visible": cue.is_visible_in_tree(), "travel": travel,
        "tween": tween.get_instance_id() if is_instance_valid(tween) else 0}


func max_rim() -> float:
    var cue: MeshInstance3D = encounter.warning
    if not is_instance_valid(cue) or cue.mesh == null or cue.mesh.get_surface_count() != 1:
        return -1.0
    var data := cue.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    var radial := 0.0
    for v: Vector3 in vertices:
        radial = maxf(radial, Vector2(v.x, v.z).length())
        if absf(v.y) > 0.001:
            return -1.0
    return radial


func seconds_between(start: int, end: int) -> float:
    return float(end - start) / Engine.physics_ticks_per_second


func on_telegraph(point: Vector3, radius: float, duration: float) -> void:
    super.on_telegraph(point, radius, duration)
    var cue := state_of(&"warning")
    samples.append({"point": point, "radius": radius, "duration": duration, "frames": active_frames,
        "previous": 0.0, "warning": cue, "impact": -1, "exposed": -1, "move": 0.0})
    var pos: Vector3 = game.player.global_position
    var bounds: AABB = encounter.arena.bounds
    fixed_circle = (fixed_circle and not cue.is_empty() and cue.visible and cue.tween != 0 and absf(cue.travel) <= 0.001
        and cue.pos.is_equal_approx(point + Vector3.UP * 0.035) and cue.scale == Vector3(radius, 1.0, radius)
        and absf(max_rim() - 1.0) < 0.001 and absf(radius - 1.35) < 0.001 and is_equal_approx(duration, 1.10)
        and bounds.has_point(point + Vector3.UP * 0.02) and planar(pos, point) < 0.02
        and (warning_mesh == 0 or warning_mesh == int(cue.mesh)))
    if not cue.is_empty():
        warning_mesh = cue.mesh
    root_only_on_signal = root_only_on_signal and not cue_visible(&"eruption")


func tick_brota_cue() -> void:
    if paused:
        return
    active_frames += 1
    if not is_instance_valid(watched) or samples.is_empty() or watched.phase != &"windup":
        return
    var record: Dictionary = samples.back()
    var cue := state_of(&"warning")
    var distance := planar(game.player.global_position, record.point)
    record.move = maxf(record.move, distance)
    fixed_circle = (fixed_circle and not cue.is_empty() and cue.visible
        and cue.id == record.warning.id and cue.pos == record.warning.pos and cue.scale == record.warning.scale
        and cue.mesh == record.warning.mesh and not cue_visible(&"eruption"))
    visual_progress = (visual_progress and not cue.is_empty()
        and cue.travel >= float(record.previous) - 0.001 and cue.travel <= 1.001)
    if not cue.is_empty():
        record.previous = cue.travel


func on_eruption(point: Vector3, radius: float) -> void:
    super.on_eruption(point, radius)
    if samples.is_empty():
        root_only_on_signal = false
        return
    var record: Dictionary = samples.back()
    record.impact = active_frames
    record.hp = game.stats.health
    record.gear = game.inventory.armor_reduction()
    record.target = game.player.global_position
    var effect := state_of(&"eruption")
    var cue := state_of(&"warning")
    var elapsed := seconds_between(record.frames, active_frames)
    correct_timing = correct_timing and absf(elapsed - 1.10) <= 0.034
    root_only_on_signal = (root_only_on_signal and not effect.is_empty() and effect.visible
        and effect.pos.is_equal_approx(point) and absf(effect.scale.x - radius) < 0.001
        and absf(effect.scale.z - radius) < 0.001 and effect.tween != 0
        and (cue.is_empty() or (not cue.visible and cue.tween == 0 and cue.travel == 0.0))
        and point == record.point and is_equal_approx(radius, float(record.radius)))
    print("BROTA CUE aviso ", telegraphs, " → erupção ", elapsed, " s ativos; raio=", radius)


func on_player_hurt() -> void:
    super.on_player_hurt()
    if samples.is_empty():
        return
    var record: Dictionary = samples.back()
    if int(record.impact) == active_frames and planar(record.target, record.point) <= float(record.radius):
        hurt_samples.append({"actual": float(record.hp) - float(game.stats.health),
            "expected": 5.5 * (1.0 - float(record.gear))})


func brota_phase(phase: StringName) -> void:
    if samples.is_empty():
        return
    var record: Dictionary = samples.back()
    if phase == &"eruption":
        root_only_on_signal = root_only_on_signal and not cue_visible(&"warning") and not cue_visible(&"eruption")
    elif phase == &"exposed":
        if int(record.impact) < 0:
            correct_timing = false
            return
        var gap := seconds_between(record.impact, active_frames)
        correct_timing = correct_timing and absf(gap - 0.26) <= 0.035
        record.exposed = active_frames
        measured_eruption += 1
        print("BROTA CUE duração erupção=", gap)
    elif phase == &"idle" and int(record.exposed) >= 0 and watched.is_physics_processing():
        var width := seconds_between(record.exposed, active_frames)
        correct_timing = correct_timing and absf(width - 2.60) <= 0.035
        measured_windows += 1
        print("BROTA CUE duração exposição=", width)


func bind_cue_actor(actor: Node3D) -> void:
    watched = actor
    actor.telegraph.connect(on_telegraph)
    actor.eruption_at.connect(on_eruption)
    actor.phase_changed.connect(brota_phase)


func cue_actor_added(node: Node) -> void:
    if node.has_signal("eruption_at"):
        bind_cue_actor.call_deferred(node)


func wait_brota_phase(target: StringName, cap := 380) -> bool:
    for i in cap:
        if not is_instance_valid(watched) or game.stats.dead:
            return false
        if watched.phase == target:
            return true
        await physics_frame
    return false


func wait_brota_notice(after: int, cap := 360) -> bool:
    for i in cap:
        if telegraphs > after:
            return true
        if not is_instance_valid(watched) or game.stats.dead:
            return false
        await physics_frame
    return false


func freeze_brota(kind: StringName, phase: StringName) -> bool:
    var before := state_of(kind)
    if not result(watched.phase == phase and not before.is_empty() and before.visible and before.tween != 0,
            "pausa ensaiada na fase real %s com Tween ativo" % phase):
        return false
    await press("pause")
    var frozen := state_of(kind)
    var attacks := [telegraphs, eruptions, player_hurt_events, active_frames]
    var clock: float = watched.get("_phase_time")
    if not result(paused and game.pause_menu.visible and watched.phase == phase and frozen.id == before.id
            and frozen.mesh == before.mesh and frozen.tween == before.tween,
            "Pause por Input mantém o nó, a malha e o Tween de %s" % kind):
        return false
    await ticks(90)
    if not result(paused and state_of(kind) == frozen and [telegraphs, eruptions, player_hurt_events, active_frames] == attacks
            and watched.get("_phase_time") == clock, "1,50 s de pausa não avançam relógio, efeito nem dano"):
        return false
    await press("pause")
    await ticks(3)
    var after := state_of(kind)
    return result(not paused and not game.pause_menu.visible and not after.is_empty() and after.id == frozen.id
        and after.mesh == frozen.mesh and ((kind == &"warning" and after.travel > frozen.travel)
        or (kind == &"eruption" and absf(after.scale.y - frozen.scale.y) > 0.001)),
        "retomar por Input faz o mesmo efeito avançar, sem nascer outro ataque")


func swing_brota() -> float:
    stop_motion()
    look_at_point(watched.global_position + Vector3.UP * 1.15)
    if not can_strike(watched):
        return -1.0
    var hp: float = watched.hp
    await press("attack")
    return hp - float(watched.hp)


func positive_and_dodge(a: Vector3, b: Vector3) -> bool:
    if not result(await wait_brota_notice(0), "aviso inaugural observado direto do ator"):
        return false
    await ticks(15)
    if not await freeze_brota(&"warning", &"windup"):
        return false
    if not result(await wait_brota_phase(&"eruption") and player_hurt_events == 1 and hurt_samples.size() == 1
            and absf(float(hurt_samples[0].actual) - float(hurt_samples[0].expected)) < 0.08,
            "ficar dentro do círculo produz uma pancada de 5,5 HP brutos, descontada a armadura"):
        return false
    await ticks(5)
    if not await freeze_brota(&"eruption", &"eruption"):
        return false
    if not await wait_brota_phase(&"exposed"):
        return false
    await ticks(10)
    if not result(not cue_visible(&"eruption") and not cue_visible(&"warning"),
            "raiz recolhe naturalmente e tanto raiz quanto aviso somem durante a exposição"):
        return false
    var previous := telegraphs
    if not result(await visit(a, 0.18) and await wait_brota_notice(previous),
            "volta à faixa seca antes do aviso seguinte, com ângulo de mira real"):
        return false
    var stamp: Dictionary = samples.back()
    var current := player_hurt_events
    var before_guard := await swing_brota()
    if not result(before_guard > 0.0 and await visit(b, 0.16, 85) and watched.phase == &"windup"
            and planar(game.player.global_position, stamp.point) > float(stamp.radius) + 0.10
            and stamp.point == telegraph_point, "golpe na guarda e esquiva a pé; círculo não segue o jogador"):
        return false
    if not result(await wait_brota_phase(&"exposed") and player_hurt_events == current
            and int(stamp.impact) >= 0 and float(stamp.move) > float(stamp.radius),
            "raiz nasce no ponto original e não atinge quem saiu do círculo"):
        return false
    var in_window := await swing_brota()
    return result(in_window >= before_guard * 3.95,
        "mesmo golpe e mira: exposição recebe quatro vezes o dano da guarda")


func inside_north() -> bool:
    return (await visit(INSIDE_NORTH, 0.12) and watched.is_physics_processing()
        and encounter.arena.bounds.has_point(game.player.global_position) and game.player.body.on_floor)


func cross_outside(hp: float, max_ticks: int) -> bool:
    var bounds: AABB = encounter.arena.bounds
    for i in max_ticks:
        steer_to(OUTSIDE_NORTH, 0.13)
        if not bounds.has_point(game.player.global_position):
            stop_motion()
            for pause_tick in 4:
                if not watched.is_physics_processing():
                    break
                await physics_frame
            return live_suspend(hp)
        await physics_frame
    stop_motion()
    print("BROTA CUE saída não cruzou: ", game.player.global_position, " bounds=", bounds)
    return false


func live_suspend(hp: float) -> bool:
    var warning := state_of(&"warning")
    var root_case := state_of(&"eruption")
    return (active_boss() == watched and not watched.is_physics_processing()
        and is_equal_approx(watched.hp, hp) and not cue_visible(&"warning") and not cue_visible(&"eruption")
        and (warning.is_empty() or (warning.tween == 0 and warning.travel == 0.0))
        and (root_case.is_empty() or root_case.tween == 0))


func test_brota_egress() -> bool:
    if not result(await visit(feet(EXIT_MARK), 0.18) and await inside_north(),
            "soleira norte alcançada pelo corredor de piso seco"):
        return false
    var hp: float = watched.hp
    var n := telegraphs
    if not result(await wait_brota_notice(n) and cue_visible(&"warning"),
            "saída de teste começa no círculo ativo, antes da erupção"):
        return false
    var impacts := eruptions
    var hurt := player_hurt_events
    if not result(await cross_outside(hp, 54) and eruptions == impacts, "cruzar a soleira cancela aviso e Tween"):
        return false
    await ticks(80)
    if not result(eruptions == impacts and player_hurt_events == hurt and live_suspend(hp),
            "fora da arena não aparece atraso nem muda a instância/HP"):
        return false
    if not result(await inside_north() and active_boss() == watched and not is_instance_valid(encounter.marker)
            and is_equal_approx(watched.hp, hp), "reentrada conserva a Dona e não recria o foco"):
        return false
    if not await wait_brota_notice(n + 1) or not await visit(feet(EXIT_MARK), 0.18):
        return false
    if not await wait_brota_phase(&"exposed"):
        return false
    n = telegraphs
    if not result(await wait_brota_notice(n) and await inside_north()
            and planar(game.player.global_position, telegraph_point) > 1.48
            and watched.phase == &"windup", "segundo passe trava o círculo longe da soleira antes de cruzar"):
        return false
    if not result(await wait_brota_phase(&"eruption") and cue_visible(&"eruption") and player_hurt_events == hurt,
            "segunda saída começa exatamente com raiz viva e jogador fora do raio"):
        return false
    var live_ticks := active_frames
    impacts = eruptions
    if not result(await cross_outside(hp, 22) and active_frames - live_ticks < 21,
            "cruzar a soleira enquanto o Tween de raiz ainda atuaria apaga-o de imediato"):
        return false
    await ticks(80)
    if not result(eruptions == impacts and player_hurt_events == hurt and live_suspend(hp),
            "a raiz retirada não retorna nem acerta a passagem seca"):
        return false
    return result(await inside_north() and active_boss() == watched and is_equal_approx(watched.hp, hp)
        and not is_instance_valid(encounter.marker), "reentrada mantém a mesma vida, sem respawn ou foco novo")


func sample_terrain() -> PackedByteArray:
    var data := PackedByteArray()
    var lo := Vector3i(watched_bounds.position.floor())
    var hi := Vector3i(watched_bounds.end.ceil())
    for x in range(lo.x, hi.x):
        for y in range(lo.y, hi.y):
            for z in range(lo.z, hi.z):
                data.append(game.world.get_block(x, y, z))
    return data


func cue_trial() -> bool:
    if not result(await create_disposable(), "abre o corredor descartável em Sobrevivência/Pacífico"):
        return false
    game.player.teleported.connect(func(_p: Vector3) -> void: teleports += 1)
    game.player.hurt.connect(on_player_hurt)
    physics_frame.connect(tick_brota_cue)
    if not result(await visit(feet(APPROACH[1]), 0.28) and await walk_grotto() and await ready_arena()
            and game.root_grotto.theme == &"roots", "entra na Gruta da Raiz pelo corredor natural"):
        return false
    var arena: Dictionary = encounter.arena
    if not result(await move_to_focal_lane(arena) and active_boss() == null and is_instance_valid(encounter.marker),
            "chega a pé ao foco voluntário, sem invocação automática"):
        return false
    await ticks(30)
    equip_kit()
    watched_bounds = arena.bounds
    var terrain := sample_terrain()
    game.world.block_changed.connect(func(p: Vector3i, a: int, b: int) -> void:
        if a != b and watched_bounds.has_point(Vector3(p) + Vector3.ONE * 0.5):
            terrain_edits += 1)
    encounter.child_entered_tree.connect(cue_actor_added)
    await use_at(Vector3(arena.pedestal) + Vector3(0.5, 0.10, 0.5))
    if not result(is_instance_valid(watched) and active_boss() == watched and is_equal_approx(watched.hp, 32.0),
            "RMB olhando no foco invoca uma única Dona Brota com 32 HP"):
        return false
    var a := feet(arena.pedestal + Vector3i(2, 0, -2))
    var b := feet(arena.pedestal + Vector3i(2, 0, -4))
    if not await positive_and_dodge(a, b) or not await test_brota_egress():
        return false
    if not result(fixed_circle and visual_progress and root_only_on_signal and locked_point_kept and impact_visual_stable
            and correct_timing and measured_windows >= 2 and measured_eruption >= 3 and teleports == 0,
            "raio 1,35; aviso 1,10 s, erupção 0,26 s e exposição 2,60 s no relógio ativo"):
        print("BROTA CUE flags: círculo=", fixed_circle, " progresso=", visual_progress,
            " sinais=", root_only_on_signal, " ponto=", locked_point_kept, " raiz=", impact_visual_stable,
            " tempos=", correct_timing, " janelas=", measured_windows, " erupções=", measured_eruption)
        return false
    return result(terrain == sample_terrain() and terrain_edits == 0 and not game.stats.dead,
        "sem teleporte, edição de solo ou mudanças nos %s voxels amostrados" % terrain.size())


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    result(await cue_trial(), "fixture conclui pausas, hit e esquiva, guarda e duas saídas por Input")
    if paused:
        await press("pause")
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Aviso da Dona Brota: ", failures, " falhas; ", telegraphs, " avisos; ", eruptions,
        " erupções; ", measured_windows, " janelas completas")
    quit(int(failures != 0))
