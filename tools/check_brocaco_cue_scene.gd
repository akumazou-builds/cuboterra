extends "res://tools/check_brocaco.gd"
## Em Godot 4.7.2 headless, o deslocamento é por Input desde o patamar
## de superfície, chave natural e portão. O visor é observado, não acionado.

const VISOR_MODE := {&"idle": 0, &"windup": 1, &"charge": 2, &"stunned": 3, &"recover": 0}

var actor: Node3D
var model: Node3D
var arena_center := Vector3.ZERO
var active_ticks := 0
var tracked_phase: StringName = &"idle"
var phase_since := -1
var windups: Array[float] = []
var charges: Array[float] = []
var stuns: Array[float] = []
var observed_modes := {}
var stable_lamp := true
var lamp_id := 0
var lamp_mesh := 0
var last_fill := 0.0
var distinct_fill := {}
var actual_charge := false
var hit_wall := false
var did_dodge := false
var charge_start := Vector3.INF
var charge_axis := Vector3.ZERO
var charge_start_hurt := 0
var hurt_count := 0
var teleports := 0
var direct_drill_ray := false
var armoured_damage := 0.0
var exposed_damage := 0.0
var completed := false


func check(ok: bool, title: String) -> bool:
    verify(ok, title)
    return ok


func visor_state() -> Dictionary:
    var lamp := model.get("_lamp") as MeshInstance3D if is_instance_valid(model) else null
    if not is_instance_valid(lamp) or lamp.mesh == null:
        return {}
    var mat := lamp.material_override as ShaderMaterial
    if not is_instance_valid(mat):
        return {}
    var drill := model.get("_drill") as Node3D
    return {"lamp": lamp.get_instance_id(), "mesh": lamp.mesh.get_instance_id(), "mat": mat.get_instance_id(),
        "mode": mat.get_shader_parameter("cue_mode"), "fill": mat.get_shader_parameter("cue_fill"),
        "pose": lamp.global_transform, "drill": drill.global_transform, "boss": actor.global_transform}


func elapsed(since: int) -> float:
    return float(active_ticks - since) / Engine.physics_ticks_per_second


func planar_distance(a: Vector3, b: Vector3) -> float:
    return Vector2(a.x - b.x, a.z - b.z).length()


func near_charge_wall(at: Vector3, bounds: AABB, inset: float) -> bool:
    var lo := bounds.position + Vector3(inset, 0.0, inset)
    var hi := bounds.end - Vector3(inset, 0.0, inset)
    return (absf(at.x - lo.x) < 0.030 or absf(at.x - hi.x) < 0.030
        or absf(at.z - lo.z) < 0.030 or absf(at.z - hi.z) < 0.030)


func boss_phase(next: StringName) -> void:
    if phase_since >= 0:
        var dt := elapsed(phase_since)
        if tracked_phase == &"windup" and next == &"charge":
            windups.append(dt)
        if tracked_phase == &"charge":
            charges.append(dt)
            var body: RefCounted = actor.get("body")
            var inset: float = actor.BODY_RADIUS
            var bounds: AABB = actor.get("_arena")
            var p: Vector3 = game.player.global_position
            var offset := p - charge_start
            var lateral := absf(offset.x * charge_axis.z - offset.z * charge_axis.x)
            var target: AABB = actor.get("_target_bounds")
            if next == &"stunned":
                var moved := planar_distance(actor.global_position, charge_start)
                var collision: bool = (body.blocked_x or body.blocked_z or near_charge_wall(actor.global_position, bounds, inset))
                hit_wall = hit_wall or (collision and moved > 0.6)
                did_dodge = did_dodge or (lateral > actor.CHARGE_HIT_HALF_WIDTH + 0.10
                    and hurt_count == charge_start_hurt and target.has_point(p) and collision and moved > 0.6)
                print("BROCAÇO visor: charge→stunned ", dt, " s; desvio=", lateral, " parede=", collision)
        if tracked_phase == &"stunned" and next == &"idle":
            stuns.append(dt)
    tracked_phase = next
    phase_since = active_ticks
    if next == &"windup":
        last_fill = 0.0
    elif next == &"charge":
        charge_start = actor.global_position
        charge_axis = actor.get("_charge_dir")
        charge_start_hurt = hurt_count
    print("BROCAÇO visor: ", next, " tick=", active_ticks, " posição=", actor.global_position)


