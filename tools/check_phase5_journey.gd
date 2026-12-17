extends "res://tools/check_brocaco.gd"
## Playthrough guiado em um único mundo descartável padrão, Godot 4.7.2.
## Metadados só escolhem o patamar inicial. Nenhum teleporte depois de abrir,
## nenhum ajuste de HP, abertura de porta por script ou edição de terreno.
## Kit de QA: espada de ferro, armadura de ferro e pão, uma vez no início.
## Sobrevivência/Pacífico isola os dois encontros autorais dos hostis comuns;
## -- --normal preserva a dificuldade Normal para teste manual suplementar.
const ROOTS_REGION := Vector2i(-2, 3)
const RUST_REGION := Vector2i(-2, 4)
const ARMOR_PIECES := Ids.ARMOR_PIECES
const BROTA_SLOT := "-2,3"
const JourneySave = preload("res://tools/phase5_journey_save.gd")
const JourneyMetrics = preload("res://tools/phase5_journey_metrics.gd")
const JourneyVisual = preload("res://tools/phase5_journey_visual.gd")
const JourneyRoute = preload("res://tools/phase5_journey_route.gd")

var journey_teleports := 0
var chosen_point := Vector3.ZERO
var chosen_radius := 0.0
var eruptions_seen := 0
var same_eruption_point := true
var damage_events := 0
var metrics := JourneyMetrics.new()


func check(ok: bool, detail: String) -> bool:
    verify(ok, detail)
    return ok


func broken(detail: String) -> bool:
    print("JOURNEY falha em ", game.player.global_position, " | ", detail)
    return check(false, detail)


func on_teleported(_position: Vector3) -> void:
    journey_teleports += 1


func on_hurt() -> void:
    damage_events += 1


func on_warn(point: Vector3, radius: float, _duration: float) -> void:
    chosen_point = point
    chosen_radius = radius


func on_impact(point: Vector3, radius: float) -> void:
    eruptions_seen += 1
    same_eruption_point = same_eruption_point and point.is_equal_approx(chosen_point) and is_equal_approx(radius, chosen_radius)


func initialize_kit() -> void:
    game.inventory.slots[0] = Stack.new(Ids.SWORD_IRON, 1)
    game.inventory.slots[1] = Stack.new(Ids.BREAD, 6)
    for i in ARMOR_PIECES:
        game.inventory.slots[game.inventory.ARMOR_START + i] = Stack.new(Ids.ARMOR_FIRST + ARMOR_PIECES + i, 1)
    game.inventory.changed.emit()


func capture(label: String) -> void:
    print("JOURNEY marco=", label, " pos=", game.player.global_position, " hp=", game.stats.health)
    var absent: Array = ["brocaco", "dona_brota"] if label in ["surface", "mine_entry", "mine_reopened", "roots", "brota_reopened", "rust", "reopened"] else []
    metrics.capture(label, absent)


func check_visual(want: Dictionary, label: String) -> bool:
    var problems := JourneyVisual.errors(JourneyVisual.capture(game), want)
    for problem: String in problems:
        print("JOURNEY cena: ", problem)
    return check(problems.is_empty(), label)


## Reavalia a direção, priorizando passos curtos em células reais. A física e
## o salto automático continuam no PlayerController; não definimos posição.
func move_cell(cell: Vector3i, limit := 215, tolerance := 0.25) -> bool:
    var goal := feet(cell)
    var player = game.player
    Input.action_press("move_forward")
    for i in limit:
        var at: Vector3 = player.global_position
        var aim := Vector2(goal.x - at.x, goal.z - at.z)
        if aim.length() <= tolerance:
            Input.action_release("move_forward")
            if absf(at.y - goal.y) <= 0.75:
                await ticks(2)
                return not game.stats.dead and not game.player.flying
            await physics_frame
            continue
        Input.action_press("move_forward")
        player.rotation.y = atan2(-aim.x, -aim.y)
        player.head.rotation.x = 0.0
        if game.stats.dead or game.player.flying:
            break
        await physics_frame
    Input.action_release("move_forward")
    return false


