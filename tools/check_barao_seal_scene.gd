extends "res://tools/check_barao_scene.gd"
## Playtest do Selo da Maré com o mundo padrão Sob./Pacífico.
## A mochila de QA recebe espada, armadura e pedras antes da luta. Nenhum
## teleporte, alteração de HP ou vitória artificial no ensaio principal.
## Um ensaio separado (-- --legacy) usa o formato de vitória v3 anterior.
const TideReward = preload("res://scripts/core/barao_reward.gd")
const InventoryType = preload("res://scripts/player/inventory.gd")
const SEAL_ID := 392
const FREE_SLOT := 1

var intended_pedestal := Vector3.INF
var before_basin := PackedByteArray()
var claim_cycle_seen := false


func create_reward_world(legacy: bool) -> bool:
    var saves = root.get_node("SaveManager")
    world_id = saves.create_world("Barão Selo QA" if not legacy else "Barão Vitória Antiga QA",
        LAKE_SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var p := feet(APPROACH_LAKE.front())
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    if legacy:
        meta["barao"] = {BARAO_REGION_KEY: true}
    return saves.save_meta(world_id, meta) and await start_lake_scene()


func count_seals() -> int:
    return game.inventory.count_of(SEAL_ID)


func no_loose_seals() -> bool:
    for child: Node in game.drops.get_children():
        if not child.is_queued_for_deletion() and child.get("item_id") == SEAL_ID:
            return false
    return true


func hud_contains(text: String) -> bool:
    for child: Node in game.hud._msg_box.get_children():
        if child is Label and text in child.text and not child.is_queued_for_deletion():
            return true
    return false


func pending() -> bool:
    return TideReward.is_pending(game.meta, LAKE_REGION)


func claimed() -> bool:
    return typeof(game.meta.get("barao_seal")) == TYPE_BOOL and game.meta.get("barao_seal") == true


func reward_node() -> Node3D:
    if not is_instance_valid(baron):
        return null
    var marker: Node3D = baron.reward_pedestal
    return marker if is_instance_valid(marker) and not marker.is_queued_for_deletion() else null


func wait_reward() -> bool:
    baron = game.get("barao_encounter")
    if not is_instance_valid(baron):
        return false
    for i in 150:
        var actor := live_baron()
        var harmless: bool = actor == null or (actor.hp <= 0.0 and not actor.is_physics_processing())
        if pending() and is_instance_valid(reward_node()) and harmless and not is_instance_valid(game.mobs.encounter_actor):
            return true
        await physics_frame
    return false


func reward_position() -> Vector3:
    # Mesma posição original do foco ou outra colocação seca permitida.
    var pedestal := reward_node()
    return pedestal.global_position if is_instance_valid(pedestal) else Vector3.INF


func reward_aim() -> Vector3:
    return reward_position() + Vector3.UP * 0.24


func hook_live_scene() -> void:
    observe_player()
    phase_awareness()


func reopen_tide() -> bool:
    game._leave_to_menu()
    await scene_changed
    return await start_lake_scene()


func same_basin() -> bool:
    var now := await stable_basin_sample()
    return now.size() == 315 and count_pool_sources(now) == POOL_SOURCE_COUNT and now == before_basin


func full_kit() -> void:
    battle_kit()
    for i in range(1, game.inventory.SIZE):
        # Q sobre uma pilha unitária abre exatamente um espaço, sem editar a
        # mochila em código depois de começar a luta.
        game.inventory.slots[i] = Stack.new(Ids.COBBLE, 1 if i == FREE_SLOT else 64)
    game.inventory.changed.emit()


func one_empty_slot() -> bool:
    var empty := 0
    for i in game.inventory.SIZE:
        empty += int(game.inventory.slots[i] == null)
    return empty == 1 and game.inventory.slots[FREE_SLOT] == null and game.inventory.can_add(SEAL_ID, 1)


func free_slot_by_input(point: Vector3) -> bool:
    await press_baron("slot_2")
    if game.interaction.selected != FREE_SLOT or game.inventory.slots[FREE_SLOT] == null:
        print("SELO entrada da hotbar selecionou ", game.interaction.selected)
        return false
    var p: Vector3 = game.player.eye_position()
    var away := Vector3(p.x - point.x, 0.0, p.z - point.z).normalized()
    look_at_baron_target(p + away * 8.0)
    await press_baron("drop_item")
    return one_empty_slot()


func saved_count(meta: Dictionary) -> int:
    var data: Variant = meta.get("player")
    if not data is Dictionary or not data.get("inventory") is Array:
        return -1
    var bag := InventoryType.new()
    bag.deserialize(data.inventory)
    return bag.count_of(SEAL_ID)


func walk_to_reward() -> bool:
    var stand_position := reward_position()
    if not stand_position.is_finite():
        return false
    var marker_cell := Vector3i(stand_position.floor())
    var route: Array[Vector3i] = []
    var at: Vector3 = game.player.global_position
    # Leste intacto: depois da luta mantemos a borda de x827 e a altura
    # estável até o altar; o controle antigo já começa ao lado do pedestal.
    if at.z < -42.7 and at.x >= 826.5:
        for z in range(floori(at.z) + 1, -41):
            route.append(Vector3i(827, 8, z))
    var side := Vector3i(1, 0, 0)
    if marker_cell.x <= 823:
        route.append_array([Vector3i(825,8,-42), Vector3i(825,7,-41), Vector3i(825,7,-40),
            Vector3i(824,7,-40), Vector3i(823,7,-40), Vector3i(822,7,-40), Vector3i(822,7,-41),
            Vector3i(822,8,-42)])
        side = Vector3i.LEFT
    route.append(marker_cell + side)
    if not await steady_steps(route):
        return false
    var eye: Vector3 = game.player.eye_position()
    var want := reward_aim()
    var direction := eye.direction_to(want)
    var hit: Dictionary = game.world.raycast(eye, direction, game.interaction.REACH)
    return eye.distance_to(want) < game.interaction.REACH \
        and float(hit.get("dist", INF)) >= eye.distance_to(want) - 0.12 \
        and game.player.body.on_floor and not game.player.in_water and not game.player.flying


func defeat_for_reward() -> bool:
    if not result(await arena_ready() and game.root_grotto.theme == &"lake",
            "Lago natural habilita o altar, sem recompensa antes de vencer"):
        return false
    if not result(await steady_steps(FROM_BANK_TO_ALTAR), "chega ao altar a pé em terra firme"):
        return false
    if not result(live_baron() == null and reward_node() == null and not pending(),
            "entrar no Lago não invoca Barão nem cria pedestal do prêmio"):
        return false
    full_kit()
    if not result(not game.inventory.can_add(SEAL_ID, 1) and count_seals() == 0,
            "a mochila está lotada antes do combate, mas a espada segue equipada"):
        return false
    intended_pedestal = baron.pedestal.global_position
    await use_baron_at(intended_pedestal + Vector3.UP * 0.19)
    var actor := live_baron()
    if not result(is_instance_valid(actor) and game.mobs.encounter_actor == actor, "mira e clique direito invocam um Barão"):
        return false
    observe_baron(actor)
    if not result(await wade_to_baron_axis(), "alcança a faixa da onda dentro d'água pelos controles normais"):
        return false
    if not result(await baron_duel(actor, true) and escaped_strip and straight_monotonic
            and defense_observed and exposed_damage > 0.0,
            "esquiva lateral na água e golpe pela mira após abrir a guarda"):
        return false
    if not result(await baron_duel(actor, false), "Barão vencido por ataques reais, sem ajustar vida ou estado"):
        return false
    await process_frame
    return result(pending() and not claimed() and count_seals() == 0 and no_loose_seals()
        and await same_basin(),
        "vitória cria o selo pendente, sem entrega automática ou alteração nos 315 voxels do lago")


func legacy_fixture() -> void:
    if not result(await wait_reward(), "save v3 de vitória booleana antiga oferece o selo e não recria o chefe"):
        return
    result(game.root_grotto.theme == &"lake" and not is_instance_valid(baron.pedestal),
        "lago antigo mantém decoração e sem foco de invocação")
    if not result(await walk_to_reward(), "pedestal de vitória antiga alcançável a pé pela mira real"):
        return
    var point := reward_aim()
    await use_baron_at(point)
    await process_frame
    result(count_seals() == 1 and claimed() and reward_node() == null, "vitória antiga também concede exatamente um selo")
    var saves = root.get_node("SaveManager")
    var meta: Dictionary = saves.load_meta(world_id)
    result(meta.get("barao", {}).get(BARAO_REGION_KEY, false) == true
        and meta.get("barao_seal", false) == true and saved_count(meta) == 1 and await same_basin(),
        "save antigo preserva água e vitória, soma coleta e guarda o selo no inventário")
    claim_cycle_seen = true


func claim_won_reward() -> void:
    if not result(await wait_reward() and await walk_to_reward(), "vitória monta pedestal alcançável a pé junto do foco antigo"):
        return
    result(intended_pedestal.is_finite() and planar_lake(reward_position(), intended_pedestal) <= 2.03
        and absf(reward_position().y - intended_pedestal.y) < 0.50,
        "sem edição no salão, o selo da Maré aparece junto ao altar original")
    var point := reward_aim()
    var pedestal_id := reward_node().get_instance_id()
    await use_baron_at(point)
    await ticks(5)
    if not result(pending() and not claimed() and count_seals() == 0 and no_loose_seals()
            and not game.inventory.can_add(SEAL_ID, 1) and is_instance_valid(reward_node())
            and reward_node().get_instance_id() == pedestal_id
            and hud_contains("Mochila cheia. O selo continua no pedestal."),
            "clique correto com mochila cheia avisa, não gasta a coleta nem cria selo solto"):
        return
    var saves = root.get_node("SaveManager")
    var meta: Dictionary = saves.load_meta(world_id)
    result(TideReward.is_pending(meta, LAKE_REGION) and saved_count(meta) == 0,
        "no disco, vitória persistida e recompensa ainda pendente após tentativa cheia")
    var same_pos: Vector3 = game.player.global_position
    if not result(await reopen_tide(), "sai e reabre normalmente o mesmo save ainda pendente"):
        return
    hook_live_scene()
    if not result(await wait_reward() and game.world_id == world_id and game.player.global_position.distance_to(same_pos) < 0.50
            and not game.inventory.can_add(SEAL_ID, 1) and count_seals() == 0
            and not is_instance_valid(baron.pedestal) and not is_instance_valid(game.mobs.encounter_actor),
            "save reaberto conserva posição, mochila cheia, selo pendente e nenhum respawn"):
        return
    result(await same_basin(), "reabrir ainda pendente mantém as fontes e a borda intactas")
    point = reward_aim()
    if not result(await free_slot_by_input(point), "tecla 2 e Q soltam a pedra unitária e liberam um único espaço"):
        return
    # A mira está voltada ao lado oposto desde Q. Prova o teste de foco tendo
    # espaço livre; um RMB qualquer não pode gastar uma recompensa remota.
    await press_baron("use")
    if not result(count_seals() == 0 and pending() and not claimed() and is_instance_valid(reward_node())
            and one_empty_slot(),
            "RMB longe da mira do pedestal não coleta, mesmo com espaço livre"):
        return
    await use_baron_at(point)
    await process_frame
    if not result(count_seals() == 1 and claimed() and not pending() and reward_node() == null and no_loose_seals()
            and hud_contains("Selo da Maré recebido."),
            "na mira correta o pedestal entrega exatamente um selo e é removido"):
        return
    await use_baron_at(point)
    await ticks(6)
    result(count_seals() == 1 and claimed() and reward_node() == null,
        "RMB repetido na posição antiga não duplica o selo")
    meta = saves.load_meta(world_id)
    result(meta.get("barao", {}).get(BARAO_REGION_KEY, false) == true
            and meta.get("barao_seal", false) == true and saved_count(meta) == 1,
        "grava vitória, coleta única e selo no inventário antes de outro reload")
    if not result(await reopen_tide(), "reabre o save com o selo já coletado"):
        return
    baron = game.get("barao_encounter")
    await ticks(30)
    result(count_seals() == 1 and claimed() and not pending() and reward_node() == null
            and not is_instance_valid(baron.pedestal) and live_baron() == null,
        "reabertura mantém um selo, sem renderizar outro pedestal ou reinvocar Barão")
    await use_baron_at(point)
    result(count_seals() == 1 and reward_node() == null and no_loose_seals(),
        "tentar pegar de novo depois de recarregar não cria item nem recompensa")
    result(await same_basin(), "reabrir preserva a amostra inteira de 315 voxels e 62 fontes")
    claim_cycle_seen = true


func finish_tide() -> void:
    release_lake_inputs()
    if not claim_cycle_seen and failures == 0:
        result(false, "o teste não completou o cenário de coleta")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("Selo da Maré na cena: ", failures, " falhas")
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    var legacy := "--legacy" in OS.get_cmdline_user_args()
    if not result(await create_reward_world(legacy), "mundo CBT1/v3 descartável de Sobrevivência abriu na galeria"):
        await finish_tide()
        return
    hook_live_scene()
    result(SEAL_ID == Ids.BARAO_SEAL, "o selo usa o identificador estável 392")
    result(int(game.meta.get("version", 0)) == 3 and game.world._chunk_format == 1,
        "manifesto 3 e formato CBT1 padrão, sem perfil experimental")
    settings.auto_jump = true
    if not result(game.world.generator.silent_lakes_layout == 1 and await walk_to_bank(false)
            and await wait_lake_views(game.root_grotto),
            "caminha pelo corredor leste até o Lago real sem voar, com o layout opt-in"):
        await finish_tide()
        return
    before_basin = await stable_basin_sample()
    if not result(before_basin.size() == 315 and count_pool_sources(before_basin) == POOL_SOURCE_COUNT,
            "recolhe referência estável de 315 voxels do lago com suas 62 fontes"):
        await finish_tide()
        return
    baron = game.get("barao_encounter")
    if legacy:
        await legacy_fixture()
    elif await defeat_for_reward():
        await claim_won_reward()
    result(movements_teleported == 0 and not game.player.flying, "rota, luta e coleta sem teleporte nem voo")
    await finish_tide()
