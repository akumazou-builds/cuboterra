extends SceneTree
## Exercita /enchant, ataque de jogador, coleta e reabertura do save real.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")

var game: Node
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    passed += int(ok)
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _wait_world() -> bool:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            game = current_scene
            return true
        await process_frame
    return false


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("Game")
    var id: String = root.get_node("SaveManager").create_world("QA Afiação", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if not manager.start_world(id) or not await _wait_world():
        quit(2)
        return
    game.set_gameplay(false)
    var inventory = game.inventory
    inventory.clear()
    var inter = game.interaction
    inter.set_active_hand(root.get_node("Settings").preferred_hand)
    var active: int = inter.active_slot()
    var sword := Stack.new(Ids.SWORD_IRON, 1, 30)
    var helmet := Stack.new(Ids.ARMOR_FIRST)
    inventory.slots[active] = helmet
    game.chat._command("enchant @s sharpness 4")
    _check(helmet.sharpness == 0, "Afiação não aplica em armadura")
    inventory.slots[active] = sword
    game.chat._command("enchant @s sharpness 6")
    _check(sword.sharpness == 0, "nível 6 não altera espada")
    game.chat._command("enchant @a sharpness 5")
    _check(sword.sharpness == 0, "alvo além de @s não altera espada")

    var point: Vector3 = game.player.global_position + Vector3(0.0, 0.0, -2.1)
    var horse = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, point)
    horse.set_physics_process(false)
    var origin: Vector3 = game.player.global_position + Vector3(0.0, 0.7, 0.0)
    var HP: float = 100.0
    horse.hp = HP
    inter.target = {}
    var hit: bool = inter._try_attack_mob(origin, Vector3.FORWARD)
    var plain_damage: float = HP - horse.hp
    _check(hit and is_equal_approx(plain_damage, ItemDB.attack_damage(sword.id)), "ataque real da espada sem bônus")
    var reply: String = game.chat._command("enchant @s minecraft:sharpness 5")
    _check(sword.sharpness == 5 and sword.durability == 28 and reply.begins_with("Applied Sharpness V"),
        "comando real em inglês aplica Afiação V sem reparar")
    game.chat._command("enchant @s sharpness 3")
    _check(sword.sharpness == 5, "não reduz o nível de Afiação")
    horse.hp = HP
    inter._attack_ready_at[inter.active_hand] = 0
    hit = inter._try_attack_mob(origin, Vector3.FORWARD)
    _check(hit and is_equal_approx(HP - horse.hp, plain_damage + 3.0), "Afiação V acrescenta 3 a um ataque real")
    _check(sword.clone().sharpness == 5, "clone preserva Afiação")
    _check(inventory.unpack_slot([sword.id, 1, 18, 2]).sharpness == 0, "metadados legados não viram Afiação")
    _check(inventory.unpack_slot([helmet.id, 1, 18, 0, "", 5]).sharpness == 0,
        "carregamento ignora Afiação inválida para armadura")
    _check(inventory.unpack_slot([sword.id, 1, 18, 0, "", 2.5]).sharpness == 0,
        "carregamento ignora nível fracionário")

    var before: int = game.drops.get_child_count()
    inter._drop_selected(false)
    var drop = game.drops.get_child(before)
    _check(inventory.slots[active] == null and drop.sharpness == 5, "soltar espada leva Afiação ao item no mundo")
    drop._collect()
    var recovered = inventory.slots[0]
    _check(recovered != null and recovered.id == sword.id and recovered.sharpness == 5 and recovered.durability == 26,
        "coleta recupera Afiação e desgaste")

    var snapshot: Array = inventory.serialize()
    game.call("_leave_to_menu")
    var until := Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene)
            or current_scene.scene_file_path != "res://scenes/main_menu.tscn") and Time.get_ticks_msec() < until:
        await process_frame
    var reopened: bool = (is_instance_valid(current_scene)
        and current_scene.scene_file_path == "res://scenes/main_menu.tscn" and manager.start_world(id))
    if reopened:
        reopened = await _wait_world()
    _check(reopened and game.inventory.serialize() == snapshot and game.inventory.slots[0].sharpness == 5,
        "reabrir o save do disco mantém Afiação e inventário")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25, true, false, true).timeout
    print("SHARPNESS: ", passed, " PASS, ", failed, " FAIL")
    quit(int(failed != 0))
