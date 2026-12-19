extends RefCounted
## Encantamentos aplicáveis por comando no mundo solo.

const ItemDB = preload("res://scripts/systems/item_database.gd")
const USAGE := "Uso: /enchant [@s] <protection|sharpness|feather_falling> [nível]"
const LEVELS := ["1", "2", "3", "4", "5"]
const ROMAN := ["I", "II", "III", "IV", "V"]


static func apply(game: Node, args: PackedStringArray) -> String:
    var enchant_index := 1
    if args.size() > 1 and args[1].begins_with("@"):
        if args[1] != "@s":
            return _tr("Somente @s (você) é aceito neste mundo pelo comando /enchant.")
        enchant_index = 2
    if args.size() < enchant_index + 1 or args.size() > enchant_index + 2:
        return _tr(USAGE)
    var enchantment := args[enchant_index].to_lower().trim_prefix("minecraft:").trim_prefix("cuboterra:")
    var protection := enchantment in ["protection", "proteção", "protecao"]
    var sharpness := enchantment in ["sharpness", "afiação", "afiacao"]
    var feather := enchantment == "feather_falling"
    if not protection and not sharpness and not feather:
        return _tr("Encantamento indisponível. Tente protection, sharpness ou feather_falling.")
    var level := 1
    if args.size() == enchant_index + 2:
        var rank := LEVELS.find(args[enchant_index + 1])
        if rank < 0 or (not sharpness and rank == 4):
            if feather:
                return _tr("O nível de Peso Pena deve estar entre 1 e 4.")
            return _tr("O nível de Proteção deve estar entre 1 e 4." if protection else "O nível de Afiação deve estar entre 1 e 5.")
        level = rank + 1

    var stack = game.inventory.get_stack(game.interaction.active_slot())
    var usable: bool = (stack != null and stack.count == 1
        and stack.durability > 0 and stack.durability <= ItemDB.max_durability(stack.id))
    var result := ""
    if protection:
        if not usable or ItemDB.armor_piece(stack.id) < 0:
            return _tr("Segure uma peça de armadura utilizável na mão ativa.")
        if stack.protection >= level:
            return _tr("Esta armadura já tem Proteção de nível igual ou superior.")
        stack.protection = level
        result = _tr("Proteção %s aplicada: %s.")
    elif feather:
        if not usable or not ItemDB.is_boots(stack.id):
            return _tr("Segure botas utilizáveis na mão ativa.")
        if stack.feather_falling >= level:
            return _tr("Estas botas já têm Peso Pena de nível igual ou superior.")
        stack.feather_falling = level
        result = _tr("Peso Pena %s aplicado: %s.")
    else:
        if not usable or not ItemDB.is_sword(stack.id):
            return _tr("Segure uma espada utilizável na mão ativa.")
        if stack.sharpness >= level:
            return _tr("Esta espada já tem Afiação de nível igual ou superior.")
        stack.sharpness = level
        result = _tr("Afiação %s aplicada: %s.")
    game.inventory.changed.emit()
    return result % [ROMAN[level - 1], ItemDB.item_name(stack.id)]


static func _tr(message: String) -> String:
    return String(TranslationServer.translate(message))
