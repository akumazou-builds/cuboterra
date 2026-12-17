extends "res://tools/check_silent_lakes_scene.gd"
## Playtest real do Barão, Godot 4.7.2 em relógio normal (não --fixed-fps).
## Mundo novo Sob./Pacífico, kit de ferro declaradamente predefinido. Da
## galeria até o altar e durante o duelo, só há entrada normal de movimento,
## mira, ataque e uso. Nunca editamos voxels, posição ou HP.
const Stack = preload("res://scripts/player/item_stack.gd")
const BARAO_REGION_KEY := "6,-1"
const FROM_BANK_TO_ALTAR: Array[Vector3i] = [Vector3i(826,8,-42)]
const AXIS_WATER := Vector3i(824,6,-46)
const LATERAL_WATER := Vector3i(826,6,-46)
const CROSS_STEP := Vector3i(827,8,-47)
const TO_OUTSIDE: Array[Vector3i] = [
    Vector3i(827,8,-46), Vector3i(827,8,-45), Vector3i(827,8,-44), Vector3i(828,7,-44),
]

var baron
var hurt_events := 0
var warning_epochs := 0
var clear_events := 0
var crest_frames := 0
var wave_start := Vector3.INF
var wave_axis := Vector3.ZERO
var wave_length := 0.0
var wave_half_width := 0.0
var wave_duration := 0.0
var last_progress := 0.0
var maximum_travel := 0.0
var straight_monotonic := true
var visual_tracks := true
var hit_once_in_strip := false
var escaped_strip := false
var defense_observed := false
var deflection_events := 0
var dodge_epoch := -1
var crest_passed_while_wet_and_lateral := false
var exposed_damage := 0.0
var scene_completed := false
var cue_instance := 0


func battle_kit() -> void:
    game.inventory.slots[0] = Stack.new(Ids.SWORD_IRON, 1)
    for i in Ids.ARMOR_PIECES:
        game.inventory.slots[game.inventory.ARMOR_START + i] = Stack.new(Ids.ARMOR_FIRST + Ids.ARMOR_PIECES + i, 1)
    game.inventory.changed.emit()


func on_baron_player_hurt() -> void:
    hurt_events += 1


func phase_awareness() -> void:
    game.player.hurt.connect(on_baron_player_hurt)


func look_at_baron_target(target: Vector3) -> void:
    var p = game.player
    var vector: Vector3 = target - p.eye_position()
    p.rotation.y = atan2(-vector.x, -vector.z)
    p.head.rotation.x = atan2(vector.y, Vector2(vector.x, vector.z).length())


func press_baron(action: String) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    Input.parse_input_event(event)
    await ticks(2)
    event.pressed = false
    Input.parse_input_event(event)
    await ticks(2)


func use_baron_at(target: Vector3) -> void:
    look_at_baron_target(target)
    await ticks(2)
    await press_baron("use")


func strike_ray_to_baron(actor: Node3D) -> bool:
    look_at_baron_target(actor.global_position + Vector3.UP * 1.18)
    var eye: Vector3 = game.player.eye_position()
    var dir: Vector3 = -game.player.head.global_basis.z
    var wall: Dictionary = game.world.raycast(eye, dir, game.interaction.REACH)
    var hit: Dictionary = game.mobs.raycast_mob(eye, dir, float(wall.get("dist", game.interaction.REACH)))
    return hit.get("mob") == actor


func steady_steps(points: Array[Vector3i], settling := 16, allowance := 0.50) -> bool:
    if points.is_empty():
        return false
    for cell: Vector3i in points:
        if not await visit(feet(cell), 0.24, 210):
            print("BARÃO trajetória parou em ", game.player.global_position, " alvo ", cell)
            return false
        if absf(game.player.global_position.y - float(cell.y)) > 1.25:
            print("BARÃO piso incorreto em ", game.player.global_position, " alvo ", cell)
            return false
    await ticks(settling)
    var p = game.player
    var goal := feet(points.back())
    var good: bool = p.global_position.distance_to(goal) < allowance and p.body.on_floor and not p.in_water \
        and not p.flying and not game.stats.dead
    if not good:
        print("BARÃO parada ao fim da rota: ", p.global_position, " alvo=", goal, " piso=", p.body.on_floor,
            " água=", p.in_water, " vida=", game.stats.health)
    return good


func walk_steer(goal: Vector3, reach := 0.17) -> bool:
    if planar_lake(game.player.global_position, goal) <= reach:
        Input.action_release("move_forward")
        return true
    face_lake(goal)
    Input.action_press("move_forward")
    return false


