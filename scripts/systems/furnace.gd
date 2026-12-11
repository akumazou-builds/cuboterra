extends RefCounted
## Estado independente de uma fornalha. Permanece ativo quando seu painel está fechado.

const Recipes = preload("res://scripts/systems/crafting_system.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

const INPUT := 0
const FUEL := 1
const OUTPUT := 2
const COOK_TIME := 10.0

var slots: Array = [null, null, null]
var fuel_left: float = 0.0
var fuel_total: float = 0.0
var progress: float = 0.0
var cooking_id: int = 0


func _consume(slot: int) -> void:
    slots[slot].count -= 1
    if slots[slot].count <= 0:
        slots[slot] = null


func advance(delta: float) -> bool:
    var input_id: int = slots[INPUT].id if slots[INPUT] != null else 0
    if input_id != cooking_id:
        cooking_id = input_id
        progress = 0.0
    var cooked: int = Recipes.smelt_result(input_id)
    var output = slots[OUTPUT]
    var can_cook: bool = cooked > 0 and (output == null or (output.id == cooked and output.count < Items.max_stack(cooked)))
    if can_cook and fuel_left <= 0.0 and slots[FUEL] != null:
        var fuel_value: float = Items.fuel_value(slots[FUEL].id)
        if fuel_value > 0.0:
            fuel_total = fuel_value * COOK_TIME
            fuel_left = fuel_total
            _consume(FUEL)
    var burning: float = minf(fuel_left, delta)
    fuel_left = maxf(0.0, fuel_left - delta)
    if can_cook and burning > 0.0:
        progress += burning
        if progress + 0.0001 >= COOK_TIME:
            progress = maxf(0.0, progress - COOK_TIME)
            _consume(INPUT)
            if output == null:
                slots[OUTPUT] = Stack.new(cooked, 1)
            else:
                output.count += 1
            return true
    elif not can_cook or fuel_left <= 0.0:
        progress = move_toward(progress, 0.0, delta * 2.0)
    return false


func serialize(inventory) -> Dictionary:
    var packed: Array = []
    for stack in slots:
        packed.append(inventory.pack_slot(stack))
    return {"type": 4, "slots": packed, "burn": fuel_left, "total": fuel_total, "progress": progress, "item": cooking_id}


func restore(data: Dictionary, inventory) -> void:
    var items: Array = data.get("slots", [])
    for i in range(mini(items.size(), slots.size())):
        slots[i] = inventory.unpack_slot(items[i])
    fuel_total = maxf(0.0, float(data.get("total", 0.0)))
    fuel_left = clampf(float(data.get("burn", 0.0)), 0.0, fuel_total)
    progress = clampf(float(data.get("progress", 0.0)), 0.0, COOK_TIME)
    cooking_id = int(data.get("item", 0))
