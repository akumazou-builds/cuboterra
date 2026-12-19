extends RefCounted
## A bounded byte-exact capture for offline tooling, not a LAN conversion.
## Caller must have sole access and quiesce all saves during capture.
## No write, recovery fallback, network access or scene transition.

const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const MAX_CHUNKS := 256
const MAX_FILE_BYTES := 1_048_576
const MAX_TOTAL_BYTES := 8_388_608


static func capture_closed_solo(saves: Node, id: String) -> Dictionary:
    var failed := {"error": ERR_INVALID_PARAMETER}
    if not is_instance_valid(saves) or id.is_empty():
        return failed
    var path: String = saves.world_path(id)
    if path != Saves.WORLDS_DIR.path_join(id) or path.get_base_dir() != Saves.WORLDS_DIR:
        return failed
    var user := DirAccess.open("user://")
    if user == null or user.is_link("worlds"):
        return failed
    var worlds := DirAccess.open(Saves.WORLDS_DIR)
    if worlds == null or worlds.is_link(id):
        return failed
    var root := DirAccess.open(path)
    if root == null:
        return failed
    failed.error = ERR_FILE_CORRUPT
    var manifest := _read(root, path, "world.json", MAX_FILE_BYTES)
    var meta: Variant = JSON.parse_string(manifest.get_string_from_utf8())
    if not meta is Dictionary or Saves.chunk_format(meta) != Storage.FORMAT_CBT1 \
            or meta.has("lan_sandbox") or meta.has("lan_persistent") or not meta.has("mode") \
            or not _integer(meta.mode, Ids.MODE_SURVIVAL, Ids.MODE_CREATIVE) \
            or not _integer(meta.seed, -9007199254740991, 9007199254740991):
        return failed
    var result := {"world.json": manifest}
    var total := manifest.size()
    if root.is_link("entities.json") or root.dir_exists("entities.json"):
        return failed
    if FileAccess.file_exists(path.path_join("entities.json")):
        var entities := _read(root, path, "entities.json", MAX_FILE_BYTES)
        if not JSON.parse_string(entities.get_string_from_utf8()) is Dictionary:
            return failed
        result["entities.json"] = entities
        total += entities.size()
    if root.is_link("chunks"):
        return failed
    var chunk_path := path.path_join("chunks")
    if FileAccess.file_exists(chunk_path):
        return failed
    var chunks := DirAccess.open(chunk_path)
    if chunks != null:
        if chunks.list_dir_begin() != OK:
            return failed
        var name := chunks.get_next()
        var entries := 0
        while not name.is_empty():
            entries += 1
            if entries > MAX_CHUNKS:
                return {"error": ERR_OUT_OF_MEMORY}
            var parts := name.split(".")
            if chunks.current_is_dir() or chunks.is_link(name) or parts.size() != 4 \
                    or parts[0] != "c" or parts[3] != "chk" or not _coord(parts[1]) or not _coord(parts[2]):
                return failed
            var raw := _read(chunks, chunk_path, name, Storage.HEADER + Storage.MAX_COMPRESSED)
            var checked := Storage.read_checked(path, parts[1].to_int(), parts[2].to_int())
            if raw.is_empty() or checked.error != OK or checked.format != Storage.FORMAT_CBT1 \
                    or checked.blocks.size() != Storage.VOLUME:
                return failed
            total += raw.size()
            if total > MAX_TOTAL_BYTES:
                return {"error": ERR_OUT_OF_MEMORY}
            result["chunks/" + name] = raw
            name = chunks.get_next()
        chunks.list_dir_end()
    elif DirAccess.dir_exists_absolute(chunk_path):
        return failed
    return {"error": OK, "files": result, "bytes": total}


static func _integer(value: Variant, low: int, high: int) -> bool:
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) \
        and value >= low and value <= high and floorf(float(value)) == float(value)


static func _coord(value: String) -> bool:
    return value.length() <= 11 and value.is_valid_int() and str(value.to_int()) == value \
        and value.to_int() >= -2147483648 and value.to_int() <= 2147483647


static func _read(dir: DirAccess, path: String, name: String, limit: int) -> PackedByteArray:
    if dir.is_link(name):
        return PackedByteArray()
    var file := FileAccess.open(path.path_join(name), FileAccess.READ)
    if file == null:
        return PackedByteArray()
    var length := file.get_length()
    if length <= 0 or length > limit:
        return PackedByteArray()
    var raw := file.get_buffer(length)
    return raw if raw.size() == length else PackedByteArray()