func guided_leg(points: Array[Vector3i], name: String) -> bool:
    var first: Vector3 = game.player.global_position
    if first.distance_to(feet(points.front())) >= 0.75:
        return broken(name + " começa fora do primeiro pé: " + str(points.front()))
    for i in range(1, points.size()):
        if not await move_cell(points[i]):
            return broken("%s travou na célula %d/%d: %s" % [name, i, points.size() - 1, points[i]])
        if i % 30 == 0:
            print("JOURNEY caminho=", name, " passo=", i, "/", points.size() - 1)
    await ticks(18)
    var real: Vector3 = game.player.global_position
    var target := feet(points.back())
    return check(real.distance_to(target) < 0.47 and game.player.body.on_floor and not game.player.flying
        and not game.stats.dead, "%s pelos controles e piso natural (%d passos)" % [name, points.size() - 1])


func defeat_mine(layout: Dictionary, plan: Dictionary) -> bool:
    var key_room: int = plan.roles.find(Plan.KEY)
    var arena_room: int = plan.roles.find(Plan.ARENA)
    var entry: Vector3i = layout.entry
    if not check(await visit_rooms(plan, entry, room_route(plan, 0, key_room, Plan.OPEN), 2.0),
            "corredores reais da Mina levam ao pedestal da chave"):
        return false
    await click_at(Vector3(layout.key) + Vector3(0.5, 0.27, 0.5))
    if not check(game.meta.get("brocaco_keys", {}).get(MINE_ID, false)
            and not game.world.mine_barriers.has(layout.gate[3]),
            "chave recolhida pela mira abre o portão real"):
        return false
    if not check(await visit_rooms(plan, entry, room_route(plan, key_room, arena_room, Plan.GATE), 4.0),
            "arena acessada a pé pelo portão destravado"):
        return false
    await ticks(6)
    if not check(is_instance_valid(game.mine_encounter.boss), "entrada na arena aciona Brocaço"):
        return false
    capture("brocaco")
    check_visual({"theme": &"", "boss": &"brocaco", "region": REGION}, "só Brocaço presente na arena da Mina")
    if not check(await fight(), "Brocaço vencido pela luta real: giro, carga e vulnerabilidade"):
        return false
    if not check(not game.world.mine_barriers.has(layout.seal[3])
            and not game.world.mine_barriers.has(layout.shortcut[3]),
            "vitória libera o selo e o atalho"):
        return false
    if not check(await walk_toward(feet(layout.arena)) and await walk_toward(feet(layout.treasure), 2.0),
            "chega ao prêmio depois de passar pela arena"):
        return false
    var prize := Vector3(layout.treasure) + Vector3(0.5, 0.38, 0.5)
    await click_at(prize)
    await click_at(prize)
    if not check(status() == "claimed" and game.inventory.count_of(SEAL) == 1,
            "um Selo do Sino Partido no inventário após dois usos do pedestal"):
        return false
    capture("mine_won")
    if not check(await walk_toward(feet(layout.arena)), "retorna a pé ao raio em que Brocaço apareceria"):
        return false
    if not await reopen_in_place("Mina vencida"):
        return false
    var errors: Array[String] = []
    for i in 180:
        errors = JourneySave.mine_reopen_errors(game, REGION)
        if errors.is_empty():
            break
        await physics_frame
    if not check_messages(errors, "Mina reaberta no raio de invocação: sem Brocaço e as três passagens abertas"):
        return false
    capture("mine_reopened")
    check_visual({"theme": &"", "boss": &"", "region": REGION}, "arena reaberta sem ator de Brocaço residual")
    return check(await walk_toward(feet(layout.treasure)) and await walk_toward(feet(layout.entry)),
        "atalho liberado permite voltar a pé à entrada da Mina")


func planar(a: Vector3, b: Vector3) -> float:
    return Vector2(a.x - b.x, a.z - b.z).length()


