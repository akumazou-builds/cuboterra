extends "res://tools/check_ferrum_scene.gd"
## Ensaio de Ardelume no salão natural das Fornalhas, sobrevivência/pacífico,
## com kit de ferro de QA. O spawn descartável começa no corredor anterior;
## não se altera vida, posição em andamento, terreno ou resultado da luta.
const Furnaces = preload("res://tools/check_earth_furnace_scene.gd")
const ArdelumeProgress = preload("res://scripts/core/ardelume_progress.gd")
const ARD_REGION := Vector2i(-1, 4)
const ARD_TO_APPROACH: Array[Vector3i] = [
    Vector3i(-97,14,560), Vector3i(-97,14,559), Vector3i(-97,14,558),
]
const ARD_TO_INSIDE: Array[Vector3i] = [Vector3i(-96,14,558)]
const ARD_TO_LANE: Array[Vector3i] = [Vector3i(-95,14,559), Vector3i(-94,14,560)]
const ARD_TO_RETREAT: Array[Vector3i] = [Vector3i(-95,14,562), Vector3i(-96,14,562)]
const ARD_EGRESS := Vector3i(-97,14,562)
const ARD_DODGE := Vector3i(-93,14,562)

var ardelume_completed := false
var notices: Array[Dictionary] = []
var sweep_samples := 0
var previous_radius := 0.0
var previous_progress := -1.0
var furthest := 0.0
var track_geometry := true
var reuse_board := true
var board_id := 0
var dodge_ticket := -1
var swept_past_while_outside := false
var last_inner := 0.0
var hit_inside_announced_front := false
var watch_terrain := AABB()
var changed_cells: Array[Vector3i] = []


