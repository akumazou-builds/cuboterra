extends RefCounted
## Ordinary village storage generation and a deliberately bounded solo /loot adapter.

const Ids = preload("res://scripts/core/ids.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const USAGE := "/loot give @s loot cuboterra:village_chest"
const HOUSEHOLD_GOODS := [Ids.APPLE, Ids.THREAD]

# Draw placement before quantity to retain the seed sequence of existing unopened chests.
static func village_slots(rng: RandomNumberGenerator, goods: Array, chest: bool) -> Array:
    var slots: Array = []
    slots.resize(27)
    for i in range(goods.size()):
        slots[i * 9 + rng.randi_range(0, 8)] = Stack.new(goods[i], rng.randi_range(1, 3))
    if chest:
        slots[rng.randi_range(18, 26)] = Stack.new(Ids.TORCH, rng.randi_range(2, 5))
    return slots


static func apply(game: Node, args: PackedStringArray) -> String:
    if game._lan_mode or game.hunger_games or not game.started or game._leaving or game.stats.dead or game.player.spectator or game.player.frozen:
        return TranslationServer.translate("Comando indisponível. Use /help.")
    if args.size() != 5 or args[1] != "give" or args[2] != "@s" or args[3] != "loot" or args[4] != "cuboterra:village_chest":
        return TranslationServer.translate("Uso: %s") % USAGE
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    var inv: Inventory = game.inventory
    var staged := Inventory.new()
    for i in range(Inventory.SIZE):
        if inv.slots[i] != null:
            staged.slots[i] = inv.slots[i].clone()
    var count := 0
    for item in village_slots(rng, HOUSEHOLD_GOODS, true):
        if item == null:
            continue
        if staged.add_item(item.id, item.count, item.durability, item.protection, item.art, item.sharpness, item.feather_falling, item.runes) != 0:
            return TranslationServer.translate("Sem espaço para todo o saque; nada foi entregue.")
        count += item.count
    for i in range(Inventory.SIZE):
        if inv.slots[i] == null:
            inv.slots[i] = staged.slots[i]
        else:
            inv.slots[i].count = staged.slots[i].count
    inv.changed.emit()
    return TranslationServer.translate("Você recebeu %d itens da tabela de saque da vila.") % count
