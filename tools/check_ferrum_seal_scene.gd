extends "res://tools/check_ferrum_scene.gd"
## Mundo de teste no corredor natural, Sobrevivência/Pacífico, mochila de QA
## preenchida antes da luta. -- --legacy verifica um manifesto v3 pré-Lagos
## sintético com a vitória antiga e sem flag de coleta.
const FerrumReward = preload("res://scripts/core/ferrum_reward.gd")
const SealBag = preload("res://scripts/player/inventory.gd")
const MAGNETITE := 393
const FREE_SLOT := 1
const SUCCESS_TEXT := "Selo da Magnetita recebido."

var initial_terrain := PackedByteArray()
var original_altar := Vector3.INF
var claim_cycle_seen := false
var opened_pending := false
var opened_collected := false


func new_reward_world(legacy: bool) -> bool:
    var saves = root.get_node("SaveManager")
    world_id = saves.create_world("Magnetita QA" if not legacy else "Magnetita Vitória Antiga QA",
        SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var spawn := feet(Rust.RUST_ROUTE.front())
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    if legacy:
        meta["ferrum"] = {"-2,4": true}
        meta.erase("silent_lakes_layout")
        meta.erase("ferrum_seal")
    return saves.save_meta(world_id, meta) and await open_scene()


func attach_reward_scene() -> void:
    encounter = game.get("ferrum_encounter")
    game.player.teleported.connect(on_ferrum_teleport)
    game.player.hurt.connect(on_player_hurt)


func stamp(meta: Dictionary) -> bool:
    return typeof(meta.get("ferrum_seal")) == TYPE_BOOL and meta.get("ferrum_seal") == true


func won(meta: Dictionary) -> bool:
    return FerrumProgress.is_defeated(meta, FERRUM_REGION)


func pending_reward() -> bool:
    return FerrumReward.is_pending(game.meta, FERRUM_REGION)


func amount_seals() -> int:
    return game.inventory.count_of(MAGNETITE)


func no_loose_seals() -> bool:
    for child: Node in game.drops.get_children():
        if not child.is_queued_for_deletion() and child.get("item_id") == MAGNETITE:
            return false
    return true


func hud_has(text: String) -> bool:
    for child: Node in game.hud._msg_box.get_children():
        if child is Label and text in child.text and not child.is_queued_for_deletion():
            return true
    return false


func reward_node() -> Node3D:
    if not is_instance_valid(encounter):
        return null
    var target = encounter.get("reward_pedestal")
    return target if is_instance_valid(target) and not target.is_queued_for_deletion() else null


func aim_reward() -> Vector3:
    var node := reward_node()
    return node.global_position + Vector3.UP * 0.24 if is_instance_valid(node) else Vector3.INF


func in_gallery() -> bool:
    return game.root_grotto.theme == &"rust" and game.root_grotto.region == FERRUM_REGION         and not game.root_grotto.views.is_empty()


func wait_gallery() -> bool:
    for i in 360:
        if in_gallery():
            return true
        await physics_frame
    return false


func wait_reward_node() -> bool:
    for i in 255:
        var actor := active_boss()
        var harmless: bool = actor == null or (actor.hp <= 0 and not actor.is_physics_processing())
        if in_gallery() and pending_reward() and is_instance_valid(reward_node()) and harmless                 and not is_instance_valid(game.mobs.encounter_actor):
            return true
        await physics_frame
    return false


func saved_seal_amount(meta: Dictionary) -> int:
    var serialized: Variant = meta.get("player")
    if not serialized is Dictionary or not serialized.get("inventory") is Array:
        return -1
    var bag := SealBag.new()
    bag.deserialize(serialized.inventory)
    return bag.count_of(MAGNETITE)


func standard_layout(meta: Dictionary, legacy: bool) -> bool:
    var matching_lakes := (not meta.has("silent_lakes_layout")) if legacy else int(meta.get("silent_lakes_layout", 0)) == 1
    return int(meta.get("version", 0)) == 3 and int(meta.get("cave_layout", 0)) == 2         and int(meta.get("chunk_format", 1)) == 1 and game.world._chunk_format == 1 and matching_lakes         and game.world.generator.silent_lakes_layout == (0 if legacy else 1)


func kit_full() -> void:
    equip_kit()
    for i in range(1, game.inventory.SIZE):
        # Slot 2 empilha uma pedra só, para Q liberar exatamente um espaço.
        game.inventory.slots[i] = Stack.new(Ids.COBBLE, 1 if i == FREE_SLOT else 64)
    game.inventory.changed.emit()


func has_one_slot() -> bool:
    var empty := 0
    for i in game.inventory.SIZE:
        empty += int(game.inventory.slots[i] == null)
    return empty == 1 and game.inventory.slots[FREE_SLOT] == null and game.inventory.can_add(MAGNETITE, 1)


func free_slot_input(target: Vector3) -> bool:
    await press("slot_2")
    if game.interaction.selected != FREE_SLOT or game.inventory.slots[FREE_SLOT] == null:
        return false
    var eye: Vector3 = game.player.eye_position()
    var away := Vector3(eye.x - target.x, 0, eye.z - target.z).normalized()
    if away.is_zero_approx():
        away = Vector3.LEFT
    look_at_point(eye + away * 5)
    await press("drop_item")
    return has_one_slot()


func at_reward_approach() -> bool:
    var node := reward_node()
    if not is_instance_valid(node):
        return false
    var cell := Vector3i(node.global_position.floor())
    # No ensaio sem edição o selo usa o ponto do antigo altar. Caminhar de
    # volta pelo mesmo chão plano evita que a linha de mira passe por rocha.
    var path: Array[Vector3i] = []
    var p: Vector3 = game.player.global_position
    if p.z > 572.2:
        path.append(Vector3i(floori(p.x), cell.y, 572))
        path.append(Vector3i(cell.x, cell.y, 572))
    elif p.z <= 569.4:
        path.append_array([Vector3i(-195,9,569), Vector3i(-195,9,570)])
    path.append(cell + Vector3i(0, 0, -1))
    if not await walk_ferrum(path):
        return false
    var point := aim_reward()
    var eye: Vector3 = game.player.eye_position()
    var ray: Dictionary = game.world.raycast(eye, eye.direction_to(point), game.interaction.REACH)
    return eye.distance_to(point) < game.interaction.REACH         and float(ray.get("dist", INF)) >= eye.distance_to(point) - 0.12


func reopen_reward() -> bool:
    if not await reopen_scene():
        return false
    attach_reward_scene()
    return await wait_gallery()


func fight_for_magnetite() -> bool:
    if not result(await wait_ferrum() and not pending_reward() and reward_node() == null             and active_boss() == null and not won(game.meta),
            "antes da luta há apenas o altar opcional, sem recompensa e sem Ferrúm invocado"):
        return false
    kit_full()
    if not result(not game.inventory.can_add(MAGNETITE, 1) and amount_seals() == 0             and game.inventory.slots[0].id == Ids.SWORD_IRON,
            "mochila de teste cheia antes da luta; espada de ferro ainda equipada"):
        return false
    if not result(await walk_ferrum(TO_ALTAR_APPROACH) and await walk_ferrum([INSIDE_EDGE, FIRST_PLATE]),
            "chega ao altar e ao piso do duelo a pé, sem alterar blocos"):
        return false
    original_altar = encounter.pedestal.global_position
    encounter.child_entered_tree.connect(track_ferrum_on_entry)
    await use_at(original_altar + Vector3.UP * 0.26)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and count_ferrum() == 1 and reward_node() == null, "clique direito invoca Ferrúm, não entrega selo"):
        return false
    if not await positive_cycle(actor) or not await dodge_and_strike(actor):
        return false
    if not result(await finish_ferrum_fight(actor) and max_hit > 0.0,
            "Ferrúm derrotado por ataques normais de sobrevivência; sem ajustar estado ou vida"):
        return false
    await process_frame
    return result(won(game.meta) and pending_reward() and not stamp(game.meta) and amount_seals() == 0         and no_loose_seals() and arena_terrain() == initial_terrain,
        "vitória deixa selo pendente, sem entrega automática; os 405 voxels da arena intactos")


