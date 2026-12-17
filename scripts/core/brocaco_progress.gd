extends RefCounted
## Per-mine victory and reward in the same world.json snapshot as the player's inventory.
## Missing entries are undefeated; neither a world pickup nor the active boss node owns the reward.

const ItemDB = preload("res://scripts/systems/item_database.gd")
const Ids = preload("res://scripts/core/ids.gd")
const META_KEY := "brocaco"
const PENDING := "pending"
const CLAIMED := "claimed"


static func _entries(meta: Dictionary) -> Dictionary:
    var stored: Variant = meta.get(META_KEY)
    return stored if stored is Dictionary else {}


static func is_pending(meta: Dictionary, mine_id: String) -> bool:
    return not mine_id.is_empty() and _entries(meta).get(mine_id) == PENDING


static func is_defeated(meta: Dictionary, mine_id: String) -> bool:
    if mine_id.is_empty():
        return false
    var status: Variant = _entries(meta).get(mine_id)
    return status == PENDING or status == CLAIMED


## True only for the first victory in this mine. Caller saves this event even if the bag is full.
static func record_victory(meta: Dictionary, mine_id: String) -> bool:
    if mine_id.is_empty() or is_defeated(meta, mine_id):
        return false
    var states := _entries(meta)
    states[mine_id] = PENDING
    meta[META_KEY] = states
    return true


## On success, save world metadata AND the updated inventory together. No partial grant.
static func claim(meta: Dictionary, mine_id: String, inventory, reward_id: int, count: int = 1) -> bool:
    if not is_pending(meta, mine_id) or inventory == null or count <= 0:
        return false
    # Match Inventory.add_item's normalization before checking capacity.
    if Ids.is_petal(reward_id):
        reward_id = Ids.PETAL
    if ItemDB.max_stack(reward_id) <= 0 or not inventory.can_add(reward_id, count):
        return false
    # add_item emits changed synchronously after writing all slots. Observers must see both
    # the reward and its claimed state, and a re-entrant claim must not grant another copy.
    var states := _entries(meta)
    states[mine_id] = CLAIMED
    inventory.add_item(reward_id, count)
    return true