func new_ardelume_world() -> bool:
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world("Ardelume QA", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var spawn := feet(Furnaces.FURNACE_ROUTE.front())
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func watch_player_ard() -> void:
    game.player.teleported.connect(on_ferrum_teleport)
    game.player.hurt.connect(observe_ard_hurt)
    game.world.block_changed.connect(observe_ard_terrain)


func observe_ard_terrain(pos: Vector3i, before: int, after: int) -> void:
    if before != after and watch_terrain.has_point(Vector3(pos) + Vector3.ONE * 0.5):
        changed_cells.append(pos)


func observe_ard_hurt() -> void:
    on_player_hurt()
    if notices.is_empty():
        return
    var actor := active_boss()
    var at: Vector3 = game.player.global_position
    var fan: Dictionary = notices.back()
    var distance := elevation_vector(at, fan.origin).length()
    hit_inside_announced_front = hit_inside_announced_front or (is_instance_valid(actor) and actor.phase == &"sweep"
        and inside_sector(at, fan) and distance >= last_inner - 0.10 and distance <= previous_radius + 0.04)


func furnace_here() -> bool:
    return game.root_grotto.theme == &"furnace" and game.root_grotto.region == ARD_REGION         and game.root_grotto.local_name() == "Fornalhas da Terra" and not game.root_grotto.views.is_empty()


func wait_ardelume(need_altar: bool, budget := 320) -> bool:
    encounter = game.get("ardelume_encounter")
    if not is_instance_valid(encounter):
        return false
    for i in budget:
        if furnace_here() and (not need_altar or (is_instance_valid(encounter.pedestal)                 and not encounter.arena.is_empty())):
            return true
        await physics_frame
    print("ARDELUME sem salão ou altar pos=", game.player.global_position, " região=", game.root_grotto.region)
    return false


func ardelume_count() -> int:
    var total := 0
    for node: Node in encounter.get_children():
        if node.has_signal("sweep_advanced") and not node.is_queued_for_deletion():
            total += 1
    return total


func watch_board() -> void:
    var board: Node3D = encounter.warning
    if not is_instance_valid(board) or not board.is_visible_in_tree():
        reuse_board = false
        return
    var id := board.get_instance_id()
    reuse_board = reuse_board and (board_id == 0 or id == board_id)         and board.find_children("*", "CollisionObject3D", true, false).is_empty()         and board.find_children("*", "Light3D", true, false).is_empty()
    board_id = id


func announced_ard(origin: Vector3, axis: Vector3, reach: float, half_angle: float, duration: float) -> void:
    notices.append({"origin": origin, "axis": axis, "reach": reach, "half_angle": half_angle,
        "duration": duration, "frame": Engine.get_physics_frames(), "p": game.player.global_position,
        "hurt": player_hurt_events, "samples": 0})
    previous_radius = 0.0
    previous_progress = -1.0
    track_geometry = track_geometry and origin.is_finite() and is_zero_approx(axis.y)         and is_equal_approx(axis.length(), 1.0) and reach > 1.0 and duration > 0.5         and half_angle > 0.0 and half_angle < PI * 0.5
    watch_board()


func elevation_vector(at: Vector3, origin: Vector3) -> Vector3:
    return Vector3(at.x - origin.x, 0.0, at.z - origin.z)


func inside_sector(at: Vector3, fan: Dictionary, margin := 0.0) -> bool:
    var offset := elevation_vector(at, fan.origin)
    var reach: float = fan.reach
    var length := offset.length()
    return length > 0.001 and length <= reach + margin         and offset.normalized().dot(fan.axis) >= cos(float(fan.half_angle) + margin)


func outside_angle(at: Vector3, fan: Dictionary) -> bool:
    var offset := elevation_vector(at, fan.origin)
    return offset.length() > 0.3 and offset.normalized().dot(fan.axis) < cos(float(fan.half_angle) + 0.015)


func arc_advanced(origin: Vector3, axis: Vector3, inner: float, outer: float, half_angle: float, progress: float) -> void:
    if notices.is_empty():
        return
    var fan: Dictionary = notices.back()
    watch_board()
    var first := int(fan.samples) == 0
    if first:
        var dt := float(Engine.get_physics_frames() - int(fan.frame)) / Engine.physics_ticks_per_second
        track_geometry = track_geometry and absf(dt - float(fan.duration)) < 0.08
    track_geometry = track_geometry and axis.is_equal_approx(fan.axis) and origin.is_equal_approx(fan.origin)         and is_equal_approx(half_angle, float(fan.half_angle)) and outer >= previous_radius - 0.001         and outer >= inner and inner >= -0.001 and outer <= float(fan.reach) + 0.08         and progress >= previous_progress - 0.001 and progress <= 1.001
    previous_radius = outer
    last_inner = inner
    previous_progress = progress
    furthest = maxf(outer, furthest)
    sweep_samples += 1
    fan.samples += 1
    if dodge_ticket == notices.size():
        var position: Vector3 = game.player.global_position
        var distance := elevation_vector(position, origin).length()
        swept_past_while_outside = swept_past_while_outside             or (distance >= inner - 0.03 and distance <= outer + 0.03 and outside_angle(position, fan)
                and game.player.body.on_floor and not game.player.in_water)


func connect_ard(actor: Node3D) -> void:
    actor.telegraph.connect(announced_ard)
    actor.sweep_advanced.connect(arc_advanced)
    actor.deflected.connect(deflect_ferrum)


func actor_added_ard(node: Node) -> void:
    if node.has_signal("sweep_advanced"):
        connect_ard.call_deferred(node)


func wait_ard_notice(after: int, limit := 650) -> bool:
    for i in limit:
        if notices.size() > after:
            return true
        if game.stats.dead:
            return false
        await physics_frame
    return false


func ard_pulse_then_dodge(actor: Node3D) -> bool:
    # Espera a abertura inaugural perto do altar; toma a posição do
    # controle positivo pelo chão e observa um novo anúncio por inteiro.
    if not result(await wait_open_guard(actor, 360), "o ciclo inicial de aviso e arco conclui com a guarda exposta"):
        return false
    var latest := notices.size()
    if not result(await walk_ferrum(ARD_TO_LANE), "posiciona no eixo do leque pelo piso natural"):
        return false
    if not result(await wait_ard_notice(latest) and inside_sector(game.player.global_position, notices.back()),
            "fica deliberadamente no setor anunciado, longe da borda angular"):
        return false
    var start_hurt := player_hurt_events
    if not result(await wait_open_guard(actor, 420) and player_hurt_events == start_hurt + 1 and hit_inside_announced_front,
            "permanecer no leque causa exatamente uma pancada com o arco avançando"):
        print("ARDELUME dano/posição primeiro ciclo: ", start_hurt, " -> ", player_hurt_events, " em ", game.player.global_position)
        return false
    latest = notices.size()
    if not result(await walk_ferrum(ARD_TO_LANE) and await wait_ard_notice(latest)             and inside_sector(game.player.global_position, notices.back()),
            "volta ao risco pelo chão para testar outra onda com esquiva"):
        return false
    var fan: Dictionary = notices.back()
    var armor: float = actor.hp
    var no_hit_start := player_hurt_events
    var before_deflect := deflects
    if not result(await swing(actor) and is_equal_approx(armor, actor.hp) and deflects == before_deflect + 1,
            "golpe real com mira antes da exposição é rebatido pela guarda"):
        return false
    dodge_ticket = notices.size()
    if not result(await visit(feet(ARD_DODGE), 0.13, 100)             and outside_angle(game.player.global_position, fan) and int(fan.samples) == 0,
            "deslocamento lateral a pé sai do leque antes de o arco começar"):
        return false
    if not result(await wait_open_guard(actor, 420) and player_hurt_events == no_hit_start             and swept_past_while_outside and not warning_visible(),
            "o arco passa na mesma distância, mas fora do ângulo; nenhum dano e aviso some na janela"):
        return false
    if not result(await swing(actor) and actor.hp < armor and actor.hp > 0.0,
            "o mesmo golpe normal agora reduz a vida de Ardelume exposto"):
        return false
    max_hit = maxf(max_hit, armor - actor.hp)
    return true


func pause_ard(actor: Node3D) -> bool:
    var id := actor.get_instance_id()
    var hp: float = actor.hp
    if not result(await walk_ferrum(ARD_TO_RETREAT), "caminha dentro da arena junto à saída"):
        return false
    var now := notices.size()
    if not result(await wait_ard_notice(now), "o leque seguinte anuncia o ataque antes da saída"):
        return false
    var sweeps := sweep_samples
    var hurt := player_hurt_events
    if not result(await walk_ferrum([ARD_EGRESS]), "sai a pé para o corredor adjacente, sem abandonar o tema"):
        return false
    await ticks(115)
    if not result(furnace_here() and not encounter.duel_bounds.has_point(game.player.global_position)             and active_boss() == actor and actor.get_instance_id() == id and not actor.is_physics_processing()             and sweep_samples == sweeps and hurt == player_hurt_events and not warning_visible()
            and is_equal_approx(actor.hp, hp),
            "fora da arena não há arco atrasado; luta suspensa preserva a mesma instância e HP"):
        return false
    if not result(await walk_ferrum([ARD_TO_RETREAT.back()]) and active_boss() == actor             and actor.is_physics_processing() and ardelume_count() == 1             and not is_instance_valid(encounter.pedestal) and is_equal_approx(actor.hp, hp),
            "volta pelo mesmo corredor e retoma a mesma luta, sem novo altar ou chefe"):
        return false
    return true


func finish_ard_fight(actor: Node3D) -> bool:
    if not await visit(feet(ARD_DODGE), 0.16, 210):
        return false
    var last := -2000
    for i in 4900:
        if ArdelumeProgress.is_defeated(game.meta, ARD_REGION):
            return not game.stats.dead
        if not is_instance_valid(actor) or game.stats.dead:
            break
        if actor.phase == &"exposed" and Time.get_ticks_msec() >= last + 640:
            last = Time.get_ticks_msec()
            await swing(actor)
        await physics_frame
    print("ARDELUME deadline hp=", actor.hp if is_instance_valid(actor) else -1, " jogador=", game.stats.health, " posição=", game.player.global_position)
    return false


func ard_terrain(b: AABB) -> PackedByteArray:
    var blocks := PackedByteArray()
    var lo := Vector3i(b.position.floor())
    var hi := Vector3i(b.end.ceil())
    for x in range(lo.x, hi.x):
        for z in range(lo.z, hi.z):
            for y in range(lo.y, hi.y):
                blocks.append(game.world.get_block(x, y, z))
    return blocks


func ard_lights() -> Array[int]:
    var lights: Array[int] = []
    for node: Node in game.find_children("*", "Light3D", true, false):
        if not node.is_queued_for_deletion():
            lights.append(node.get_instance_id())
    lights.sort()
    return lights


func ardelume_main() -> void:
    if not result(not ARD_TO_APPROACH.is_empty() and await new_ardelume_world(),
            "mundo descartável Sob./Pacífico abre no corredor oeste das Fornalhas"):
        return
    watch_player_ard()
    encounter = game.get("ardelume_encounter")
    await ticks(11)
    if not result(is_instance_valid(encounter) and game.root_grotto.views.is_empty()             and not is_instance_valid(encounter.pedestal) and ardelume_count() == 0,
            "nenhum altar, ator ou malha das Fornalhas fora do alcance"):
        return
    if not result(await walk_ferrum(Furnaces.FURNACE_ROUTE.slice(0, 8), 1) and await wait_ardelume(true),
            "entra a pé nas Fornalhas, encontra o altar voluntário no salão de referência"):
        return
    if not result(ardelume_count() == 0 and not is_instance_valid(game.mobs.encounter_actor),
            "aproximação não começa o combate automaticamente"):
        return
    equip_kit()
    if not result(await walk_ferrum(ARD_TO_APPROACH), "chega aos degraus e à soleira por terra firme"):
        return
    var focus: Vector3 = encounter.pedestal.global_position + Vector3.UP * 0.22
    await use_at(focus)
    if not result(ardelume_count() == 0 and is_instance_valid(encounter.pedestal),
            "mirar o altar do lado externo da arena não invoca o chefe"):
        return
    if not result(await walk_ferrum(ARD_TO_INSIDE), "entra na arena pela abertura natural e pisa na faixa seca"):
        return
    await use_at(game.player.eye_position() + Vector3.UP * 3)
    if not result(ardelume_count() == 0, "clicar fora do foco também não invoca"):
        return
    var bounds: AABB = encounter.duel_bounds
    await ticks(24)
    var start := Vector3(floorf(bounds.position.x) - 1.0, floorf(bounds.position.y), floorf(bounds.position.z) - 1.0)
    var area := Vector3(ceilf(bounds.size.x) + 2.0, 6.0, ceilf(bounds.size.z) + 2.0)
    watch_terrain = AABB(start, area)
    var baseline := ard_terrain(watch_terrain)
    var lighting := ard_lights()
    encounter.child_entered_tree.connect(actor_added_ard)
    await use_at(focus)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and ardelume_count() == 1 and game.mobs.encounter_actor == actor             and not is_instance_valid(encounter.pedestal) and actor.is_physics_processing(),
            "clique direito mirando no altar invoca exatamente um Ardelume"):
        return
    if not await ard_pulse_then_dodge(actor) or not await pause_ard(actor):
        return
    if not result(await finish_ard_fight(actor), "Ardelume derrotado com golpes reais durante a exposição"):
        return
    await process_frame
    var disk: Dictionary = root.get_node("SaveManager").load_meta(world_id)
    result(ArdelumeProgress.is_defeated(disk, ARD_REGION) and int(disk.get("version", 0)) == 3         and int(disk.get("chunk_format", 1)) == 1 and not is_instance_valid(game.mobs.encounter_actor),
        "vitória regional salva em CBT1/v3, sem deixar ator ocupando a arena")
    await ticks(185)
    result(ardelume_count() == 0 and not is_instance_valid(encounter.pedestal) and not warning_visible(),
        "a queda não deixa chefe processando, arco restante ou altar duplicado")
    result(track_geometry and reuse_board and board_id != 0 and furthest >= 3.0 and sweep_samples >= 110,
        "leque horizontal de ângulo travado e arco crescente conferem com o aviso e reutilizam um mesmo nó visual")
    result(changed_cells.is_empty() and ard_terrain(watch_terrain) == baseline and ard_lights() == lighting
        and game.drops.get_child_count() == 0,
        "durante o duelo nenhum dos %s voxels mudou; não gerou luz de cena, fogo/lava ou item" % baseline.size())
    if not result(await reopen_scene() and await wait_ardelume(false), "reabre pelo menu no mesmo salão natural"):
        return
    if not result(ArdelumeProgress.is_defeated(game.meta, ARD_REGION) and ardelume_count() == 0             and not is_instance_valid(encounter.pedestal) and not warning_visible() and ard_terrain(watch_terrain) == baseline,
            "vitória preservada e terreno idêntico no save reaberto; sem respawn, altar ou arco"):
        return
    await use_at(focus)
    result(ardelume_count() == 0 and not is_instance_valid(game.mobs.encounter_actor)         and teleports == 0 and not game.player.flying,
        "clicar no lugar antigo não invoca; entrada, combate e saída ocorreram sem teleporte ou voo")
    ardelume_completed = true


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await ardelume_main()
    stop_motion()
    result(ardelume_completed, "fixture completou vitória, save e reabertura; nenhuma saída antecipada silenciosa")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Ardelume na cena: ", failures, " falhas; avisos=", notices.size(), " amostras_arco=", sweep_samples,
        " avanço_máximo=", snappedf(furthest, 0.001))
    quit(int(failures != 0))
