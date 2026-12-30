extends "res://tools/check_root_grotto_scene.gd"
## Teste independente da cena, com entrada pelo corredor natural e input
## normal de sobrevivência. Nenhum HP, estado de luta ou voxel é forçado.
const BrotaGuard = preload("res://tools/phase5_full_journey_rest.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const REGION := Vector2i(-2, 3)

var world_id := ""
var encounter
var telegraph_point := Vector3.ZERO
var telegraph_radius := 0.0
var telegraphs := 0
var eruptions := 0
var locked_point_kept := true
var player_hurt_events := 0
var impact_mesh_id := 0
var impact_visual_stable := true


func open_scene() -> bool:
    if not root.get_node("Game").start_world(world_id):
        return false
    await scene_changed
    game = current_scene
    for i in 1800:
        if game.started:
            return true
        await physics_frame
    return false


func create_disposable() -> bool:
    var saves = root.get_node("SaveManager")
    world_id = saves.create_world("Dona Brota QA", SEED, Ids.MODE_SURVIVAL, 1, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var p := feet(APPROACH[0])
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func reopen_scene() -> bool:
    game._leave_to_menu()
    await scene_changed
    return await open_scene()


func look_at_point(to: Vector3) -> void:
    var player = game.player
    var eye: Vector3 = player.eye_position()
    var aim := to - eye
    player.rotation.y = atan2(-aim.x, -aim.z)
    player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())


func press(a: String) -> void:
    var e := InputEventAction.new()
    e.action = a
    e.pressed = true
    Input.parse_input_event(e)
    await ticks(2)
    e.pressed = false
    Input.parse_input_event(e)
    await ticks(2)


func use_at(to: Vector3) -> void:
    look_at_point(to)
    await ticks(2)
    await press("use")


func stop_motion() -> void:
    for a in ["move_left", "move_right", "move_forward", "move_back", "jump"]:
        Input.action_release(a)


func equip_kit() -> void:
    game.inventory.slots[0] = Stack.new(Ids.SWORD_IRON, 1)
    for i in Ids.ARMOR_PIECES:
        game.inventory.slots[game.inventory.ARMOR_START + i] = Stack.new(Ids.ARMOR_FIRST + Ids.ARMOR_PIECES + i, 1)
    game.inventory.changed.emit()


func active_boss() -> Node3D:
    var actor: Node3D = encounter.boss
    return actor if is_instance_valid(actor) and not actor.is_queued_for_deletion() else null


func ready_arena() -> bool:
    encounter = game.get("dona_brota_encounter")
    if not is_instance_valid(encounter):
        return false
    for i in 120:
        if not encounter.arena.is_empty():
            return true
        await physics_frame
    return false


func on_telegraph(point: Vector3, radius: float, _duration: float) -> void:
    telegraphs += 1
    telegraph_point = point
    telegraph_radius = radius


func on_eruption(point: Vector3, radius: float) -> void:
    eruptions += 1
    locked_point_kept = locked_point_kept and point.is_equal_approx(telegraph_point) and is_equal_approx(radius, telegraph_radius)
    # The encounter's real scene listener runs before this observer.
    var effect: MeshInstance3D = encounter.eruption
    var warning: MeshInstance3D = encounter.warning
    if not is_instance_valid(effect):
        impact_visual_stable = false
        return
    var id := effect.get_instance_id()
    impact_visual_stable = impact_visual_stable and effect.visible and effect.global_position.is_equal_approx(point) \
        and (not is_instance_valid(warning) or not warning.visible) and (impact_mesh_id == 0 or impact_mesh_id == id)
    impact_mesh_id = id


func on_player_hurt() -> void:
    player_hurt_events += 1


func planar(a: Vector3, b: Vector3) -> float:
    return Vector2(a.x - b.x, a.z - b.z).length()


func steer_to(goal: Vector3, tolerance := 0.14) -> bool:
    var player = game.player
    var p: Vector3 = player.global_position
    if planar(p, goal) <= tolerance:
        Input.action_release("move_forward")
        return true
    player.rotation.y = atan2(p.x - goal.x, p.z - goal.z)
    player.head.rotation.x = 0.0
    Input.action_press("move_forward")
    return false


func can_strike(boss: Node3D) -> bool:
    var eye: Vector3 = game.player.eye_position()
    var aim: Vector3 = -game.player.head.global_basis.z
    var interaction: Node = game.interaction
    var wall: Dictionary = game.world.raycast(eye, aim, interaction.REACH)
    var hit: Dictionary = game.mobs.raycast_mob(eye, aim, float(wall.get("dist", interaction.REACH)))
    return hit.get("mob") == boss


func move_to_focal_lane(arena: Dictionary) -> bool:
    var finishing: Vector3i = arena.pedestal + Vector3i(2, 0, -2)
    var arrival := Vector3i(finishing.x, finishing.y, APPROACH.back().z)
    return await visit(feet(arrival), 0.26) and await visit(feet(finishing), 0.20)


func fight(boss: Node3D, arena: Dictionary) -> bool:
    var a := feet(arena.pedestal + Vector3i(2, 0, -2))
    var b := feet(arena.pedestal + Vector3i(2, 0, -4))
    var got_warning := false
    var escaped := false
    var saw_eruption := false
    var was_in_radius := false
    var last_phase: StringName = &""
    var destination := a
    var hurt_start := player_hurt_events
    var outside_hit := -1.0
    var window_hit := 0.0
    var last_attack := -1000

    for i in 3000:
        if recorded():
            break
        if not is_instance_valid(boss) or game.stats.dead:
            print("BROTA fight interrupted, dead=", game.stats.dead)
            break
        var p: Vector3 = game.player.global_position
        var phase: StringName = boss.phase
        if phase != last_phase:
            print("BROTA fase=", phase, " chefe_hp=", boss.hp, " jogador_hp=", game.stats.health)
        if phase == &"windup" and last_phase != phase:
            hurt_start = player_hurt_events
            was_in_radius = telegraph_radius > 0.0 and planar(p, telegraph_point) <= telegraph_radius
            destination = a if planar(telegraph_point, a) > planar(telegraph_point, b) else b
        if phase == &"windup":
            var warning: MeshInstance3D = encounter.warning
            if is_instance_valid(warning) and warning.visible:
                got_warning = got_warning or (planar(warning.global_position, telegraph_point) < 0.02
                    and is_equal_approx(warning.scale.x, telegraph_radius))
        if phase == &"eruption" and last_phase != phase:
            saw_eruption = true
        if phase == &"exposed" and last_phase == &"eruption":
            escaped = escaped or (was_in_radius and planar(p, telegraph_point) > telegraph_radius
                and player_hurt_events == hurt_start)
        last_phase = phase

        # A escolta do corredor pode entrar depois da invocação no Normal.
        # Preserve a esquiva e use a espada equipada contra o agressor visível.
        if phase != &"windup" and i - last_attack >= 32:
            var attacker := BrotaGuard.visible_hostile(game,true)
            if is_instance_valid(attacker) and BrotaGuard._find_clear_shot(game,attacker,game.interaction.REACH).is_finite():
                stop_motion()
                if await BrotaGuard.repel(self,attacker):
                    last_attack = i
                    await physics_frame
                    continue
        var reached := steer_to(destination)
        if not reached and phase != &"exposed":
            await physics_frame
            continue
        if reached:
            look_at_point(boss.global_position + Vector3.UP * 1.15)
        if reached and i - last_attack >= 32:
            if can_strike(boss):
                var hp: float = boss.hp
                last_attack = i
                await press("attack")
                if is_instance_valid(boss):
                    var impact: float = hp - float(boss.hp)
                    if phase == &"windup" and not recorded():
                        outside_hit = impact
                    if phase == &"exposed":
                        window_hit = maxf(window_hit, impact)
        await physics_frame
    stop_motion()
    result(telegraphs > 0 and got_warning and saw_eruption and eruptions > 0 and locked_point_kept,
        "o aviso de chão precede uma erupção real no ponto marcado")
    result(escaped, "saiu do raio marcado e evitou dano usando movimento normal")
    result(impact_mesh_id != 0 and impact_visual_stable,
        "impacto real troca o aviso por uma malha no mesmo ponto e reutiliza o lote")
    print("BROTA dano armado=", outside_hit, " exposto=", window_hit, " golpes recebidos=", player_hurt_events)
    result(outside_hit > 0.0 and is_equal_approx(window_hit, outside_hit), "Dona Brota recebe dano integral durante e depois do aviso")
    return recorded() and not game.stats.dead


func recorded() -> bool:
    var victories: Variant = game.meta.get("dona_brota", {})
    return victories is Dictionary and victories.get("%d,%d" % [REGION.x, REGION.y], false) == true


func finish() -> void:
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("Dona Brota na cena: ", failures, " falhas")
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    if not result(await create_disposable(), "mundo descartável de sobrevivência abriu na galeria"):
        await finish()
        return
    var approach_ok := await visit(feet(APPROACH[1]), 0.28)
    approach_ok = approach_ok and await walk_grotto()
    if not result(approach_ok, "entrada na Gruta pelo corredor natural, a pé e sem teleporte"):
        await finish()
        return
    if not result(await ready_arena() and game.root_grotto.local_name() != "", "Gruta qualificada carrega uma arena natural"):
        await finish()
        return
    var arena: Dictionary = encounter.arena
    if not result(await move_to_focal_lane(arena), "trajeto a pé até o foco que chama Dona Brota"):
        await finish()
        return
    await ticks(24)
    if not result(active_boss() == null and not recorded(), "entrar/esperar perto do foco ainda não chama Dona Brota"):
        await finish()
        return
    equip_kit()
    var focus := Vector3(arena.pedestal) + Vector3(0.5, 0.10, 0.5)
    await use_at(focus)
    var actor := active_boss()
    if not result(is_instance_valid(actor), "clique direito no foco invoca a chefe pela interação normal"):
        await finish()
        return
    # The first warning can already be active before the mouse-up completes.
    # Read the authoritative active point; all subsequent cycles use signals.
    if actor.attack_point.is_finite():
        telegraph_point = actor.attack_point
        telegraph_radius = actor.ERUPTION_RADIUS
    actor.telegraph.connect(on_telegraph)
    actor.eruption_at.connect(on_eruption)
    game.player.hurt.connect(on_player_hurt)
    await use_at(focus)
    result(active_boss() == actor, "segundo uso durante a luta não duplica a chefe")
    if not result(await fight(actor, arena), "Dona Brota derrotada em sobrevivência sem alterar HP ou simular vitória"):
        await finish()
        return
    result(is_instance_valid(actor) and actor.phase == &"dead" and not actor.is_physics_processing(),
        "chefe derrotada não mantém o ciclo de ataque ativo")
    var saved: Dictionary = root.get_node("SaveManager").load_meta(world_id)
    result(saved.get("dona_brota", {}).get("-2,3", false) == true, "vitória gravada no save descartável da região")
    if not result(await reopen_scene(), "mundo volta pelo menu normal"):
        await finish()
        return
    encounter = game.get("dona_brota_encounter")
    await ticks(24)
    result(is_instance_valid(encounter) and recorded() and active_boss() == null and not is_instance_valid(encounter.marker),
        "vitória persiste e não há respawn nem foco ativo ao reabrir")
    await use_at(focus)
    await ticks(30)
    result(recorded() and active_boss() == null, "novo clique no foco vencido não refaz a luta")
    await finish()