func to_lane(goal: Vector3) -> bool:
    var player = game.player
    var at: Vector3 = player.global_position
    if planar(at, goal) <= 0.14:
        Input.action_release("move_forward")
        return true
    player.rotation.y = atan2(at.x - goal.x, at.z - goal.z)
    player.head.rotation.x = 0.0
    Input.action_press("move_forward")
    return false


func brota_victory() -> bool:
    return game.meta.get("dona_brota", {}).get(BROTA_SLOT, false) == true


# Adaptado do teste individual da Dona Brota. Observa os sinais da erupção e
# usa a mira/hitbox reais, sem redefinir o ator para encaixar o percurso.
func duel_brota(actor: Node3D, encounter: Node, lane_a: Vector3, lane_b: Vector3) -> bool:
    var goal := lane_a
    var last_phase: StringName = &""
    var last_attack := -1000
    var was_in_radius := false
    var escaped := false
    var got_warning := false
    var before_hurt := damage_events
    var exposed_hit := false
    var observed_impact := false
    var checked_warning := false
    var checked_impact := false
    for i in 3000:
        if brota_victory() or not is_instance_valid(actor) or game.stats.dead:
            break
        var p: Vector3 = game.player.global_position
        var phase: StringName = actor.phase
        if phase != last_phase:
            print("JOURNEY Dona fase=", phase, " chefe_hp=", actor.hp, " jogador_hp=", game.stats.health)
            if phase == &"windup":
                before_hurt = damage_events
                was_in_radius = chosen_radius > 0.0 and planar(p, chosen_point) <= chosen_radius
                goal = lane_a if planar(chosen_point, lane_a) > planar(chosen_point, lane_b) else lane_b
            if phase == &"exposed" and last_phase == &"eruption":
                escaped = escaped or (was_in_radius and planar(p, chosen_point) > chosen_radius
                    and damage_events == before_hurt)
            last_phase = phase
        if phase == &"windup" and is_instance_valid(encounter.warning):
            got_warning = got_warning or (encounter.warning.visible
                and planar(encounter.warning.global_position, chosen_point) < 0.02
                and is_equal_approx(encounter.warning.scale.x, chosen_radius))
        if got_warning and not checked_warning:
            checked_warning = true
            check_visual({"theme": &"roots", "boss": &"dona_brota", "warning": true, "region": ROOTS_REGION},
                "aviso de Dona Brota visível somente no tema raízes e antes do impacto")
        if phase == &"eruption" and is_instance_valid(encounter.eruption):
            observed_impact = observed_impact or (encounter.eruption.visible
                and planar(encounter.eruption.global_position, chosen_point) < 0.02)
        if observed_impact and not checked_impact:
            checked_impact = true
            check_visual({"theme": &"roots", "boss": &"dona_brota", "eruption": true, "region": ROOTS_REGION},
                "o impacto troca o aviso por um único efeito local")
        if to_lane(goal) and phase == &"exposed" and i - last_attack >= 32:
            look_at_point(actor.global_position + Vector3.UP * 1.15)
            var eye: Vector3 = game.player.eye_position()
            var aim: Vector3 = -game.player.head.global_basis.z
            var wall: Dictionary = game.world.raycast(eye, aim, game.interaction.REACH)
            var hit: Dictionary = game.mobs.raycast_mob(eye, aim, float(wall.get("dist", game.interaction.REACH)))
            if hit.get("mob") == actor:
                last_attack = i
                var hp: float = actor.hp
                await click_action("attack")
                exposed_hit = exposed_hit or (is_instance_valid(actor) and actor.hp < hp)
        await physics_frame
    Input.action_release("move_forward")
    check(escaped and got_warning and observed_impact and eruptions_seen > 0 and same_eruption_point,
        "Dona Brota avisa, erupção mantém a mira no ponto e a esquiva sai do raio")
    check(exposed_hit, "ataque normal alcança Dona Brota na janela exposta")
    return brota_victory() and not game.stats.dead