func wade_to_baron_axis() -> bool:
    var p = game.player
    var goal := feet(AXIS_WATER)
    for i in 195:
        if walk_steer(goal, 0.24):
            break
        if p.flying or game.stats.dead:
            break
        await physics_frame
    release_lake_inputs()
    for i in 70:
        if p.in_water and p.head_in_water:
            break
        await physics_frame
    print("BARÃO faixa inicial=", p.global_position, " p/ ", goal, " água=", p.in_water)
    return p.in_water and not p.flying and planar_lake(p.global_position, goal) < 0.55 and not game.stats.dead


func saved_baron_victory(meta: Dictionary) -> bool:
    var medals: Variant = meta.get("barao", {})
    return medals is Dictionary and medals.get(BARAO_REGION_KEY, false) == true


func live_baron() -> Node3D:
    if not is_instance_valid(baron):
        return null
    var actor: Node3D = baron.boss
    return actor if is_instance_valid(actor) and not actor.is_queued_for_deletion() else null


func warning_visible_now() -> bool:
    return is_instance_valid(baron.warning) and baron.warning.is_visible_in_tree()


func cue_follows(point: Vector3, axis: Vector3, width: float, longitudinal: float) -> bool:
    var view := baron.warning as MeshInstance3D
    if not is_instance_valid(view) or not view.is_visible_in_tree() or view.mesh == null:
        return false
    var id := view.get_instance_id()
    var stable_id := cue_instance == 0 or cue_instance == id
    cue_instance = id
    return stable_id and planar_lake(view.global_position, point) < 0.025 \
        and is_equal_approx(view.global_basis.x.length(), width) \
        and is_equal_approx(view.global_basis.z.length(), longitudinal) \
        and view.global_basis.z.normalized().is_equal_approx(axis) \
        and view.find_children("*", "CollisionObject3D", true, false).is_empty()


func register_wave(start: Vector3, axis: Vector3, length: float, half_width: float, seconds: float) -> void:
    wave_start = start
    wave_axis = axis
    wave_length = length
    wave_half_width = half_width
    wave_duration = seconds
    warning_epochs += 1
    last_progress = 0.0
    straight_monotonic = straight_monotonic and is_zero_approx(axis.y) \
        and is_equal_approx(absf(axis.x) + absf(axis.z), 1.0) \
        and (is_zero_approx(axis.x) or is_zero_approx(axis.z)) and length > half_width and seconds > 0.0
    visual_tracks = visual_tracks and cue_follows(start, axis, half_width, length)


func register_crest(p: Vector3, axis: Vector3, half_width: float, half_depth: float, progress: float) -> void:
    if not wave_start.is_finite():
        return
    var offset := p - wave_start
    var depth := offset.dot(wave_axis)
    var side := absf(offset.x * wave_axis.z - offset.z * wave_axis.x)
    straight_monotonic = straight_monotonic and axis.is_equal_approx(wave_axis) and is_equal_approx(half_width, wave_half_width) \
        and half_depth > 0.0 and progress >= last_progress - 0.0001 and progress >= -0.001 and progress <= 1.001 \
        and side < 0.05 and depth > -0.05 and depth <= wave_length + 0.05
    maximum_travel = maxf(depth, maximum_travel)
    last_progress = progress
    crest_frames += 1
    visual_tracks = visual_tracks and cue_follows(p, axis, half_width, half_depth)
    if dodge_epoch == warning_epochs:
        var p_player: Vector3 = game.player.global_position
        var diff: Vector3 = p_player - p
        if absf(diff.dot(wave_axis)) <= half_depth + 0.05 and laterally_clear(p_player) and game.player.in_water:
            crest_passed_while_wet_and_lateral = true


func register_deflection() -> void:
    deflection_events += 1


func register_clear() -> void:
    clear_events += 1


func observe_baron(actor: Node3D) -> void:
    actor.telegraph.connect(register_wave)
    actor.crest_advanced.connect(register_crest)
    actor.cleared.connect(register_clear)
    actor.deflected.connect(register_deflection)


func inside_announced_strip(p: Vector3) -> bool:
    if not wave_start.is_finite():
        return false
    var offset := p - wave_start
    var along := offset.dot(wave_axis)
    var lateral := absf(offset.x * wave_axis.z - offset.z * wave_axis.x)
    return lateral <= wave_half_width and along >= 0.0 and along <= wave_length


func laterally_clear(p: Vector3) -> bool:
    if not wave_start.is_finite():
        return false
    var offset := p - wave_start
    return absf(offset.x * wave_axis.z - offset.z * wave_axis.x) > wave_half_width


func arena_ready() -> bool:
    baron = game.get("barao_encounter")
    if not is_instance_valid(baron):
        return false
    for i in 230:
        if is_instance_valid(baron.pedestal) and not baron.arena.is_empty():
            return true
        await physics_frame
    return false


