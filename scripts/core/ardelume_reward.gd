extends RefCounted
## Vitória é regional; o Selo da Brasa é único por mundo.
## Uma Fornalha vencida antes do selo já é elegível.
const Progress = preload("res://scripts/core/ardelume_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Ids = preload("res://scripts/core/ids.gd")
const UniqueReward = preload("res://scripts/core/unique_boss_reward.gd")

const META_KEY := "ardelume_seal"


static func is_pending(meta: Dictionary, region: Vector2i) -> bool:
    return not UniqueReward.is_claimed(meta, META_KEY) and Progress.is_defeated(meta, region)


static func claim(meta: Dictionary, region: Vector2i, inventory: Inventory) -> bool:
    return Progress.is_defeated(meta, region) and UniqueReward.claim(meta, META_KEY, inventory, Ids.ARDELUME_SEAL)
