extends RefCounted
## Transação em memória de uma recompensa natural por mundo.
## O chamador só entra após validar a elegibilidade e persiste lista/flag juntas.
const Inventory = preload("res://scripts/player/inventory.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")


static func is_claimed(meta: Dictionary, key: String) -> bool:
    var claimed: Variant = meta.get(key)
    return typeof(claimed) == TYPE_BOOL and claimed


static func claim(meta: Dictionary, key: String, inventory: Inventory, item_id: int) -> bool:
    if (inventory == null or key.is_empty() or is_claimed(meta, key) or not ItemDB.is_valid(item_id)
            or not inventory.can_add(item_id, 1)):
        return false

    # add_item grava a pilha antes de emitir changed síncrono. Ouvintes já
    # veem a flag e o item, sem poder conceder novamente a mesma recompensa.
    meta[key] = true
    inventory.add_item(item_id, 1)
    return true
