extends SceneTree

const ImageSnapshot = preload("res://scripts/core/solo_snapshot_image.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
var total := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(condition: bool, name: String) -> void:
    total += 1
    failed += int(not condition)
    print("PASS " if condition else "FAIL ", name)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME")
    if not profile.begins_with("/tmp/snapshot-qa-") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var before := DirAccess.get_files_at("user://")
    var dirs := DirAccess.get_directories_at("user://")
    for mode: int in [Ids.MODE_SURVIVAL, Ids.MODE_CREATIVE]:
        var seed_value := -99190 if mode == Ids.MODE_SURVIVAL else 9980174
        var cells := PackedByteArray()
        cells.resize(Storage.VOLUME)
        cells[54] = Ids.PLANKS
        cells[100] = Ids.STONE
        var saved := {"seed": seed_value, "mode": mode, "version": 3, "chunk_format": 1, "weather": {"test": mode}}
        var files := {"world.json": JSON.stringify(saved).to_utf8_buffer()}
        if mode == Ids.MODE_CREATIVE:
            files["entities.json"] = '{"fixture":{"inventory":["marker"]}}'.to_utf8_buffer()
            files["chunks/c.-49.83.chk"] = Storage._encode_cbt1(cells)
        var image = ImageSnapshot.load_native_files(files)
        _check(image != null, "accept fixture for mode %d" % mode)
        if image == null:
            continue
        _check(image.seed() == seed_value and image.mode() == mode, "exact seed and mode")
        _check(image.manifest_bytes() == files["world.json"], "exact manifest bytes")
        _check(image.entities_bytes() == files.get("entities.json", PackedByteArray()), "exact optional entity bytes")
        _check(image.has_chunk(Vector2i(-49, 83)) == (mode == Ids.MODE_CREATIVE), "captured chunk presence")
        _check(image.chunk_blocks(Vector2i(0, 0)).is_empty(), "does not invent missing chunk")
        if mode == Ids.MODE_CREATIVE:
            _check(image.chunk_blocks(Vector2i(-49, 83)) == cells, "whole offscreen native chunk, arbitrary blocks")
            var returned: PackedByteArray = image.chunk_blocks(Vector2i(-49, 83))
            returned[54] = 0
            var source: PackedByteArray = files["world.json"]
            source[0] = 0
            _check(image.chunk_blocks(Vector2i(-49, 83))[54] == Ids.PLANKS and image.manifest_bytes()[0] != 0,
                "mutable snapshots/accessors cannot modify receiver")
    var valid := {"world.json": '{"mode":0,"seed":1,"version":3}'.to_utf8_buffer()}
    for bad: Dictionary in [
        {"../world.json": PackedByteArray([1])}, {"chunks/c.01.2.chk": PackedByteArray([1])},
        {"chunks/c.1.2.chk": PackedByteArray([49, 84, 66, 67])}, {"entities.json": "[]".to_utf8_buffer()},
        {"world.json": '{"mode":0,"seed":1,"version":3,"lan_sandbox":true}'.to_utf8_buffer()},
        {"world.json": '{"mode":0,"seed":1,"version":4,"chunk_format":2,"cbt2_trial":true}'.to_utf8_buffer()},
        {"world.json": '{"mode":3,"seed":1,"version":3}'.to_utf8_buffer()},
        {"world.json": '{"mode":0,"seed":9007199254740992,"version":3}'.to_utf8_buffer()},
    ]:
        var row := valid.duplicate()
        row.merge(bad, true)
        _check(ImageSnapshot.load_native_files(row) == null, "invalid snapshot rejected whole: " + str(bad.keys()))
    _check(before == DirAccess.get_files_at("user://") and dirs == DirAccess.get_directories_at("user://"),
        "receiver creates no guest files or directories")
    print("SOLO RAM IMAGE CHECKS %d/%d" % [total - failed, total])
    quit(0 if failed == 0 else 1)
