extends RefCounted
## Pilha de itens (ou ferramenta com durabilidade).

const ItemDB = preload("res://scripts/systems/item_database.gd")

var id: int = 0
var count: int = 0
var durability: int = 0
var protection: int = 0


func _init(p_id: int = 0, p_count: int = 1, p_dur: int = -1, enchant: int = 0) -> void:
    protection = clampi(enchant, 0, 4)
    id = p_id
    count = p_count
    durability = ItemDB.max_durability(p_id) if p_dur < 0 else p_dur


func clone():
    return get_script().new(id, count, durability, protection)


func max_count() -> int:
    return ItemDB.max_stack(id)