func tick_visor() -> void:
    if paused:
        return
    active_ticks += 1
    if not is_instance_valid(actor) or not is_instance_valid(model) or not VISOR_MODE.has(actor.phase):
        return
    var state := visor_state()
    if state.is_empty() or state.mode == null or state.fill == null:
        stable_lamp = false
        return
    var mode := int(state.mode)
    var fill := float(state.fill)
    if lamp_id == 0:
        lamp_id = state.lamp
        lamp_mesh = state.mesh
    stable_lamp = (stable_lamp and lamp_id == int(state.lamp) and lamp_mesh == int(state.mesh)
        and mode == int(VISOR_MODE[actor.phase]) and fill >= 0.0 and fill <= 1.001)
    observed_modes[mode] = true
    if mode == 1:
        stable_lamp = (stable_lamp and fill + 0.001 >= last_fill
            and absf(fill * 12.0 - roundf(fill * 12.0)) < 0.01)
        last_fill = fill
        distinct_fill[roundi(fill * 12.0)] = true
    else:
        stable_lamp = stable_lamp and absf(fill) <= 0.001
    if mode == 2 and charge_start.is_finite():
        var offset := actor.global_position - charge_start
        var sideways := absf(offset.x * charge_axis.z - offset.z * charge_axis.x)
        stable_lamp = stable_lamp and sideways < 0.20
        actual_charge = actual_charge or offset.dot(charge_axis) > 0.45


func hook_brocaco(a: Node3D) -> void:
    actor = a
    model = a.get("_visual") as Node3D
    actor.phase_changed.connect(boss_phase)
    tracked_phase = actor.phase
    phase_since = active_ticks


func mount_brocaco_monitor(a: Node) -> void:
    if a.has_signal("phase_changed") and a.has_method("raycast_distance"):
        hook_brocaco.call_deferred(a)


func pause_visor() -> bool:
    var initial := visor_state()
    if not check(actor.phase == &"windup" and not initial.is_empty() and initial.mode == 1
            and initial.fill >= 0.15 and initial.fill <= 0.70, "visor já mostra progresso da preparação antes do Pause"):
        return false
    await click_action("pause")
    var frozen := visor_state()
    var frame := active_ticks
    var timer: float = actor.get("_phase_time")
    var hp: float = actor.hp
    var hurt := hurt_count
    if not check(paused and game.pause_menu.visible and actor.phase == &"windup" and frozen.mode == 1
            and frozen.lamp == initial.lamp and frozen.mesh == initial.mesh, "Esc pausa a mesma preparação, sem criar outra malha"):
        return false
    await ticks(96)
    if not check(paused and active_ticks == frame and visor_state() == frozen and actor.get("_phase_time") == timer
            and actor.hp == hp and hurt_count == hurt, "1,60 s de Pause congela preenchimento, broca, relógio e vida"):
        return false
    await click_action("pause")
    await ticks(6)
    var after := visor_state()
    return check(not paused and not game.pause_menu.visible and actor.phase == &"windup"
        and after.lamp == frozen.lamp and after.mesh == frozen.mesh and after.fill > frozen.fill,
        "Esc retoma a preparação e avança os degraus do mesmo visor")


func drill_aim() -> bool:
    var drill := model.get("_drill") as Node3D
    if not is_instance_valid(drill):
        return false
    var origin: Vector3 = game.player.head.global_position
    for hint: Vector3 in [Vector3(0, 0.0, -0.78), Vector3(0, 0.0, -0.53), Vector3(0, -0.02, -0.32)]:
        look_at_point(drill.to_global(hint))
        var aim: Vector3 = -game.player.head.global_basis.z
        var obstacle: Dictionary = game.world.raycast(origin, aim, game.interaction.REACH)
        var reach := float(obstacle.get("dist", game.interaction.REACH))
        var endpoint := origin + aim * reach
        var separate := AABB(actor.global_position - Vector3(0.72, 0.0, 0.72), Vector3(1.44, 1.90, 1.44))
        var body_point: Variant = separate.intersects_segment(origin, endpoint)
        var d: float = model.drill_hit_distance(origin, endpoint)
        if d < 0.0 or (body_point is Vector3 and d + 0.015 >= origin.distance_to(body_point)):
            continue
        var hit: Dictionary = game.mobs.raycast_mob(origin, aim, reach)
        if hit.get("mob") == actor and absf(actor.raycast_distance(origin, aim, reach) - d) < 0.002:
            direct_drill_ray = true
            return true
    return false


