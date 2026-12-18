extends RefCounted
## Encantamentos aplicáveis por comando no mundo solo.
## A Proteção usa o mesmo atributo das armaduras encantadas na bancada.

const ItemDB = preload("res://scripts/systems/item_database.gd")
const USAGE := "Uso: /enchant [@s] protection [1–4]"
const LEVELS := ["1", "2", "3", "4"]


static func apply(game: Node, args: PackedStringArray) -> String:
    var enchant_index := 1
    if args.size() > 1 and args[1].begins_with("@"):
        if args[1] != "@s":
            return _tr("Somente @s (você) é aceito neste mundo pelo comando /enchant.")
        enchant_index = 2
    if args.size() < enchant_index + 1 or args.size() > enchant_index + 2:
        return _tr(USAGE)
    var enchantment := args[enchant_index].to_lower()
    if enchantment not in ["protection", "minecraft:protection", "cuboterra:protection", "proteção", "protecao"]:
        return _tr("Encantamento indisponível. Tente protection.")
    var level := 1
    if args.size() == enchant_index + 2:
        if args[enchant_index + 1] not in LEVELS:
            return _tr("O nível de Proteção deve estar entre 1 e 4.")
        level = int(args[enchant_index + 1])

    var stack = game.inventory.get_stack(game.interaction.active_slot())
    if (stack == null or ItemDB.armor_piece(stack.id) < 0 or stack.count != 1
            or stack.durability <= 0 or stack.durability > ItemDB.max_durability(stack.id)):
        return _tr("Segure uma peça de armadura utilizável na mão ativa.")
    if stack.protection >= level:
        return _tr("Esta armadura já tem Proteção de nível igual ou superior.")
    stack.protection = level
    game.inventory.changed.emit()
    return _tr("Proteção %s aplicada: %s.") % [["I", "II", "III", "IV"][level - 1], ItemDB.item_name(stack.id)]


static func _tr(message: String) -> String:
    return String(TranslationServer.translate(message))
