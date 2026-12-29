extends RefCounted
## Inventário do jogador: 9 espaços de hotbar (0..8) + 27 principais (9..35).

const Stack = preload("res://scripts/player/item_stack.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Ids = preload("res://scripts/core/ids.gd")

signal changed

const SIZE := 36
const HOTBAR := 9
const OFF_HAND := SIZE
const ARMOR_START := OFF_HAND + 1
const EQUIPPED_SIZE := ARMOR_START + Ids.ARMOR_PIECES

var slots: Array = []
## Calor acumulado da fornalha (cada fundição consome 1).
var furnace_heat: float = 0.0


func _init() -> void:
    slots.resize(EQUIPPED_SIZE)


func get_stack(i: int):
    if i < 0 or i >= slots.size():
        return null
    return slots[i]


func _first_empty() -> int:
    for i in range(SIZE):
        if slots[i] == null:
            return i
    return -1


## Adiciona itens; retorna a quantidade que NÃO coube.
func add_item(id: int, count: int, durability: int = -1, protection: int = 0, art := "", sharpness := 0, feather_falling := 0, runes := {}) -> int:
    if Ids.is_petal(id):
        id = Ids.PETAL
    var left: int = count
    var maxs: int = ItemDB.max_stack(id)
    if maxs <= 0:
        return left
    if maxs > 1:
        for i in range(SIZE):
            var s = slots[i]
            if s != null and s.id == id and s.count < maxs:
                var n: int = mini(maxs - s.count, left)
                s.count += n
                left -= n
                if left <= 0:
                    break
    while left > 0:
        var e: int = _first_empty()
        if e < 0:
            break
        var n2: int = mini(maxs, left)
        slots[e] = Stack.new(id, n2, durability, protection, art, sharpness, feather_falling, runes)
        left -= n2
    changed.emit()
    return left


## Seleciona uma pilha já existente ou a traz para a hotbar sem alterar seus dados.
## No Criativo pode criar um item; se não houver espaço, não apaga uma pilha.
func pick_to_hotbar(id: int, current: int, allow_create: bool) -> int:
    if not ItemDB.is_valid(id) or current < 0 or current >= HOTBAR:
        return -1
    if slots[current] != null and slots[current].id == id:
        return current
    var matching := -1
    var empty := -1
    for i in range(SIZE):
        if slots[i] == null:
            if i < HOTBAR and empty < 0:
                empty = i
        elif slots[i].id == id:
            matching = i
            break
    if matching >= 0 and matching < HOTBAR:
        return matching
    var destination := current if slots[current] == null or empty < 0 else empty
    if matching >= HOTBAR:
        var previous = slots[destination]
        slots[destination] = slots[matching]
        slots[matching] = previous
    elif allow_create:
        if slots[destination] != null:
            var stash := _first_empty()
            if stash < 0:
                return -1
            slots[stash] = slots[destination]
        slots[destination] = Stack.new(id, 1)
    else:
        return -1
    changed.emit()
    return destination


func count_of(id: int) -> int:
    var total: int = 0
    for i in range(SIZE):
        var s = slots[i]
        if s != null and s.id == id:
            total += s.count
    return total


func can_add(id: int, count: int) -> bool:
    return room_for(id) >= count


func room_for(id: int) -> int:
    if Ids.is_petal(id):
        id = Ids.PETAL
    var maxs: int = ItemDB.max_stack(id)
    var room: int = 0
    for i in range(SIZE):
        var s = slots[i]
        if s == null:
            room += maxs
        elif maxs > 1 and s.id == id:
            room += maxi(0, maxs - s.count)
    return room


## Remove `count` itens do tipo `id`; retorna false (sem alterar nada) se não houver o suficiente.
func remove_item(id: int, count: int) -> bool:
    if count_of(id) < count:
        return false
    var left: int = count
    for i in range(SIZE - 1, -1, -1):
        var s = slots[i]
        if s != null and s.id == id:
            var n: int = mini(s.count, left)
            s.count -= n
            left -= n
            if s.count <= 0:
                slots[i] = null
            if left <= 0:
                break
    changed.emit()
    return true


func consume_from_slot(i: int, n: int) -> void:
    var s = slots[i]
    if s == null:
        return
    s.count -= n
    if s.count <= 0:
        slots[i] = null
    changed.emit()


func clear() -> void:
    for i in range(slots.size()):
        slots[i] = null
    furnace_heat = 0.0
    changed.emit()


static func pack_slot(s) -> Variant:
    if s == null:
        return null
    var packed := [s.id,s.count,s.durability,s.protection]
    # Keep old records byte-shaped unless the new optional field is needed.
    if not s.runes.is_empty():
        packed.append_array([s.art, s.sharpness, s.feather_falling, s.runes.duplicate()])
        return packed
    if not s.art.is_empty() or s.sharpness > 0 or s.feather_falling > 0:
        packed.append(s.art)
    if s.sharpness > 0 or s.feather_falling > 0:
        packed.append(s.sharpness)
    if s.feather_falling > 0:
        packed.append(s.feather_falling)
    return packed


func unpack_slot(e) -> Variant:
    if not (e is Array) or e.size() < 3:
        return null
    var id: int = int(e[0])
    if Ids.is_petal(id):
        id = Ids.PETAL
    if not ItemDB.is_valid(id):
        return null
    var cnt: int = clampi(int(e[1]), 1, maxi(1, ItemDB.max_stack(id)))
    # Os manifests JSON podem devolver float mesmo para números inteiros.
    var raw: Variant = e[5] if e.size() > 5 else 0
    var sharpness: int = int(raw) if (raw is int or raw is float) and float(raw) in [1.0, 2.0, 3.0, 4.0, 5.0] else 0
    var raw_feather: Variant = e[6] if e.size() > 6 else 0
    var feather: int = int(raw_feather) if (raw_feather is int or raw_feather is float) \
        and float(raw_feather) in [1.0, 2.0, 3.0, 4.0] else 0
    return Stack.new(id, cnt, int(e[2]), int(e[3]) if e.size() > 3 else 0,
        e[4] if e.size() > 4 and e[4] is String else "", sharpness, feather, e[7] if e.size() > 7 and e[7] is Dictionary else {})


func serialize() -> Array:
    var out: Array = []
    for s in slots:
        out.append(pack_slot(s))
    return out


func deserialize(arr: Array) -> void:
    for i in range(slots.size()):
        slots[i] = null
        if i < arr.size():
            var stack = unpack_slot(arr[i])
            if stack != null and accepts_slot(i, stack.id):
                slots[i] = stack
    changed.emit()


func accepts_slot(index: int, id: int) -> bool:
    return index < ARMOR_START or ItemDB.armor_piece(id) == index - ARMOR_START


func armor_reduction() -> float:
    var reduction: float = 0.0
    for i in range(ARMOR_START, EQUIPPED_SIZE):
        var stack = slots[i]
        if stack != null and stack.durability > 0:
            reduction += ItemDB.armor_protection(stack.id) + 0.015 * stack.protection * ItemDB.enchantability(stack.id)
    # Proteção IV nas quatro peças de deborita ainda deixa passar dano.
    return minf(reduction,.98)


func fall_damage_multiplier() -> float:
    # Only the actual boot slot, and only on a fall. No effect on hits,
    # safe-fall height, durability cost, or other armor slots.
    var boots = slots[EQUIPPED_SIZE - 1]
    if boots == null or boots.count != 1 or boots.durability <= 0 or not ItemDB.is_boots(boots.id):
        return 1.0
    return 1.0 - float(clampi(boots.feather_falling, 0, Stack.FEATHER_FALLING_MAX) * Stack.FEATHER_FALLING_PERCENT) / 100.0


func wear_armor(incoming_damage: float) -> void:
    var wear: int = maxi(1, ceili(incoming_damage / 4.0))
    var worn: bool = false
    for i in range(ARMOR_START, EQUIPPED_SIZE):
        var stack = slots[i]
        if stack != null:
            stack.durability -= wear
            if stack.durability <= 0:
                slots[i] = null
            worn = true
    if worn:
        changed.emit()