## Controle positivo: receber exatamente um dano ficando na faixa em uma
## onda. Na seguinte, cruzar lateralmente durante o aviso sem outro dano.
## Ataca tanto na defesa quanto na abertura usando input e raycast reais.
func baron_duel(actor: Node3D, partial: bool) -> bool:
    var destination: Vector3 = game.player.global_position if partial else feet(CROSS_STEP)
    var hp_initial: float = actor.hp
    var prior: StringName = &""
    var baseline_hurt := hurt_events
    var dodge_started := false
    var dodging_cycle := false
    var climbing_bank := false
    var last_attack := -1000
    var latest_warning := warning_epochs
    for i in 4800:
        if saved_baron_victory(game.meta) or not is_instance_valid(actor) or game.stats.dead:
            break
        var phase: StringName = actor.phase
        if prior != phase:
            print("BARÃO fase=", phase, " hp=", actor.hp, " jogador=", game.player.global_position,
                " vida=", game.stats.health, " impactos do jogador=", hurt_events,
                " avisos/posições da crista=", [warning_epochs, crest_frames])
        if phase == &"windup" and prior != phase:
            baseline_hurt = hurt_events
            if partial and hit_once_in_strip and not dodge_started and warning_epochs > latest_warning \
                    and inside_announced_strip(game.player.global_position):
                if strike_ray_to_baron(actor):
                    var armed: float = actor.hp
                    var previous_deflections := deflection_events
                    await press_baron("attack")
                    defense_observed = is_equal_approx(armed, actor.hp) and deflection_events > previous_deflections
                destination = feet(LATERAL_WATER)
                dodge_epoch = warning_epochs
                dodge_started = true
                dodging_cycle = true
        if phase == &"exposed" and prior == &"wave":
            var impacts := hurt_events - baseline_hurt
            if not dodging_cycle and not dodge_started:
                hit_once_in_strip = hit_once_in_strip or impacts == 1
            if dodging_cycle:
                escaped_strip = impacts == 0 and crest_passed_while_wet_and_lateral \
                    and laterally_clear(game.player.global_position)
                dodging_cycle = false
                destination = feet(CROSS_STEP)
                climbing_bank = true
        prior = phase
        var at_goal := walk_steer(destination)
        if climbing_bank:
            if not game.player.in_water and game.player.body.on_floor:
                Input.action_release("jump")
                climbing_bank = false
            else:
                Input.action_press("jump")
        if phase == &"exposed" and at_goal and not climbing_bank and (not partial or escaped_strip) and i - last_attack >= 43:
            if strike_ray_to_baron(actor):
                var old: float = actor.hp
                last_attack = i
                await press_baron("attack")
                if is_instance_valid(actor):
                    exposed_damage = maxf(exposed_damage, old - actor.hp)
                    if partial and actor.hp < hp_initial and actor.hp > 0.0:
                        release_lake_inputs()
                        return true
        await physics_frame
    release_lake_inputs()
    return saved_baron_victory(game.meta) and not game.stats.dead


func retreat_baron(actor: Node3D) -> bool:
    var identity := actor.get_instance_id()
    var health: float = actor.hp
    var bound: AABB = baron.arena.bounds
    var near_edge: Array[Vector3i] = TO_OUTSIDE.slice(0, TO_OUTSIDE.size() - 1)
    if not result(await steady_steps(near_edge), "chega pela margem seca à face interna da saída"):
        return false
    var old_warning := warning_epochs
    for i in 310:
        if actor.phase == &"windup" and warning_epochs > old_warning:
            break
        await physics_frame
    if not result(actor.phase == &"windup" and warning_epochs > old_warning and warning_visible_now(),
            "espera aviso ativo antes de sair, ainda perto da borda seca"):
        return false
    var marks := crest_frames
    var clears := clear_events
    var beyond: Array[Vector3i] = [TO_OUTSIDE.back()]
    # A descida do rebordo preserva impulso no ar; o limite decisivo é
    # cruzar a AABB e aterrar seco do lado exterior, não parar no pixel.
    if not result(await steady_steps(beyond, 38, 1.10) and not bound.has_point(game.player.global_position),
            "cruza a borda da arena pelos controles durante o aviso e pousa do lado seco"):
        return false
    await ticks(108)
    if not result(not bound.has_point(game.player.global_position) and live_baron() == actor
            and not actor.is_physics_processing() and not warning_visible_now()
            and is_equal_approx(actor.hp, health) and crest_frames == marks and clear_events > clears,
            "retirada seca cancela a onda ativa e conserva a mesma instância e HP"):
        return false
    var back: Array[Vector3i] = TO_OUTSIDE.duplicate()
    back.reverse()
    back.append(CROSS_STEP)
    if not result(await steady_steps(back, 30), "caminha do exterior de volta à mesma faixa seca"):
        return false
    return result(bound.has_point(game.player.global_position) and live_baron() == actor
        and actor.get_instance_id() == identity and actor.is_physics_processing() and is_equal_approx(actor.hp, health),
        "volta a pé reativa o mesmo Barão sem respawn ou vida restaurada")


