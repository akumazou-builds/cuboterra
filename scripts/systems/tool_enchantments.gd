extends RefCounted
## Os níveis pertencem à ferramenta. A mochila e o comando usam os mesmos limites.
const ItemDB = preload("res://scripts/systems/item_database.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const MAX_LEVEL := {"efficiency": 5, "unbreaking": 3, "fortune": 3}
const NAMES := {"efficiency": "Eficiência", "unbreaking": "Durabilidade", "fortune": "Fortuna"}
const HINTS := {
    "efficiency": "+35% de velocidade por nível com a ferramenta certa.",
    "unbreaking": "Em média, cada nível acrescenta uma vida útil à ferramenta.",
    "fortune": "+20% por nível de chance de obter mais carvão, diamante ou deborita."
}
const ROMAN := ["", "I", "II", "III", "IV", "V"]


static func accepts(id: int, key: String) -> bool:
    var kind := ItemDB.tool_type(id)
    return MAX_LEVEL.has(key) and (kind == BlockDB.TOOL_PICKAXE or (
        key != "fortune" and kind in [BlockDB.TOOL_AXE, BlockDB.TOOL_SHOVEL]))


static func clean(id: int, raw: Dictionary) -> Dictionary:
    var levels := {}
    for key in MAX_LEVEL:
        var value = raw.get(key)
        if (value is float or value is int) and value >= 1 and value <= MAX_LEVEL[key] and value == int(value) and accepts(id, key):
            levels[key] = int(value)
    return levels


static func label(key: String, level: int) -> String:
    return String(TranslationServer.translate(NAMES[key])) + " " + ROMAN[level]


static func wear(amount: int, level: int) -> int:
    if level == 0:
        return amount
    var cost := 0
    for i in amount:
        cost += int(randi_range(0, level) == 0)
    return cost
