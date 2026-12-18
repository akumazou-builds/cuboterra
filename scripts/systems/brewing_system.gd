extends RefCounted
## Fórmulas da bancada de poções. A própria bancada fornece a água da mistura:
## o inventário entrega uma garrafa vazia, não precisa de balde ou garrafa de água.

const Ids = preload("res://scripts/core/ids.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

const _FORMULAS := [
    {
        "id": Ids.POTION_HEAL, "result": Ids.POTION_HEAL, "count": 1,
        "name": "Poção de Cura", "description": "Recupera até 6 pontos de vida.",
        "ingredients": {Ids.GLASS_BOTTLE: 1, Ids.HONEYCOMB: 1, Ids.BERRIES: 1},
    },
    {
        "id": Ids.POTION_BREATH, "result": Ids.POTION_BREATH, "count": 1,
        "name": "Poção de Fôlego", "description": "Impede a perda de ar debaixo d'água por 30 s.",
        "ingredients": {Ids.GLASS_BOTTLE: 1, Ids.MUSHROOM_BROWN: 1, Ids.BLUE_FLOWER: 1},
    },
    {
        "id": Ids.POTION_WARD, "result": Ids.POTION_WARD, "count": 1,
        "name": "Poção de Resistência", "description": "Reduz o dano recebido em 20% por 20 s.",
        "ingredients": {Ids.GLASS_BOTTLE: 1, Ids.IRON_INGOT: 1, Ids.MUSHROOM_RED: 1},
    },
]


static func formulas() -> Array:
    return _FORMULAS.duplicate(true)


static func can_brew(inventory: Inventory, potion_id: int, creative: bool = false) -> bool:
    return not _plan(inventory, potion_id, creative).is_empty()


static func brew(inventory: Inventory, potion_id: int, creative: bool = false) -> bool:
    var plan := _plan(inventory, potion_id, creative)
    if plan.is_empty():
        return false
    var destination: int = plan.destination
    # Nenhum sinal intermediário: toda a receita já foi validada, inclusive
    # quando uma pilha de ingrediente libera o último espaço disponível.
    var produced = Stack.new(potion_id, 1) if not plan.merge else null
    for slot: int in plan.consume:
        var current = inventory.slots[slot]
        current.count -= int(plan.consume[slot])
        if current.count == 0:
            inventory.slots[slot] = null
    if plan.merge:
        inventory.slots[destination].count += 1
    else:
        inventory.slots[destination] = produced
    inventory.changed.emit()
    return true


static func _plan(inventory: Inventory, potion_id: int, creative: bool) -> Dictionary:
    if inventory == null or inventory.slots.size() < Inventory.SIZE or not ItemDB.is_valid(potion_id):
        return {}
    var formula: Dictionary = {}
    for entry: Dictionary in _FORMULAS:
        if entry.id == potion_id:
            formula = entry
            break
    var stack_limit := ItemDB.max_stack(potion_id)
    if formula.is_empty() or stack_limit < 1:
        return {}
    var consumed: Dictionary[int, int] = {}
    if not creative:
        var pending: Dictionary = formula.ingredients.duplicate()
        # A mesma prioridade de remove_item(): esvazia a mochila antes da hotbar.
        for slot in range(Inventory.SIZE - 1, -1, -1):
            var current = inventory.slots[slot]
            if current == null or current.count <= 0 or not pending.has(current.id):
                continue
            var amount := mini(current.count, pending[current.id])
            consumed[slot] = amount
            pending[current.id] -= amount
            if pending[current.id] == 0:
                pending.erase(current.id)
            if pending.is_empty():
                break
        if not pending.is_empty():
            return {}
    var empty := -1
    for slot in range(Inventory.SIZE):
        var current = inventory.slots[slot]
        var remaining: int = current.count - consumed.get(slot, 0) if current != null else 0
        if remaining == 0 and empty < 0:
            empty = slot
        elif remaining > 0 and current.id == potion_id and remaining < stack_limit:
            return {"consume": consumed, "destination": slot, "merge": true}
    if empty >= 0:
        return {"consume": consumed, "destination": empty, "merge": false}
    return {}
