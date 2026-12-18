extends SceneTree

const CommandItem = preload("res://scripts/systems/command_item.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var game: Node
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    passed += int(ok)
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _item(text: String) -> String:
    return game.chat._command("item " + text)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var manager := root.get_node("Game")
    var id: String = root.get_node("SaveManager").create_world("QA comando item", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not manager.start_world(id) or not await _wait_world():
        quit(2)
        return
    var inv = game.inventory
    inv.clear()
    game.interaction.select(3)
    game.interaction.set_active_hand(1)
    var msg := _item("replace entity @s weapon.mainhand with minecraft:apple 4")
    _check(inv.slots[3] != null and inv.slots[3].id == Ids.APPLE and inv.slots[3].count == 4
        and inv.slots[inv.OFF_HAND] == null and msg.begins_with("Slot weapon.mainhand now holds"),
        "mainhand escreve no slot selecionado mesmo com a outra mão ativa")
    _item("replace entity @s weapon.offhand with minecraft:shield")
    _check(inv.slots[inv.OFF_HAND] != null and inv.slots[inv.OFF_HAND].id == Ids.SHIELD,
        "offhand escreve no espaço da segunda mão")
    _item("replace entity @s hotbar.8 with minecraft:stone 2")
    _item("replace entity @s inventory.26 with minecraft:stone")
    _check(inv.slots[8] != null and inv.slots[35] != null and inv.slots[8].count == 2 and inv.slots[35].count == 1,
        "últimos índices de mochila e barra são válidos")

    var helmet := Ids.ARMOR_FIRST
    _item("replace entity @s armor.head with %d" % helmet)
    _check(inv.slots[inv.ARMOR_START] != null and inv.slots[inv.ARMOR_START].id == helmet and
        inv.slots[inv.ARMOR_START].durability == ItemDB.max_durability(helmet), "armadura compatível e durabilidade real")
    var props := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
    props.fill(Color.CORNFLOWER_BLUE)
    var art := Marshalls.raw_to_base64(props.get_data().compress(FileAccess.COMPRESSION_DEFLATE))
    inv.slots[inv.OFF_HAND] = Stack.new(Ids.SHIELD, 1, 21, 0, art)
    _item("replace entity @s inventory.0 from entity @s weapon.offhand")
    _check(inv.slots[9] != null and inv.slots[inv.OFF_HAND] != null and inv.slots[9] != inv.slots[inv.OFF_HAND]
        and inv.slots[9].art == art and inv.slots[9].durability == 21,
        "cópia de escudo preserva brasão e desgaste sem compartilhar instância")
    inv.slots[inv.ARMOR_START].protection = 3
    _item("replace entity @s inventory.1 from entity @s armor.head")
    _check(inv.slots[10] != null and inv.slots[10].protection == 3, "cópia mantém Proteção")
    _item("replace entity @s hotbar.8 with minecraft:air")
    _check(inv.slots[8] == null and inv.slots[35] != null, "air esvazia só o espaço escolhido")

    var snapshot: Array = inv.serialize()
    for bad in [
        "replace entity @s armor.head with apple",
        "replace entity @s armor.feet with %d" % helmet,
        "replace entity @s hotbar.9 with apple",
        "replace entity @s inventory.-1 with apple",
        "replace entity @s inventory.27 with apple",
        "replace entity @s hotbar.0 with apple 999",
        "replace entity @s hotbar.0 with apple 0",
        "replace entity @s hotbar.0 with air 2",
        "replace entity @s hotbar.0 with iron_sword 2",
        "replace entity @s hotbar.0 with unregistered",
        "replace entity @s hotbar.0 with apple[custom_data={}]",
        "replace entity @a hotbar.0 with apple",
        "replace block 0 12 0 container.0 with apple",
        "replace entity @s hotbar.3 from entity @s weapon.mainhand",
        "replace entity @s hotbar.3 from entity @s hotbar.0",
        "replace entity @s hotbar.3 from entity @s inventory.1 cuboterra:modifier",
    ]:
        _item(bad)
        _check(inv.serialize() == snapshot, "rejeita sem mudar pilhas: " + bad)
    game._on_open_ui(game.inv_ui.MODE_INVENTORY, Vector3i.ZERO)
    _item("replace entity @s hotbar.0 with apple")
    _check(game.inv_ui.visible and inv.serialize() == snapshot, "não disputa com inventário aberto")
    game.inv_ui.close()

    game.call("_leave_to_menu")
    var stop := Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene)
            or current_scene.scene_file_path != "res://scenes/main_menu.tscn") and Time.get_ticks_msec() < stop:
        await process_frame
    var reopened: bool = (is_instance_valid(current_scene)
        and current_scene.scene_file_path == "res://scenes/main_menu.tscn" and manager.start_world(id))
    if reopened:
        reopened = await _wait_world()
    _check(reopened and game.inventory.serialize() == snapshot, "o mesmo save reabre com arranjo e metadados mantidos")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25, true, false, true).timeout
    print("COMMAND ITEM: ", passed, " PASS, ", failed, " FAIL")
    quit(int(failed != 0))


func _wait_world() -> bool:
    var stop := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < stop:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            game = current_scene
            return true
        await process_frame
    return false