func defeat_brota() -> bool:
    var encounter: Node = game.dona_brota_encounter
    var roots: Node3D = game.root_grotto
    for i in 150:
        if not encounter.arena.is_empty() and not roots.views.is_empty():
            break
        await physics_frame
    if not check(roots.region == ROOTS_REGION and roots.theme == &"roots"
        and roots.local_name() == "Grutas das Raízes" and not encounter.arena.is_empty(),
        "salão das Raízes reconhecido com arena natural para Dona Brota"):
        return false
    capture("roots")
    check_visual({"theme": &"roots", "boss": &"", "marker": true, "region": ROOTS_REGION},
        "só a decoração das Raízes e o foco inativo antes da luta da Dona")
    var arena: Dictionary = encounter.arena
    var a: Vector3i = arena.pedestal + Vector3i(2, 0, -2)
    var b: Vector3i = arena.pedestal + Vector3i(2, 0, -4)
    var roots_entry: Vector3i = JourneyRoute.mine_to_grotto().back()
    var arrival := Vector3i(a.x, a.y, roots_entry.z)
    if not check(await move_cell(arrival) and await move_cell(a), "jogador alcança o foco da Dona a pé"):
        return false
    await ticks(20)
    if not check(not is_instance_valid(encounter.boss) and is_instance_valid(encounter.marker),
            "foco está presente e o encontro não começa sem usar"):
        return false
    var focal := Vector3(arena.pedestal) + Vector3(0.5, 0.10, 0.5)
    await click_at(focal)
    var actor: Node3D = encounter.boss
    if not check(is_instance_valid(actor), "usar o foco pela mira invoca Dona Brota"):
        return false
    capture("dona_brota")
    if actor.attack_point.is_finite():
        on_warn(actor.attack_point, actor.ERUPTION_RADIUS, 0.0)
    actor.telegraph.connect(on_warn)
    actor.eruption_at.connect(on_impact)
    var won := await duel_brota(actor, encounter, feet(a), feet(b))
    if not check(won, "Dona Brota vencida somente com os controles de Sobrevivência"):
        return false
    capture("brota_won")
    if not await reopen_in_place("Gruta vencida"):
        return false
    var errors: Array[String] = []
    for i in 180:
        errors = JourneySave.brota_reopen_errors(game, ROOTS_REGION)
        if errors.is_empty():
            break
        await physics_frame
    if not check_messages(errors, "Gruta reaberta na arena natural: sem Dona Brota e sem o foco de invocação"):
        return false
    capture("brota_reopened")
    check_visual({"theme": &"roots", "boss": &"", "marker": false, "region": ROOTS_REGION},
        "Raízes preservadas sem Dona Brota, foco ou avisos residuais")
    return check(await move_cell(arrival) and await move_cell(roots_entry),
        "volta pelo salão da Dona ao corredor de ligação original")


func wait_rust() -> bool:
    var controller: Node3D = game.root_grotto
    for i in 200:
        if controller.theme == &"rust" and not controller.views.is_empty():
            return controller.region == RUST_REGION and controller.local_name() == "Galerias Ferruginosas" \
                and game.dona_brota_encounter.arena.is_empty() and not is_instance_valid(game.dona_brota_encounter.boss)
        await physics_frame
    return false


func observe_player() -> void:
    game.player.teleported.connect(on_teleported)
    game.player.hurt.connect(on_hurt)


func reopen_in_place(label: String) -> bool:
    var last_position: Vector3 = game.player.global_position
    metrics.detach()
    if not check(await reopen(), label + ": mesmo mundo saiu e reabriu pelo fluxo normal"):
        return false
    metrics.attach(game)
    observe_player()
    return check(game.world_id == id and last_position.distance_to(game.player.global_position) < 0.60,
        label + ": mesmo ID e mesma posição da partida salva")


