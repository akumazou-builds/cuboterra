extends SceneTree

const Snapshot = preload("res://scripts/core/solo_world_snapshot.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
var total := 0


func _initialize() -> void:
    _run.call_deferred()


func check(value: bool, label: String) -> void:
    total += 1
    if not value:
        failures += 1
    print("PASS " if value else "FAIL ", label)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME")
    if not profile.begins_with("/tmp/snapshot-qa-") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("Exact snapshot QA", -490857, Ids.MODE_CREATIVE, 1, 3)
    var path: String = saves.world_path(id)
    var entities := {"snapshot_test": [{"marker": "non-empty"}]}
    check(saves.save_entities(id, entities), "fixture entity file")
    var terrain := PackedByteArray()
    terrain.resize(Storage.VOLUME)
    terrain[58] = Ids.PLANKS
    check(Storage.write_chunk(path, -30, 52, terrain), "fixture chunk far from spawn")
    terrain[74] = Ids.PLANKS
    check(Storage.write_chunk(path, 03, -9, terrain), "fixture second chunk")
    var gathered := Snapshot.capture_closed_solo(saves, id)
    check(gathered.error == OK, "returns usable native checkpoint")
    if gathered.error == OK:
        check(gathered.files.size() == 4 and gathered.bytes > 0, "exact manifest, entity and two chunk files")
        for name: String in gathered.files:
            check(gathered.files[name] == FileAccess.get_file_as_bytes(path.path_join(name)), "byte exact " + name)
        var manifest: Dictionary = JSON.parse_string(gathered.files["world.json"].get_string_from_utf8())
        check(manifest.seed == -490857 and manifest.mode == Ids.MODE_CREATIVE, "same seed and game mode")
        var second := Snapshot.capture_closed_solo(saves, id)
        check(second == gathered, "repeated bounded offline capture is identical")
        var bytes: PackedByteArray = gathered.files["chunks/c.-30.52.chk"]
        bytes[0] = 0
        check(FileAccess.get_file_as_bytes(path.path_join("chunks/c.-30.52.chk"))[0] != 0, "memory-only capture cannot mutate source")
        check(second.files["chunks/c.-30.52.chk"][0] != 0, "capture is independent from new captures")
    check(Snapshot.capture_closed_solo(saves, "../worlds").error != OK, "reject traversal")
    check(Snapshot.capture_closed_solo(saves, saves.create_lan_persistent(1)).error != OK, "reject LAN namespace")
    var raw := FileAccess.get_file_as_bytes(path.path_join("chunks/c.-30.52.chk"))
    var corrupt := FileAccess.open(path.path_join("chunks/c.-30.52.chk"), FileAccess.WRITE)
    corrupt.store_8(0)
    corrupt.close()
    var refused := Snapshot.capture_closed_solo(saves, id)
    check(refused.error != OK and not refused.has("files"), "corrupt chunk rejects complete capture")
    check(FileAccess.get_file_as_bytes(path.path_join("chunks/c.-30.52.chk")) == PackedByteArray([0]), "no source repair or overwrite")
    check(Storage.atomic_write_bytes(path.path_join("chunks/c.-30.52.chk"), raw), "restore fixture only")
    print("SOLO SNAPSHOT CHECKS %d/%d" % [total - failures, total])
    quit(0 if failures == 0 else 1)