func check_legacy_reward() -> void:
    if not result(await wait_reward_node() and not is_instance_valid(encounter.pedestal) and active_boss() == null,
            "vitória antiga booleana em v3 pré-Lagos oferece a recompensa sem recriar o chefe"):
        return
    if not result(await at_reward_approach(), "alcança o pedestal do save antigo a pé e pela linha de mira"):
        return
    var point := aim_reward()
    await use_at(point)
    await process_frame
    if not result(amount_seals() == 1 and stamp(game.meta) and not pending_reward() and reward_node() == null             and no_loose_seals() and hud_has(SUCCESS_TEXT),
            "save antigo também ganha um único Selo da Magnetita, só com botão direito mirado"):
        return
    var meta: Dictionary = root.get_node("SaveManager").load_meta(world_id)
    result(won(meta) and stamp(meta) and saved_seal_amount(meta) == 1 and standard_layout(meta, true),
        "persistência antiga mantém vitória, inventário e ausência da opção de Lagos, sem migrar CBT1/v3")
    if not result(await reopen_reward(), "save antigo reabre após a coleta, sem conversão"):
        return
    opened_collected = true
    await use_at(point)
    result(won(game.meta) and stamp(game.meta) and amount_seals() == 1 and reward_node() == null         and active_boss() == null and arena_terrain() == initial_terrain and standard_layout(game.meta, true),
        "reabrir v3 antigo mantém selo único, terreno e sem ressurgir chefe ou recompensa")
    claim_cycle_seen = true


