extends RefCounted
## Pilha de itens (ou ferramenta com durabilidade).

const ItemDB = preload("res://scripts/systems/item_database.gd")

var id: int = 0
var count: int = 0
var durability: int = 0
var protection: int = 0
var art := ""


func _init(p_id: int = 0, p_count: int = 1, p_dur: int = -1, enchant: int = 0, painting := "") -> void:
    if p_id==preload("res://scripts/core/ids.gd").SHIELD and painting.length()<=66000:
        art = painting
    protection = clampi(enchant, 0, 4)
    id = p_id
    count = p_count
    durability = ItemDB.max_durability(p_id) if p_dur < 0 else p_dur


func clone():
    return get_script().new(id, count, durability, protection, art)


func max_count() -> int:
    return ItemDB.max_stack(id)
