extends RefCounted
## Vitória é regional; a recompensa natural é única por mundo.
## O chamador grava o manifesto com a flag e o inventário no mesmo snapshot.
const Progress = preload("res://scripts/core/dona_brota_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")

const META_KEY := "dona_brota_seal"


static func is_pending(meta: Dictionary, region: Vector2i) -> bool:
    var claimed: Variant = meta.get(META_KEY)
    return not (typeof(claimed) == TYPE_BOOL and claimed) and Progress.is_defeated(meta, region)


static func claim(meta: Dictionary, region: Vector2i, inventory: Inventory) -> bool:
    if (inventory == null or not is_pending(meta, region) or not ItemDB.is_valid(Ids.BROTA_SEAL)
            or not inventory.can_add(Ids.BROTA_SEAL, 1)):
        return false

    # add_item grava a pilha antes de emitir changed síncrono.
    # Os ouvintes precisam ver a flag junto com o item e não podem reclamar de novo.
    meta[META_KEY] = true
    inventory.add_item(Ids.BROTA_SEAL, 1)
    return true
