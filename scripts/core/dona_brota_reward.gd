extends RefCounted
## Vitória é regional; a recompensa natural é única por mundo.
## O chamador grava o manifesto com a flag e o inventário no mesmo snapshot.
const Progress = preload("res://scripts/core/dona_brota_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Ids = preload("res://scripts/core/ids.gd")
const UniqueReward = preload("res://scripts/core/unique_boss_reward.gd")

const META_KEY := "dona_brota_seal"


static func is_pending(meta: Dictionary, region: Vector2i) -> bool:
    return not UniqueReward.is_claimed(meta, META_KEY) and Progress.is_defeated(meta, region)


static func claim(meta: Dictionary, region: Vector2i, inventory: Inventory) -> bool:
    return Progress.is_defeated(meta, region) and UniqueReward.claim(meta, META_KEY, inventory, Ids.BROTA_SEAL)