func check_fresh_reward() -> void:
    if not result(await wait_reward_node() and await at_reward_approach(), "pedestal de recompensa alcançável a pé e pela mira"):
        return
    var point := aim_reward()
    result(planar(point, original_altar) < 1.1 and absf(point.y - original_altar.y) < 0.65,
        "sem edição na arena, o selo aparece junto ao ponto original de desafio")
    var identity := reward_node().get_instance_id()
    await use_at(point)
    if not result(hud_has("Mochila cheia. O selo continua no pedestal.") and pending_reward()             and not stamp(game.meta) and amount_seals() == 0 and no_loose_seals()             and not game.inventory.can_add(MAGNETITE, 1) and is_instance_valid(reward_node())             and reward_node().get_instance_id() == identity,
            "clique válido com mochila cheia avisa, mas não remove o pedestal nem entrega ou solta selo"):
        return
    var saves := root.get_node("SaveManager")
    var meta: Dictionary = saves.load_meta(world_id)
    result(won(meta) and FerrumReward.is_pending(meta, FERRUM_REGION) and not stamp(meta) and saved_seal_amount(meta) == 0,
        "vitória e selo pendente gravados; nenhuma coleta foi consumida na tentativa cheia")
    var saved_position: Vector3 = game.player.global_position
    if not result(await reopen_reward() and await wait_reward_node() and game.world_id == world_id,
            "reabre o mesmo mundo após a tentativa cheia e recupera o pedestal pendente"):
        return
    opened_pending = true
    if not result(game.player.global_position.distance_to(saved_position) < 0.52             and not game.inventory.can_add(MAGNETITE, 1) and amount_seals() == 0             and active_boss() == null and not is_instance_valid(encounter.pedestal) and arena_terrain() == initial_terrain,
            "reabrir ainda pendente guarda mochila cheia e posição, sem respawn ou mudança no terreno"):
        return
    point = aim_reward()
    if not result(await free_slot_input(point), "tecla 2 e Q abrem exatamente um espaço ao soltar uma pedra"):
        return
    await press("use")
    if not result(amount_seals() == 0 and pending_reward() and not stamp(game.meta) and has_one_slot()             and is_instance_valid(reward_node()), "botão direito sem mirar não coleta, mesmo com espaço disponível"):
        return
    await use_at(point)
    await process_frame
    if not result(amount_seals() == 1 and stamp(game.meta) and not pending_reward() and reward_node() == null             and no_loose_seals() and hud_has(SUCCESS_TEXT), "mirar no pedestal coleta um único selo e o retira"):
        return
    await use_at(point)
    result(amount_seals() == 1 and reward_node() == null and no_loose_seals(), "cliques repetidos no mesmo ponto não duplicam o item")
    meta = saves.load_meta(world_id)
    result(won(meta) and stamp(meta) and saved_seal_amount(meta) == 1 and standard_layout(meta, false),
        "save grava a vitória, a coleta, o selo no inventário e o mesmo layout CBT1/v3")
    if not result(await reopen_reward(), "reabre o mesmo mundo após a coleta"):
        return
    opened_collected = true
    await use_at(point)
    result(amount_seals() == 1 and stamp(game.meta) and reward_node() == null and no_loose_seals()         and active_boss() == null and not is_instance_valid(encounter.pedestal) and not pending_reward(),
        "depois de recarregar, não há duplicação, outro pedestal ou Ferrúm reinvocado")
    result(arena_terrain() == initial_terrain and standard_layout(game.meta, false),
        "os 405 voxels da arena e flags de layout continuam iguais")
    claim_cycle_seen = true


func run_magnetite(legacy: bool) -> void:
    if not result(await new_reward_world(legacy), "mundo descartável Sobrevivência/Pacífico abre na galeria natural"):
        return
    attach_reward_scene()
    if not result(MAGNETITE == Ids.FERRUM_SEAL and standard_layout(game.meta, legacy),
            "ID estável 393, save v3/CBT1 e opção de Lagos coerente com a idade do mundo"):
        return
    if not result(await walk_ferrum(Rust.RUST_ROUTE, 1) and await wait_gallery(),
            "entra nas Galerias Ferruginosas por controles normais, sem voo ou teleporte"):
        return
    await ticks(28)
    initial_terrain = arena_terrain()
    if not result(initial_terrain.size() == 405, "amostra do chão, apoios e altura da arena contém 405 voxels"):
        return
    if legacy:
        await check_legacy_reward()
    elif await fight_for_magnetite():
        await check_fresh_reward()
    result(teleports == 0 and not game.player.flying, "não houve teleporte ou voo nem na luta nem na coleta")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    var legacy := "--legacy" in OS.get_cmdline_user_args()
    await run_magnetite(legacy)
    stop_motion()
    result(claim_cycle_seen and opened_collected and (legacy or opened_pending),
        "o cenário percorreu toda a coleta e as reaberturas obrigatórias")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Selo da Magnetita na cena: ", failures, " falhas; antigo=", legacy)
    quit(int(failures != 0))