func native_aim() -> bool:
    var origin: Vector3 = game.player.head.global_position
    var aim: Vector3 = -game.player.head.global_basis.z
    var obstacle: Dictionary = game.world.raycast(origin, aim, game.interaction.REACH)
    return game.mobs.raycast_mob(origin, aim, float(obstacle.get("dist", game.interaction.REACH))).get("mob") == actor


func release_brocaco_motion() -> void:
    for a: String in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
        Input.action_release(a)


func combat_turns() -> bool:
    var last_phase: StringName = &""
    var turn_out := -1
    var side := "move_right"
    var last_swing := -10000
    var target_box: AABB = actor.get("_target_bounds")
    for i in 2900:
        if not is_instance_valid(actor) or game.stats.dead or actor.hp <= 0.0:
            break
        if did_dodge and not stuns.is_empty() and direct_drill_ray and armoured_damage > 0.0 and exposed_damage > 0.0:
            release_brocaco_motion()
            return true
        var p: Vector3 = game.player.global_position
        var caster: Vector3 = actor.global_position
        var distance := planar_distance(p, caster)
        var phase: StringName = actor.phase
        look_at_point(caster + Vector3.UP)
        if phase == &"windup" and last_phase != phase:
            var right: Vector3 = game.player.global_basis.x
            side = "move_right" if (arena_center - p).dot(right) > 0.0 else "move_left"
            turn_out = i + 34
        last_phase = phase
        Input.action_release("move_left")
        Input.action_release("move_right")
        Input.action_release("move_forward")
        var wants_swing := (phase == &"stunned" and exposed_damage == 0.0
            or (phase in [&"windup", &"recover", &"idle"] and armoured_damage == 0.0))
        if distance < 3.5 and target_box.has_point(p) and Time.get_ticks_msec() - last_swing >= 1060 and wants_swing:
            var true_drill := drill_aim()
            if not true_drill:
                look_at_point(caster + Vector3.UP)
            if native_aim():
                var hp: float = actor.hp
                last_swing = Time.get_ticks_msec()
                await click_action("attack")
                if is_instance_valid(actor) and hp > actor.hp:
                    var value: float = hp - actor.hp
                    if phase == &"stunned" and actor.phase == &"stunned":
                        exposed_damage = value
                    elif phase != &"stunned" and actor.phase != &"stunned":
                        armoured_damage = value
                    print("BROCAÇO visor: dano ", value, " fase ", phase, " pela broca=", true_drill)
                look_at_point(actor.global_position + Vector3.UP)
        if not direct_drill_ray and distance < 3.5:
            drill_aim()
            look_at_point(actor.global_position + Vector3.UP)
        if actor.phase == &"windup" and i < turn_out:
            Input.action_press(side)
        elif actor.phase == &"stunned" and distance > 2.20:
            Input.action_press("move_forward")
        await physics_frame
    release_brocaco_motion()
    print("BROCAÇO visor bloqueado: desvio=", did_dodge, " stun=", stuns,
        " broca=", direct_drill_ray, " guarda=", armoured_damage, " exposição=", exposed_damage,
        " posição=", game.player.global_position, " chefe=", actor.global_position if is_instance_valid(actor) else Vector3.INF)
    return false


