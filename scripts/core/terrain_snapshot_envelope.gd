extends RefCounted
## Offline terrain-only serialization. Not a transport frame or handshake.
## Caller supplies a complete quiescent capture. No source account/player,
## inventory, entities, world manifest, save name or unrelated metadata is sent.

const SnapshotImage = preload("res://scripts/core/solo_snapshot_image.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const MAGIC := 0x31545743 # CWT1, little endian
const HEADER := 24 # magic u32 + signed seed i64 + biome scale f64 + options u16 + count u16
const RECORD := 12 # signed cx i32 + signed cz i32 + length u32
const MAX_CHUNKS := 256
const MAX_BYTES := 8_388_608
const MAX_CHUNK_BYTES := Storage.HEADER + Storage.MAX_COMPRESSED
const BIOME_OVERRIDES := "command_biome_columns_v1"


static func pack_native_files(files: Dictionary) -> PackedByteArray:
    if files.size() > MAX_CHUNKS + 2 or not files.get("world.json") is PackedByteArray:
        return PackedByteArray()
    var manifest: PackedByteArray = files["world.json"]
    if manifest.is_empty() or manifest.size() > SnapshotImage.MAX_FILE_BYTES:
        return PackedByteArray()
    var meta: Variant = JSON.parse_string(manifest.get_string_from_utf8())
    if not meta is Dictionary or Saves.chunk_format(meta) != Storage.FORMAT_CBT1 \
            or meta.has("lan_sandbox") or meta.has("lan_persistent") or meta.has(BIOME_OVERRIDES):
        return PackedByteArray()
    var flags := _options(meta)
    var scale: Variant = meta.get("biome_scale", 1.0)
    if flags < 0 or not _integer(meta.get("seed"), -9007199254740991, 9007199254740991) \
            or not _scale_allowed(scale):
        return PackedByteArray()
    var names := PackedStringArray()
    var wire_size := HEADER
    for key: Variant in files:
        if key == "world.json" or key == "entities.json":
            continue
        if not key is String or key.length() > 48 or not key.begins_with("chunks/c.") \
                or not key.ends_with(".chk") or not files[key] is PackedByteArray:
            return PackedByteArray()
        var pair := String(key).substr(9, key.length() - 13).split(".")
        if pair.size() != 2 or not _coord(pair[0]) or not _coord(pair[1]):
            return PackedByteArray()
        var native: PackedByteArray = files[key]
        if native.size() <= Storage.HEADER or native.size() > MAX_CHUNK_BYTES:
            return PackedByteArray()
        wire_size += RECORD + native.size()
        if wire_size > MAX_BYTES or names.size() >= MAX_CHUNKS:
            return PackedByteArray()
        names.append(key)
    names.sort()
    var data := PackedByteArray()
    if data.resize(wire_size) != OK:
        return PackedByteArray()
    data.encode_u32(0, MAGIC)
    data.encode_s64(4, int(meta.seed))
    data.encode_double(12, float(scale))
    data.encode_u16(20, flags)
    data.encode_u16(22, names.size())
    var at := HEADER
    for key: String in names:
        var pair := String(key).substr(9, key.length() - 13).split(".")
        var native: PackedByteArray = files[key]
        if Storage.decode_cbt1_bytes(native).is_empty():
            return PackedByteArray()
        data.encode_s32(at, pair[0].to_int())
        data.encode_s32(at + 4, pair[1].to_int())
        data.encode_u32(at + 8, native.size())
        at += RECORD
        for byte: int in native:
            data[at] = byte
            at += 1
    return data


## Reconstruct only a local, synthetic recipe for the RAM image. The synthetic
## mode/version are not transmitted and must not grant permissions.
static func unpack_terrain(data: PackedByteArray) -> RefCounted:
    if data.size() < HEADER or data.size() > MAX_BYTES or data.decode_u32(0) != MAGIC:
        return null
    var seed := data.decode_s64(4)
    var scale := data.decode_double(12)
    var flags := data.decode_u16(20)
    var count := data.decode_u16(22)
    if not _integer(seed, -9007199254740991, 9007199254740991) or not _scale_allowed(scale) \
            or flags > 63 or ((flags >> 1) & 3) == 3 or count > MAX_CHUNKS:
        return null
    var recipe := {"version": 3, "chunk_format": 1, "mode": 0, "seed": seed,
        "biome_scale": scale, "biome_layout": 2 if flags & 1 else 1, "cave_layout": (flags >> 1) & 3,
        "silent_lakes_layout": (flags >> 3) & 1, "enchanter_layout": (flags >> 4) & 1,
        "farm_water_layout": (flags >> 5) & 1}
    var files := {"world.json": JSON.stringify(recipe, "", true, true).to_utf8_buffer()}
    var at := HEADER
    for i in count:
        if data.size() - at < RECORD:
            return null
        var cx := data.decode_s32(at)
        var cz := data.decode_s32(at + 4)
        var n := data.decode_u32(at + 8)
        at += RECORD
        if n <= Storage.HEADER or n > MAX_CHUNK_BYTES or n > data.size() - at:
            return null
        var name := "chunks/c.%d.%d.chk" % [cx, cz]
        if files.has(name):
            return null
        files[name] = data.slice(at, at + n)
        at += n
    if at != data.size():
        return null
    return SnapshotImage.load_native_files(files)


static func _options(meta: Dictionary) -> int:
    var biome: Variant = meta.get("biome_layout", 1)
    var cave: Variant = meta.get("cave_layout", 0)
    if not _integer(biome, 1, 2) or not _integer(cave, 0, 2):
        return -1
    var flags := int(biome) - 1
    flags |= int(cave) << 1
    var bit := 3
    for tag: String in ["silent_lakes_layout", "enchanter_layout", "farm_water_layout"]:
        var value: Variant = meta.get(tag, 0)
        if not _integer(value, 0, 1):
            return -1
        flags |= int(value) << bit
        bit += 1
    return flags


static func _integer(value: Variant, low: int, high: int) -> bool:
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) \
        and value >= low and value <= high and floorf(float(value)) == float(value)


static func _scale_allowed(value: Variant) -> bool:
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and value >= 1.0 and value <= 2.0


static func _coord(value: String) -> bool:
    return value.length() <= 11 and value.is_valid_int() and str(value.to_int()) == value \
        and value.to_int() >= -2147483648 and value.to_int() <= 2147483647
