extends SceneTree

const Wire = preload("res://scripts/core/terrain_snapshot_envelope.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
var passed := 0
var tested := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    tested += 1
    passed += int(ok)
    print("PASS " if ok else "FAIL ", label)

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME")
    if not profile.begins_with("/tmp/snapshot-qa-") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var meta := {"version": 3, "seed": -492013, "mode": 1, "biome_scale": 1.23456788912, "biome_layout": 2,
        "cave_layout": 2, "silent_lakes_layout": 1, "enchanter_layout": 1, "farm_water_layout": 0,
        "player": {"inventory": "PRIVATE-TEST-GEAR"}, "name": "PRIVATE-TEST-SAVE", "time_of_day": 0.3}
    var files := {"world.json": JSON.stringify(meta, "", true, true).to_utf8_buffer(),
        "entities.json": '{"fixture":"PRIVATE-TEST-MOB"}'.to_utf8_buffer()}
    var empty := Wire.pack_native_files(files)
    _check(empty.size() == Wire.HEADER and Wire.unpack_terrain(empty) != null, "empty saved-terrain snapshot accepted as recipe only")
    var a := PackedByteArray()
    a.resize(Storage.VOLUME)
    a[16] = 8
    var b := a.duplicate()
    b[17] = 33
    files["chunks/c.-1.5.chk"] = Storage._encode_cbt1(a)
    files["chunks/c.0.5.chk"] = Storage._encode_cbt1(b)
    var wire := Wire.pack_native_files(files)
    var img = Wire.unpack_terrain(wire)
    _check(img != null and img.seed() == meta.seed, "real CBT1 record with exact signed seed")
    if img != null:
        var recipe: Dictionary = JSON.parse_string(img.manifest_bytes().get_string_from_utf8())
        _check(recipe.biome_scale == meta.biome_scale and recipe.biome_layout == 2 and recipe.cave_layout == 2
            and recipe.silent_lakes_layout == 1 and recipe.enchanter_layout == 1 and recipe.farm_water_layout == 0, "all generator flags and precise scale round trip")
        _check(img.chunk_blocks(Vector2i(-1, 5)) == a and img.chunk_blocks(Vector2i(0, 5)) == b,
            "two edited chunks across signed seam are byte-exact")
        _check(img.entities_bytes().is_empty() and not recipe.has("player") and not recipe.has("name") and not recipe.has("time_of_day"),
            "decoded projection excludes player, save name, clock and entities")
    meta.player = {"inventory": "OTHER-GEAR"}
    meta.name = "OTHER-SAVE"
    meta.mode = 0
    var alternative := files.duplicate()
    alternative["entities.json"] = '{"fixture":"OTHER-PAYLOAD"}'.to_utf8_buffer()
    alternative["world.json"] = JSON.stringify(meta, "", true, true).to_utf8_buffer()
    _check(Wire.pack_native_files(alternative) == wire, "sensitive data and save mode changes cannot influence wire bytes")
    if wire.size() > Wire.HEADER + 2 * Wire.RECORD:
        _check(Wire.unpack_terrain(wire.slice(0, wire.size() - 1)) == null, "truncated payload rejected")
        _check(Wire.unpack_terrain(wire.slice(0, Wire.HEADER + 1)) == null, "truncated record rejected")
        var bad := wire.duplicate()
        bad.append(0)
        _check(Wire.unpack_terrain(bad) == null, "trailing bytes rejected")
        bad = wire.duplicate()
        bad.encode_u16(20, 256)
        _check(Wire.unpack_terrain(bad) == null, "unknown options rejected")
        bad = wire.duplicate()
        bad.encode_u16(22, Wire.MAX_CHUNKS + 1)
        _check(Wire.unpack_terrain(bad) == null, "record limit checked before decoding")
        bad = wire.duplicate()
        bad.encode_u32(Wire.HEADER + 8, 0xffffffff)
        _check(Wire.unpack_terrain(bad) == null, "overlong length rejected")
        bad = wire.duplicate()
        var second := Wire.HEADER + Wire.RECORD + wire.decode_u32(Wire.HEADER + 8)
        bad.encode_s32(second, -1)
        _check(Wire.unpack_terrain(bad) == null, "duplicate coordinates rejected")
        bad = wire.duplicate()
        bad[Wire.HEADER + Wire.RECORD] = 0
        _check(Wire.unpack_terrain(bad) == null, "embedded invalid CBT1 rejected")
    meta[Wire.BIOME_OVERRIDES] = [["test"]]
    files["world.json"] = JSON.stringify(meta).to_utf8_buffer()
    _check(Wire.pack_native_files(files).is_empty(), "biome override source refused, never silently replaced")
    print("TERRAIN ENVELOPE CHECKS %d/%d" % [passed, tested])
    quit(int(passed != tested))