func finish_baron() -> void:
    release_lake_inputs()
    if not scene_completed and failures == 0:
        result(false, "o teste não chegou ao final do fluxo de vitória/reabertura")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Barão das Comportas na cena: ", failures, " falhas")
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    if not result(await setup_lake_world(false), "abriu um mundo novo do Lago em Sobrevivência/Pacífico"):
        await finish_baron()
        return
    settings.auto_jump = true
    observe_player()
    phase_awareness()
    battle_kit()
    var controller = game.root_grotto
    if not result(game.world.generator.silent_lakes_layout == 1 and game.world._chunk_format == 1
            and await walk_to_bank(false) and await wait_lake_views(controller) and await arena_ready(),
            "galeria leste leva a pé aos Lagos reais, com altar seco do Barão"):
        await finish_baron()
        return
    var before := await stable_basin_sample()
    if not result(before.size() == 315 and count_pool_sources(before) == POOL_SOURCE_COUNT,
            "a bacia real tem 62 fontes após a gravidade estabilizar"):
        await finish_baron()
        return
    if not result(await steady_steps(FROM_BANK_TO_ALTAR), "atinge uma posição seca com mira para o altar"):
        await finish_baron()
        return
    await ticks(24)
    if not result(live_baron() == null and not saved_baron_victory(game.meta),
            "entrar e esperar pela arena não invoca o Barão automaticamente"):
        await finish_baron()
        return
    var altar: Vector3 = baron.pedestal.global_position + Vector3.UP * 0.19
    await use_baron_at(altar)
    var actor := live_baron()
    if not result(is_instance_valid(actor) and game.mobs.encounter_actor == actor,
            "RMB pela mira normal no altar invoca exatamente o Barão"):
        await finish_baron()
        return
    observe_baron(actor)
    if not result(await wade_to_baron_axis(), "o jogador entra a pé e alcança a faixa de onda na água real"):
        await finish_baron()
        return
    if not result(await baron_duel(actor, true), "primeira onda fere na faixa; esquiva lateral e ataque vulnerável funcionam"):
        await finish_baron()
        return
    result(hit_once_in_strip and escaped_strip and straight_monotonic and visual_tracks and warning_epochs > 0
        and crest_frames >= 6 and maximum_travel >= 1.5, "uma única faixa anunciada avança em linha e a esquiva sai de sua largura")
    result(defense_observed and exposed_damage > 0.0 and wave_duration > 0.0,
        "guarda funciona na preparação e expõe o Barão ao golpe normal após a passagem")
    if not await retreat_baron(actor):
        await finish_baron()
        return
    if not result(await baron_duel(actor, false), "vence o Barão com o ciclo de luta real"):
        await finish_baron()
        return
    await process_frame
    for i in 180:
        if live_baron() == null:
            break
        await physics_frame
    result(live_baron() == null and not is_instance_valid(game.mobs.encounter_actor) and not warning_visible_now()
        and movements_teleported == 0 and not game.player.flying,
        "vitória limpa alvo/onda e nenhum trecho da jogatina usou voo ou teleporte")
    result(await stable_basin_sample() == before, "a onda do Barão não escreve nos 315 voxels da bacia")
    var saves = root.get_node("SaveManager")
    result(saved_baron_victory(saves.load_meta(world_id)), "vitória regional registrada no save antes de sair")
    var position: Vector3 = game.player.global_position
    game._leave_to_menu()
    await scene_changed
    if not result(await start_lake_scene(), "reabre a partida de Sobrevivência pela cena normal"):
        await finish_baron()
        return
    baron = game.get("barao_encounter")
    await ticks(18)
    result(game.world_id == world_id and game.player.global_position.distance_to(position) < 0.50
        and saved_baron_victory(game.meta), "mesmo mundo, posição e vitória do Barão são recuperados")
    result(await wait_lake_views(game.root_grotto) and live_baron() == null and not is_instance_valid(baron.pedestal),
        "Lagos voltam ao reabrir, mas não o altar nem Barão")
    await use_baron_at(altar)
    result(live_baron() == null and saved_baron_victory(game.meta)
        and await stable_basin_sample() == before, "RMB no antigo altar não repete o duelo e as 62 fontes seguem intactas")
    scene_completed = true
    print("BARÃO avisos=", warning_epochs, " limpezas=", clear_events, " quadros da crista=", crest_frames,
        " alcance medido=", maximum_travel, " dano de abertura=", exposed_damage)
    await finish_baron()