func approach_visor_world() -> bool:
    var saves := root.get_node("SaveManager")
    var layout := Mine.encounter_layout(SEED, REGION)
    var plan := Plan.generate(SEED, REGION)
    var entry: Vector3i = layout.entry
    var terrain := Terrain.new(SEED, 1.0, false, 2)
    var access: Dictionary = terrain.surface_access(REGION)
    if not check(not access.is_empty(), "mina de referência tem patamar exterior natural"):
        return false
    var outside := outdoor_feet(terrain, access.outside, true)
    if not check(outside.y >= 0, "o patamar inicial é seco e com espaço real acima"):
        return false
    id = saves.create_world("Brocaço visor QA", SEED, Ids.MODE_SURVIVAL, 0, 8)
    if id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(id)
    var p := feet(outside)
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    if not check(saves.save_meta(id, meta) and await open_world(), "mundo descartável abre no patamar, Sobrevivência/Pacífico"):
        return false
    game.player.teleported.connect(func(_p: Vector3) -> void: teleports += 1)
    game.player.hurt.connect(func() -> void: hurt_count += 1)
    physics_frame.connect(tick_visor)
    if not check(await surface_leg(access.path, feet(entry), true), "desce do patamar pela rampa com controles e sem TP"):
        return false
    var key_room: int = plan.roles.find(Plan.KEY)
    var arena_room: int = plan.roles.find(Plan.ARENA)
    if not check(await visit_rooms(plan, entry, room_route(plan, 0, key_room, Plan.OPEN), 2.0),
            "anda por salas naturais até o pedestal da chave"):
        return false
    if not check(game.world.mine_barriers.has(layout.gate[3]) and not is_instance_valid(game.mine_encounter.boss),
            "portão fechado antes da chave; nenhuma ativação no corredor"):
        return false
    await click_at(Vector3(layout.key) + Vector3(0.5, 0.27, 0.5))
    if not check(game.meta.get("brocaco_keys", {}).get(MINE_ID, false) and not game.world.mine_barriers.has(layout.gate[3]),
            "clique mirado pega a chave real e o portão se abre"):
        return false
    equip()
    arena_center = feet(layout.arena)
    game.mine_encounter.child_entered_tree.connect(mount_brocaco_monitor)
    if not check(await visit_rooms(plan, entry, room_route(plan, key_room, arena_room, Plan.GATE), 4.20),
            "atravessa o portão aberto e entra a pé na arena"):
        return false
    return check(is_instance_valid(actor) and actor == game.mine_encounter.boss and actor.hp == 36.0
        and not game.player.flying, "Brocaço vivo com 36 HP ativado pela entrada da sala")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    if await approach_visor_world():
        for i in 48:
            var s := visor_state()
            if actor.phase == &"windup" and not s.is_empty() and s.get("fill") != null and float(s.fill) >= 0.23:
                break
            await physics_frame
        if await pause_visor() and check(await combat_turns(), "esquiva, mira da broca e ataques reais após a pausa"):
            var timing_ok := not windups.is_empty() and not charges.is_empty() and not stuns.is_empty()
            for t: float in windups:
                timing_ok = timing_ok and absf(t - 0.90) <= 0.035
            for t: float in charges:
                timing_ok = timing_ok and t > 0.0 and t <= 1.335
            for t: float in stuns:
                timing_ok = timing_ok and absf(t - 2.40) <= 0.035
            verify(timing_ok and actual_charge and hit_wall and did_dodge,
                "0,90 s, investida ≤1,30 s, colisão na AABB e 2,40 s de atordoamento em relógio ativo")
            verify(stable_lamp and observed_modes.has_all([0, 1, 2, 3]) and distinct_fill.size() >= 10,
                "visor tem mesma malha, degraus crescentes no preparo, forma de carga e forma de atordoado")
            verify(direct_drill_ray and is_equal_approx(exposed_damage, 4.0 * armoured_damage),
                "raio da câmera seleciona broca real e janela atordoada aceita quatro vezes o dano da guarda")
            verify(teleports == 0 and not game.stats.dead and actor.hp > 0.0,
                "nenhum TP interno, voo, morte ou vitória artificial na cena curta")
            completed = true
    verify(completed, "fixture percorre chave, pausa, esquiva, broca e janela")
    if paused:
        await click_action("pause")
    release_brocaco_motion()
    print("Visor de Brocaço: ", failures, " falhas; ", windups, " preparo; ", charges, " cargas; ", stuns, " stuns")
    await finish()
