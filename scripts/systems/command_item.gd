extends RefCounted
## Subconjunto solo de /item: escreve ou copia pilhas para um espaço exato.
## Sem alterações de blocos, componentes de item ou modificadores.

const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const USAGE := "Uso: /item replace entity @s <slot> with <item> [quantidade] | from entity @s <slot>"
const ARMOR_SLOTS := ["armor.head", "armor.chest", "armor.legs", "armor.feet"]


static func apply(game: Node, args: PackedStringArray, resolver: Callable) -> String:
    if args.size() < 7 or args[1] != "replace" or args[2] != "entity" or args[3] != "@s":
        return _tr(USAGE)
    if is_instance_valid(game.inv_ui) and game.inv_ui.visible:
        return _tr("Feche o inventário antes de usar /item.")
    var selected: int = game.interaction.selected
    var destination := _slot_index(args[4], selected)
    if destination < 0:
        return _tr("Espaço desconhecido: %s.") % args[4]
    var inventory = game.inventory
    var result: Stack = null
    match args[5]:
        "with":
            if args.size() > 8:
                return _tr(USAGE)
            var token := args[6].to_lower()
            var clear := token in ["air", "minecraft:air", "cuboterra:air", "0"]
            var id: int = Ids.AIR if clear else int(resolver.call(token))
            if not clear and not ItemDB.is_valid(id):
                return _tr("Item desconhecido: %s.") % args[6]
            var max_count: int = 1 if clear else ItemDB.max_stack(id)
            var count := 1 if args.size() == 7 else _bounded_integer(args[7], 1, max_count)
            if count < 1:
                return _tr("Use uma quantidade de 1 a %d para esse item.") % max_count
            if not clear:
                result = Stack.new(id, count)
        "from":
            if args.size() != 9 or args[6] != "entity" or args[7] != "@s":
                return _tr(USAGE)
            var source := _slot_index(args[8], selected)
            if source < 0:
                return _tr("Espaço desconhecido: %s.") % args[8]
            if source == destination:
                return _tr("Escolha espaços diferentes para origem e destino.")
            var current = inventory.get_stack(source)
            if current == null:
                return _tr("O espaço de origem está vazio.")
            result = current.clone()
        _:
            return _tr(USAGE)

    if result != null and not inventory.accepts_slot(destination, result.id):
        return _tr("Esse item não cabe neste espaço.")
    inventory.slots[destination] = result
    inventory.changed.emit()
    if result == null:
        return _tr("Espaço esvaziado: %s.") % args[4]
    return _tr("Espaço %s preenchido com %d × %s.") % [args[4], result.count, ItemDB.item_name(result.id)]


static func _slot_index(raw: String, selected: int) -> int:
    var name := raw.to_lower()
    if name == "weapon.mainhand":
        return selected if selected >= 0 and selected < Inventory.HOTBAR else -1
    if name == "weapon.offhand":
        return Inventory.OFF_HAND
    var armor := ARMOR_SLOTS.find(name)
    if armor >= 0:
        return Inventory.ARMOR_START + armor
    if name.begins_with("hotbar."):
        return _bounded_integer(name.trim_prefix("hotbar."), 0, Inventory.HOTBAR - 1)
    if name.begins_with("inventory."):
        var index := _bounded_integer(name.trim_prefix("inventory."), 0, Inventory.SIZE - Inventory.HOTBAR - 1)
        return Inventory.HOTBAR + index if index >= 0 else -1
    return -1


static func _bounded_integer(token: String, minimum: int, maximum: int) -> int:
    if token.is_empty() or token.length() > 3 or not token.is_valid_int():
        return -1
    var n := int(token)
    return n if n >= minimum and n <= maximum else -1


static func _tr(message: String) -> String:
    return String(TranslationServer.translate(message))
