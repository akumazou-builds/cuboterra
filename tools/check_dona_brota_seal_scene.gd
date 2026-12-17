extends "res://tools/check_dona_brota_scene.gd"
## Playtest do Selo da Raiz Desperta com o mundo padrão Sob./Pacífico.
## A mochila de QA recebe espada, armadura e pedras antes da luta. Nenhum
## teleporte, alteração de HP ou vitória artificial no ensaio principal.
## Um ensaio separado (-- --legacy) usa o formato de vitória v3 anterior.
const SealReward = preload("res://scripts/core/dona_brota_reward.gd")
const InventoryType = preload("res://scripts/player/inventory.gd")
const SEAL_ID := 390
const FREE_SLOT := 1
const REGION_KEY := "-2,3"

var seal_teleports := 0
var intended_pedestal := Vector3.INF


func create_reward_world(legacy: bool) -> bool:
    var saves = root.get_node("SaveManager")
    world_id = saves.create_world("Dona Brota Selo QA" if not legacy else "Dona Brota Vitória Antiga QA",
        SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var p := feet(APPROACH[0])
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    if legacy:
        meta["dona_brota"] = {REGION_KEY: true}
    return saves.save_meta(world_id, meta) and await open_scene()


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
    return SealReward.is_pending(game.meta, REGION)


func claimed() -> bool:
    return typeof(game.meta.get("dona_brota_seal")) == TYPE_BOOL and game.meta.get("dona_brota_seal") == true


func reward_node() -> Node3D:
    if not is_instance_valid(encounter):
        return null
    var marker: Node3D = encounter.reward_pedestal
    return marker if is_instance_valid(marker) and not marker.is_queued_for_deletion() else null


func wait_reward() -> bool:
    encounter = game.get("dona_brota_encounter")
    for i in 150:
        var actor := active_boss()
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


func on_seal_teleport(_p: Vector3) -> void:
    seal_teleports += 1


func hook_live_scene() -> void:
    game.player.teleported.connect(on_seal_teleport)
    game.player.hurt.connect(on_player_hurt)


func full_kit() -> void:
    equip_kit()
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
    await press("slot_2")
    if game.interaction.selected != FREE_SLOT or game.inventory.slots[FREE_SLOT] == null:
        print("SELO entrada da hotbar selecionou ", game.interaction.selected)
        return false
    var p: Vector3 = game.player.eye_position()
    var away := Vector3(p.x - point.x, 0.0, p.z - point.z).normalized()
    look_at_point(p + away * 8.0)
    await press("drop_item")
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
    var cell := Vector3i(stand_position.floor())
    var feet_lane := feet(cell + Vector3i(2, 0, -2))
    if not await visit(feet_lane, 0.20):
        return false
    var eye: Vector3 = game.player.eye_position()
    var want := reward_aim()
    var direction := eye.direction_to(want)
    var hit: Dictionary = game.world.raycast(eye, direction, game.interaction.REACH)
    return eye.distance_to(want) < game.interaction.REACH \
        and float(hit.get("dist", INF)) >= eye.distance_to(want) - 0.12 \
        and game.player.body.on_floor and not game.player.flying


func defeat_for_reward() -> bool:
    if not result(await ready_arena() and game.root_grotto.theme == &"roots",
            "Gruta natural habilita a arena, sem recompensa antes de vencer"):
        return false
    var arena: Dictionary = encounter.arena
    if not result(await move_to_focal_lane(arena), "chega ao foco de invocação pelo corredor e piso reais"):
        return false
    if not result(active_boss() == null and reward_node() == null and not pending(),
            "esperar na Gruta não invoca Dona Brota nem cria pedestal do selo"):
        return false
    full_kit()
    if not result(not game.inventory.can_add(SEAL_ID, 1) and count_seals() == 0,
            "mochila de QA realmente lotada antes do combate, com a espada equipada"):
        return false
    var focus := Vector3(arena.pedestal) + Vector3(0.5, 0.10, 0.5)
    intended_pedestal = focus
    await use_at(focus)
    var actor := active_boss()
    if not result(is_instance_valid(actor), "mira e clique direito invocam uma Dona Brota"):
        return false
    if actor.attack_point.is_finite():
        telegraph_point = actor.attack_point
        telegraph_radius = actor.ERUPTION_RADIUS
    actor.telegraph.connect(on_telegraph)
    actor.eruption_at.connect(on_eruption)
    if not result(await fight(actor, arena), "derrota Dona Brota com ataques e esquivas reais em Sobrevivência"):
        return false
    await process_frame
    return result(pending() and not claimed() and count_seals() == 0 and no_loose_seals(),
        "a vitória cria direito ao selo pendente, sem entrega automática ou drop")


func legacy_fixture() -> void:
    if not result(await wait_reward(), "save v3 de vitória booleana antiga oferece o selo e não recria a chefe"):
        return
    result(game.root_grotto.theme == &"roots" and not is_instance_valid(encounter.marker),
        "gruta antiga mantém decoração e sem foco de invocação")
    if not result(await walk_to_reward(), "pedestal de vitória antiga alcançável a pé pela mira real"):
        return
    var point := reward_aim()
    await use_at(point)
    await process_frame
    result(count_seals() == 1 and claimed() and reward_node() == null, "vitória antiga também concede exatamente um selo")
    var saves = root.get_node("SaveManager")
    var meta: Dictionary = saves.load_meta(world_id)
    result(meta.get("dona_brota", {}).get(REGION_KEY, false) == true
        and meta.get("dona_brota_seal", false) == true and saved_count(meta) == 1,
        "save antigo preserva flag de vitória, soma coleta e guarda o selo no inventário")


func claim_won_reward() -> void:
    if not result(await wait_reward() and await walk_to_reward(), "vitória monta pedestal alcançável no lugar do foco"):
        return
    result(intended_pedestal.is_finite() and planar(reward_position(), intended_pedestal) < 0.10
        and absf(reward_position().y - intended_pedestal.y) < 0.50,
        "sem edição no salão, o selo usa o local real do foco vencido")
    var point := reward_aim()
    var pedestal_id := reward_node().get_instance_id()
    await use_at(point)
    await ticks(5)
    if not result(pending() and not claimed() and count_seals() == 0 and no_loose_seals()
            and not game.inventory.can_add(SEAL_ID, 1) and is_instance_valid(reward_node())
            and reward_node().get_instance_id() == pedestal_id
            and hud_contains("Mochila cheia. O selo continua no pedestal."),
            "clique correto com mochila cheia avisa, não gasta a coleta nem cria selo solto"):
        return
    var saves = root.get_node("SaveManager")
    var meta: Dictionary = saves.load_meta(world_id)
    result(SealReward.is_pending(meta, REGION) and saved_count(meta) == 0,
        "no disco, vitória persistida e recompensa ainda pendente após tentativa cheia")
    var same_pos: Vector3 = game.player.global_position
    if not result(await reopen_scene(), "sai e reabre normalmente o mesmo save ainda pendente"):
        return
    hook_live_scene()
    if not result(await wait_reward() and game.world_id == world_id and game.player.global_position.distance_to(same_pos) < 0.50
            and not game.inventory.can_add(SEAL_ID, 1) and count_seals() == 0
            and not is_instance_valid(encounter.marker) and not is_instance_valid(game.mobs.encounter_actor),
            "save reaberto conserva posição, mochila cheia, selo pendente e nenhum respawn"):
        return
    point = reward_aim()
    if not result(await free_slot_by_input(point), "tecla 2 e Q soltam a pedra unitária e liberam um único espaço"):
        return
    # A mira está voltada ao lado oposto desde Q. Prova o teste de foco tendo
    # espaço livre; um RMB qualquer não pode gastar uma recompensa remota.
    await press("use")
    if not result(count_seals() == 0 and pending() and not claimed() and is_instance_valid(reward_node())
            and one_empty_slot(),
            "RMB longe da mira do pedestal não coleta, mesmo com espaço livre"):
        return
    await use_at(point)
    await process_frame
    if not result(count_seals() == 1 and claimed() and not pending() and reward_node() == null and no_loose_seals()
            and hud_contains("Selo da Raiz Desperta recebido."),
            "na mira correta o pedestal entrega exatamente um selo e é removido"):
        return
    await use_at(point)
    await ticks(6)
    result(count_seals() == 1 and claimed() and reward_node() == null,
        "RMB repetido na posição antiga não duplica o selo")
    meta = saves.load_meta(world_id)
    result(meta.get("dona_brota", {}).get(REGION_KEY, false) == true
            and meta.get("dona_brota_seal", false) == true and saved_count(meta) == 1,
        "grava vitória, coleta única e selo no inventário antes de outro reload")
    if not result(await reopen_scene(), "reabre o save com o selo já coletado"):
        return
    encounter = game.get("dona_brota_encounter")
    await ticks(30)
    result(count_seals() == 1 and claimed() and not pending() and reward_node() == null
            and not is_instance_valid(encounter.marker) and active_boss() == null,
        "reabertura mantém um selo, sem renderizar outro pedestal ou reinvocar Dona Brota")
    await use_at(point)
    result(count_seals() == 1 and reward_node() == null and no_loose_seals(),
        "tentar pegar de novo depois de recarregar não cria item nem recompensa")


func finish() -> void:
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("Selo da Raiz Desperta na cena: ", failures, " falhas")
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
        await finish()
        return
    hook_live_scene()
    result(SEAL_ID == Ids.BROTA_SEAL, "o selo usa o identificador estável 390")
    result(int(game.meta.get("version", 0)) == 3 and game.world._chunk_format == 1,
        "manifesto 3 e formato CBT1 padrão, sem perfil experimental")
    if not result(await visit(feet(APPROACH[1]), 0.28) and await walk_grotto(),
            "caminha até a Gruta natural pelo corredor sem voar"):
        await finish()
        return
    encounter = game.get("dona_brota_encounter")
    if legacy:
        await legacy_fixture()
    elif await defeat_for_reward():
        await claim_won_reward()
    result(seal_teleports == 0 and not game.player.flying, "rota, luta e coleta sem teleporte nem voo")
    await finish()
