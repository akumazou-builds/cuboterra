extends RefCounted
## Materializa um snapshot CBT1 offline em RAM; ainda não é uma sessão LAN.
## Não abre world paths nem publica nós. A origem deve provar completude
## antes de oferecer o conjunto: chunks não listados não são reconstruídos aqui.

const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const MAX_CHUNKS := 256
const MAX_FILE_BYTES := 1_048_576
const MAX_TOTAL_BYTES := 8_388_608
const PREFIX := "chunks/c."

var _seed: int
var _mode: int
var _manifest := PackedByteArray()
var _entities := PackedByteArray()
var _chunks: Dictionary[Vector2i, PackedByteArray] = {}


static func load_native_files(files: Dictionary) -> RefCounted:
    if not files.has("world.json") or files.size() > MAX_CHUNKS + 2:
        return null
    # Validate types and byte budgets before parsing or decompressing.
    var total := 0
    for key: Variant in files:
        if not key is String or key.length() > 48 or not files[key] is PackedByteArray:
            return null
        var raw: PackedByteArray = files[key]
        var bound := MAX_FILE_BYTES if key in ["world.json", "entities.json"] else Storage.HEADER + Storage.MAX_COMPRESSED
        if raw.is_empty() or raw.size() > bound:
            return null
        total += raw.size()
        if total > MAX_TOTAL_BYTES:
            return null
    var meta: Variant = JSON.parse_string(files["world.json"].get_string_from_utf8())
    if not meta is Dictionary or Saves.chunk_format(meta) != Storage.FORMAT_CBT1 \
            or meta.has("lan_sandbox") or meta.has("lan_persistent") \
            or not _integer(meta.get("mode"), Ids.MODE_SURVIVAL, Ids.MODE_CREATIVE) \
            or not _integer(meta.get("seed"), -9007199254740991, 9007199254740991):
        return null
    var image = new()
    image._seed = int(meta.seed)
    image._mode = int(meta.mode)
    image._manifest = files["world.json"].duplicate()
    if files.has("entities.json"):
        if not JSON.parse_string(files["entities.json"].get_string_from_utf8()) is Dictionary:
            return null
        image._entities = files["entities.json"].duplicate()
    for key: String in files:
        if key in ["world.json", "entities.json"]:
            continue
        if image._chunks.size() >= MAX_CHUNKS or not key.begins_with(PREFIX) or not key.ends_with(".chk"):
            return null
        var parts := key.substr(PREFIX.length(), key.length() - PREFIX.length() - 4).split(".")
        if parts.size() != 2 or not _coord(parts[0]) or not _coord(parts[1]):
            return null
        var blocks := Storage.decode_cbt1_bytes(files[key])
        if blocks.is_empty():
            return null
        var cell := Vector2i(parts[0].to_int(), parts[1].to_int())
        image._chunks[cell] = blocks
    return image


func seed() -> int:
    return _seed


func mode() -> int:
    return _mode


func manifest_bytes() -> PackedByteArray:
    return _manifest.duplicate()


func entities_bytes() -> PackedByteArray:
    return _entities.duplicate()


func has_chunk(cell: Vector2i) -> bool:
    return _chunks.has(cell)


func chunk_blocks(cell: Vector2i) -> PackedByteArray:
    var blocks: PackedByteArray = _chunks.get(cell, PackedByteArray())
    return blocks.duplicate()


static func _integer(value: Variant, low: int, high: int) -> bool:
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) \
        and value >= low and value <= high and floorf(float(value)) == float(value)


static func _coord(value: String) -> bool:
    return value.length() <= 11 and value.is_valid_int() and str(value.to_int()) == value \
        and value.to_int() >= -2147483648 and value.to_int() <= 2147483647