func check_messages(messages: Array[String], name: String) -> bool:
    for detail in messages:
        print("JOURNEY ", name, ": ", detail)
    return check(messages.is_empty(), name)


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        verify(false, "use XDG_DATA_HOME descartável sob /tmp; nunca rode com um save real")
        quit(1)
        return
    var save = root.get_node("SaveManager")
    var layout := Mine.encounter_layout(SEED, REGION)
    var plan := Plan.generate(SEED, REGION)
    var terrain = Terrain.new(SEED, 1.0, false, 2)
    var access: Dictionary = terrain.surface_access(REGION)
    if not check(access.has("outside"), "semente de referência possui patamar exterior"):
        await finish()
        return
    var difficulty := 2 if "--normal" in OS.get_cmdline_user_args() else 0
    print("JOURNEY dificuldade=", Ids.DIFFICULTY_NAMES[difficulty], " seed=", SEED)
    id = save.create_world("Percurso fase 5 QA", SEED, Ids.MODE_SURVIVAL, difficulty, 4)
    if not check(not id.is_empty(), "cria exatamente um mundo descartável padrão"):
        await finish()
        return
    var meta: Dictionary = save.load_meta(id)
    var outside := outdoor_feet(terrain, access.outside, true)
    var start := feet(outside)
    meta["player"] = {"pos": [start.x, start.y, start.z], "flying": false}
    if not check(outside.y >= 0 and save.save_meta(id, meta) and await open_world(),
        "mundo abriu em Sobrevivência no patamar seco gerado"):
        await finish()
        return
    metrics.attach(game)
    observe_player()
    root.get_node("Settings").auto_jump = true  # opção normal de movimento
    initialize_kit()
    capture("surface")
    var cells: Array[Vector3i] = access.path
    if not check(await surface_leg(cells, feet(layout.entry), true),
        "desce da superfície à entrada verdadeira da mina sem voo ou teleporte"):
        await finish()
        return
    capture("mine_entry")
    if not await defeat_mine(layout, plan) or not await guided_leg(JourneyRoute.mine_to_grotto(), "Mina→Raízes"):
        await finish()
        return
    if not await defeat_brota() or not await guided_leg(JourneyRoute.grotto_to_rust(), "Raízes→Ferruginosas"):
        await finish()
        return
    if not check(await wait_rust(), "Galerias Ferruginosas aparecem no mesmo mundo sem segunda Dona Brota"):
        await finish()
        return
    capture("rust")
    check_visual({"theme": &"rust", "boss": &"", "region": RUST_REGION},
        "só lotes Ferruginosas no final, sem chefes ou avisos residuais")
    check(journey_teleports == 0 and not game.player.flying, "trajeto inteiro sem chamar teleporte ou voo")
    check_messages(JourneySave.progress_errors(game, REGION, ROOTS_REGION), "progressão integrada antes de salvar")
    var before: Vector3 = game.player.global_position
    if not check(game.save_game(), "mundo de Sobrevivência padrão salvo nas Ferruginosas"):
        await finish()
        return
    check_messages(JourneySave.disk_errors(save, id, REGION, ROOTS_REGION, before),
        "chave, selo, posição e ambas as vitórias conferidos em CBT1/v3 no disco")
    if not await reopen_in_place("Ferruginosas"):
        await finish()
        return
    check(await wait_rust(), "tema Ferruginosas restaurado ao reabrir na mesma posição")
    capture("reopened")
    check_visual({"theme": &"rust", "boss": &"", "region": RUST_REGION},
        "Ferruginosas reabre sem decoração de outro tema ou restos de chefe")
    check(status() == "claimed" and game.inventory.count_of(SEAL) == 1 and brota_victory(),
        "uma vitória contra cada chefe e um único selo persistem na mesma sessão salva")
    check_messages(JourneySave.progress_errors(game, REGION, ROOTS_REGION), "estado integrado conferido após a reabertura")
    check_messages(metrics.finish().violations, "instrumentação não detecta atores ou lotes órfãos")
    print("JOURNEY final falhas=", failures)
    await finish()
