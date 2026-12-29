extends RefCounted
## Pilha de itens (ou ferramenta com durabilidade).

const Tools = preload("res://scripts/systems/tool_enchantments.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const FEATHER_FALLING_MAX := 4
const FEATHER_FALLING_PERCENT := 12

var id: int = 0
var count: int = 0
var durability: int = 0
var protection: int = 0
var sharpness: int = 0
var feather_falling: int = 0
var runes := {}
var art := ""


func _init(p_id: int = 0, p_count: int = 1, p_dur: int = -1, enchant: int = 0, painting := "", blade_sharpness := 0, boot_feather := 0, tool_levels := {}) -> void:
    if p_id==preload("res://scripts/core/ids.gd").SHIELD and painting.length()<=66000:
        art = painting
    protection = clampi(enchant, 0, 4)
    sharpness = clampi(blade_sharpness, 0, 5) if ItemDB.is_sword(p_id) else 0
    feather_falling = clampi(boot_feather, 0, FEATHER_FALLING_MAX) if ItemDB.is_boots(p_id) else 0
    if not tool_levels.is_empty():
        runes = Tools.clean(p_id, tool_levels)
    id = p_id
    count = p_count
    durability = ItemDB.max_durability(p_id) if p_dur < 0 else p_dur


func clone():
    return get_script().new(id, count, durability, protection, art, sharpness, feather_falling, runes)


func can_merge(other) -> bool:
    return other != null and id == other.id and max_count() > 1 and durability == other.durability \
        and protection == other.protection and sharpness == other.sharpness \
        and feather_falling == other.feather_falling and art == other.art and runes == other.runes


func max_count() -> int:
    return ItemDB.max_stack(id)
