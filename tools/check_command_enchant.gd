extends SceneTree
## Exercita /enchant e a redução real de dano em um mundo descartável.
const Enchant = preload("res://scripts/systems/command_enchant.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")

var game: Node
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _enchant(text: String) -> String:
    return Enchant.apply(game, text.split(" ", false))


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var managers := root.get_node("Game")
    var key: String = root.get_node("SaveManager").create_world("QA comando enchant", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if not managers.start_world(key):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 30000
    while (not is_instance_valid(current_scene) or not current_scene.get("started")) and Time.get_ticks_msec() < until:
        await process_frame
    if not is_instance_valid(current_scene) or not current_scene.get("started"):
        quit(2)
        return
    game = current_scene
    game.set_gameplay(false)
    var inventory = game.inventory
    inventory.clear()
    var active: int = game.interaction.active_slot()
    var off: int = inventory.OFF_HAND
    var equip: int = inventory.ARMOR_START
    var helmet_id := Ids.ARMOR_FIRST + 3 * Ids.ARMOR_PIECES
    var helmet := Stack.new(helmet_id, 1, 25)
    var sword := Stack.new(Ids.SWORD_IRON)
    _enchant("enchant @s protection 4")
    _check(inventory.get_stack(active) == null, "mão vazia permanece vazia")
    inventory.slots[active] = sword
    _enchant("enchant @s protection 4")
    _check(sword.protection == 0, "não aplica Proteção a uma espada")
    var broken := Stack.new(helmet_id, 1, 0)
    inventory.slots[active] = broken
    _enchant("enchant @s protection 4")
    _check(broken.protection == 0, "não aplica Proteção a armadura quebrada")
    inventory.slots[active] = helmet
    for bad in ["enchant @s protection 0", "enchant @s protection 5", "enchant @s protection 1.2",
            "enchant @a protection 4", "enchant @s unbreaking 3", "enchant @s protection 4 extra"]:
        var before: Array = inventory.serialize()
        _enchant(bad)
        _check(inventory.serialize() == before, "entrada inválida não altera inventário: " + bad)
    var initial_readout := _enchant("enchant protection")
    _check(helmet.protection == 1 and not initial_readout.is_empty(), "sintaxe com alvo implícito aplica Proteção I")
    _enchant("enchant @s minecraft:protection 4")
    _check(helmet.protection == 4 and helmet.durability == 25 and helmet.id == helmet_id,
        "sintaxe Java aplica IV sem reparar, trocar ou duplicar a peça")
    _enchant("enchant @s protection 3")
    _check(helmet.protection == 4, "não degrada encantamento existente")
    inventory.slots[off] = Stack.new(helmet_id)
    game.interaction.set_active_hand(1)
    _enchant("enchant @s cuboterra:protection 2")
    _check(inventory.slots[off].protection == 2 and helmet.protection == 4, "usa só a mão ativa")
    game.interaction.set_active_hand(0)

    inventory.slots[active] = null
    inventory.slots[equip] = Stack.new(helmet_id)
    game.stats.reset()
    game.player.take_damage(10.0)
    var base_hp: float = game.stats.health
    inventory.slots[equip] = helmet
    game.stats.reset()
    game.player.take_damage(10.0)
    _check(is_equal_approx(game.stats.health - base_hp, 10.0 * 0.015 * 4.0 * ItemDB.enchantability(helmet_id)),
        "dano real demonstra redução extra da Proteção IV")
    var serialized: Array = inventory.serialize()
    inventory.clear()
    inventory.deserialize(serialized)
    _check(inventory.slots[equip].id == helmet_id and inventory.slots[equip].protection == 4
        and inventory.slots[equip].durability == helmet.durability, "serialização existente conserva o encantamento")

    var ordinary := Stack.new(helmet_id)
    var recipe: Array = [ordinary, null, Stack.new(Ids.ENCHANT_PROTECTION_BOOK), null]
    var enchanted = Craft.take_grid(recipe, 2, null)
    _check(enchanted != null and enchanted.protection == 1, "os livros continuam válidos na bancada")
    # Reabrir pelo fluxo normal, sem depender apenas de ida e volta em memória.
    game.call("_leave_to_menu")
    var until_menu := Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene)
            or current_scene.scene_file_path != "res://scenes/main_menu.tscn") and Time.get_ticks_msec() < until_menu:
        await process_frame
    var reopened: bool = (is_instance_valid(current_scene)
        and current_scene.scene_file_path == "res://scenes/main_menu.tscn" and managers.start_world(key))
    if reopened:
        var until_world := Time.get_ticks_msec() + 30000
        while (not is_instance_valid(current_scene) or not current_scene.get("started")) and Time.get_ticks_msec() < until_world:
            await process_frame
        reopened = is_instance_valid(current_scene) and current_scene.get("started") == true
    _check(reopened and current_scene.inventory.serialize() == serialized,
        "mesmo mundo reabre do disco com a armadura encantada")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25, true, false, true).timeout
    print("COMMAND_ENCHANT failures=", failed)
    quit(int(failed != 0))
