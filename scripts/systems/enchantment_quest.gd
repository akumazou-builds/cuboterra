extends RefCounted
## Contratos solo por especialista. O controlador valida o NPC e fornece a
## localização observada; este módulo não procura NPCs nem percorre o terreno.

const Ids = preload("res://scripts/core/ids.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const SAVE_KEY := "enchantment_quest"
const META_KEY := SAVE_KEY
const TARGET_BIOMES := 3
const CLERIC := "cleric"
const MAGE := "mage"
const WITCH := "witch"
const _LEGACY_VERSION := 1
const _VERSION := 2
const _BIOME_COUNT := Ids.BIOME_LAVENDER + 1
const _ALL_BIOMES := (1 << _BIOME_COUNT) - 1
const _LOW_Y := 32
const _HIGH_Y := 90
const _NO_CELL := Vector3i(0, -1, 0)
const _MIN_CHUNK := -134217728
const _MAX_CHUNK := 134217727


## JSON de Godot pode carregar inteiros como floats; só aceita valores integrais
## e finitos, sem coerção de strings ou booleanos. Campos extras são descartados.
static func sanitize(raw: Variant) -> Dictionary:
    if raw is Dictionary:
        var provider := provider_for(raw)
        if not provider.is_empty():
            var canonical := _state(int(raw.origin), provider)
            if provider == WITCH:
                for pair: Array in raw.chunks:
                    canonical.chunks.append([int(pair[0]), int(pair[1])])
            else:
                canonical.visited = _read_mask(raw, provider)
            return canonical
    return _idle()


static func start(state: Dictionary, current_biome: int, provider: String = CLERIC) -> bool:
    if not _valid_biome(current_biome) or _target_for(provider) == 0 or is_active(state):
        return false
    state.clear()
    state.merge(_state(current_biome, provider))
    return true


## True apenas quando a posição satisfaz um novo critério da missão.
static func observe(state: Dictionary, biome_id: int, cell: Vector3i = _NO_CELL, is_water: bool = false) -> bool:
    if not _valid_biome(biome_id):
        return false
    var provider := provider_for(state)
    match provider:
        CLERIC:
            var visited := _read_mask(state, provider)
            if biome_id == int(state.origin) or _count(visited) >= TARGET_BIOMES:
                return false
            return _observe_bit(state, visited, 1 << biome_id)
        MAGE:
            if not _valid_y(cell.y):
                return false
            var bit := 1 if cell.y >= _HIGH_Y else (2 if cell.y <= _LOW_Y else 0)
            return _observe_bit(state, _read_mask(state, provider), bit)
        WITCH:
            if biome_id != Ids.BIOME_SWAMP or not is_water or not _valid_y(cell.y):
                return false
            var chunks: Array = state.chunks
            if chunks.size() >= 2:
                return false
            var key := Vector2i(cell.x >> 4, cell.z >> 4)
            for pair: Array in chunks:
                if _chunk_key(pair) == key:
                    return false
            chunks.append([key.x, key.y])
            return true
    return false


static func is_active(state: Dictionary) -> bool:
    return not provider_for(state).is_empty()


static func is_ready(state: Dictionary) -> bool:
    var provider := provider_for(state)
    return not provider.is_empty() and _progress_for(state, provider) == _target_for(provider)


static func progress(state: Dictionary) -> int:
    return _progress_for(state, provider_for(state))


static func provider_for(state: Dictionary) -> String:
    var version := _exact_int(state.get("version"), _LEGACY_VERSION, _VERSION)
    var active: Variant = state.get("active")
    if version < _LEGACY_VERSION or not active is bool or not active:
        return ""
    if _exact_int(state.get("origin"), 0, _BIOME_COUNT - 1) < 0:
        return ""
    var provider: Variant = CLERIC if version == _LEGACY_VERSION else state.get("provider")
    if not provider is String:
        return ""
    match provider:
        CLERIC, MAGE:
            return provider if _read_mask(state, provider) >= 0 else ""
        WITCH:
            return provider if _read_mask(state, provider) == 0 and _valid_chunks(state.get("chunks")) else ""
    return ""


static func target_count(state: Dictionary) -> int:
    return _target_for(provider_for(state))


static func description(provider: String = CLERIC) -> String:
    match provider:
        CLERIC:
            return String(TranslationServer.translate("Visite 3 biomas diferentes depois de aceitar. O bioma de origem não conta."))
        MAGE:
            return String(TranslationServer.translate("Alcance uma altitude de 90 ou mais e desça a uma profundidade de 32 ou menos (coordenada Y)."))
        WITCH:
            return String(TranslationServer.translate("Entre na água em 2 áreas distintas de 16×16 blocos do Pântano."))
    return ""


static func reward_options(provider: String = CLERIC) -> Array[int]:
    match provider:
        CLERIC, MAGE:
            return [Ids.ENCHANT_PROTECTION_BOOK, Ids.ENCHANT_RENEWAL_BOOK]
        WITCH:
            return [Ids.ENCHANT_MINOR_PROTECTION_BOOK, Ids.ENCHANT_MINOR_RENEWAL_BOOK]
    return []


static func can_claim(state: Dictionary, picked_book_id: int, inventory: Inventory, provider: String = CLERIC) -> bool:
    return _can_deliver(state, picked_book_id, provider) and _destination(inventory, picked_book_id) >= 0


## A missão e o livro já foram atualizados quando changed é emitido. Uma
## callback não pode resgatar a mesma etapa outra vez, nem observar meia entrega.
static func claim(state: Dictionary, picked_book_id: int, inventory: Inventory, provider: String = CLERIC) -> bool:
    if not _can_deliver(state, picked_book_id, provider):
        return false
    var slot := _destination(inventory, picked_book_id)
    if slot < 0:
        return false
    var prior = inventory.slots[slot]
    var book = Stack.new(picked_book_id, 1) if prior == null else null
    state.clear()
    state.merge(_idle())
    if prior == null:
        inventory.slots[slot] = book
    else:
        prior.count += 1
    inventory.changed.emit()
    return true


static func _can_deliver(state: Dictionary, book_id: int, provider: String) -> bool:
    return provider == provider_for(state) and reward_options(provider).has(book_id) and is_ready(state)


static func _destination(inventory: Inventory, book_id: int) -> int:
    if inventory == null or inventory.slots.size() < Inventory.SIZE:
        return -1
    if not ItemDB.is_valid(book_id):
        return -1
    var max_stack := ItemDB.max_stack(book_id)
    if max_stack < 1:
        return -1
    var empty := -1
    for slot in range(Inventory.SIZE):
        var current = inventory.slots[slot]
        if current == null and empty < 0:
            empty = slot
        elif current != null and max_stack > 1 and current.id == book_id and current.count > 0 and current.count < max_stack:
            return slot
    return empty


static func _idle() -> Dictionary:
    return _state(-1, "")


static func _state(origin: int, provider: String) -> Dictionary:
    return {
        "version": _VERSION, "active": not provider.is_empty(), "provider": provider,
        "origin": origin, "visited": 0, "chunks": [],
    }


static func _read_mask(state: Dictionary, provider: String) -> int:
    match provider:
        CLERIC:
            var visited := _exact_int(state.get("visited"), 0, _ALL_BIOMES)
            if visited < 0:
                return -1
            visited &= ~(1 << int(state.origin))
            return visited if _count(visited) <= TARGET_BIOMES else -1
        MAGE:
            return _exact_int(state.get("visited"), 0, 3)
        WITCH:
            return _exact_int(state.get("visited"), 0, 0)
    return -1


static func _target_for(provider: String) -> int:
    match provider:
        CLERIC:
            return TARGET_BIOMES
        MAGE, WITCH:
            return 2
    return 0


static func _progress_for(state: Dictionary, provider: String) -> int:
    if provider == WITCH:
        return state.chunks.size()
    return _count(maxi(_read_mask(state, provider), 0))


static func _observe_bit(state: Dictionary, visited: int, bit: int) -> bool:
    if bit == 0 or (visited & bit) != 0:
        return false
    state.visited = visited | bit
    return true


static func _valid_chunks(raw: Variant) -> bool:
    if not raw is Array or raw.size() > 2:
        return false
    var last: Variant = null
    for pair: Variant in raw:
        var key: Variant = _chunk_key(pair)
        if key == null or key == last:
            return false
        last = key
    return true


static func _chunk_key(pair: Variant) -> Variant:
    if not pair is Array or pair.size() != 2:
        return null
    var x := _exact_int(pair[0], _MIN_CHUNK, _MAX_CHUNK)
    var z := _exact_int(pair[1], _MIN_CHUNK, _MAX_CHUNK)
    if x < _MIN_CHUNK or z < _MIN_CHUNK:
        return null
    return Vector2i(x, z)


static func _valid_biome(id: int) -> bool:
    return id >= 0 and id < _BIOME_COUNT


static func _valid_y(y: int) -> bool:
    return y >= 0 and y < 128


static func _exact_int(value: Variant, lo: int, hi: int) -> int:
    if not (value is int or value is float) or not is_finite(value) or value < lo or value > hi:
        return lo - 1
    return int(value) if value == int(value) else lo - 1


static func _count(mask: int) -> int:
    var count := 0
    while mask > 0:
        mask &= mask - 1
        count += 1
    return count
