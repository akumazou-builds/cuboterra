extends SceneTree

const Store = preload("res://scripts/core/lan_published_terrain_store.gd")
const Capture = preload("res://scripts/core/solo_world_snapshot.gd")
const Envelope = preload("res://scripts/core/terrain_snapshot_envelope.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Ids = preload("res://scripts/core/ids.gd")

var passed := 0
var total := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(success: bool, label: String) -> void:
    total += 1
    passed += int(success)
    print("PASS " if success else "FAIL ", label)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME")
    if not profile.begins_with("/tmp/publish-store-qa.") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var game := root.get_node("Game")
    var seed := 80221
    var solo: String = saves.create_world("PRIVATE_SOURCE_LABEL", seed, Ids.MODE_CREATIVE, 0, 4, 1.25)
    var solo_path: String = saves.world_path(solo)
    var cells := PackedByteArray()
    cells.resize(Storage.VOLUME)
    cells[17] = Ids.STONE
    _check(Storage.atomic_write_bytes(solo_path.path_join("chunks/c.-1.0.chk"), Storage._encode_cbt1(cells)), "fixture placed chunk")
    _check(Storage.atomic_write_bytes(solo_path.path_join("entities.json"), '{"private":"NOT_TRANSMITTED"}'.to_utf8_buffer()), "fixture private entities")
    var original: Dictionary = Capture.capture_closed_solo(saves, solo)
    var wire := Envelope.pack_native_files(original.get("files", {}))
    _check(not wire.is_empty() and not wire.get_string_from_ascii().contains("PRIVATE_SOURCE_LABEL") \
        and not wire.get_string_from_ascii().contains("NOT_TRANSMITTED"), "redacted envelope only")
    _check(Store.create(saves, seed + 1, wire).is_empty() and Store.create(saves, seed, wire.slice(0, 11)).is_empty()
        and not DirAccess.dir_exists_absolute(Saves.LAN_DIR), "invalid terrain cannot create any destination")
    var published := Store.create(saves, seed, wire)
    var read: Variant = Store.read(saves, published)
    _check(not published.is_empty() and published != solo and read is Dictionary, "reopen isolated published copy")
    if not read is Dictionary:
        quit(1)
        return
    var published_path: String = saves.world_path(published)
    _check(read.wire == wire and read.image.chunk_blocks(Vector2i(-1, 0)) == cells, "terrain reopen keeps exact bytes and cells")
    _check(int(saves.load_meta(published).version) == Saves.LAN_PUBLISHED_VERSION and
        FileAccess.get_file_as_bytes(published_path.path_join("world.json.bak")) ==
        FileAccess.get_file_as_bytes(published_path.path_join("world.json")), "both manifests use compatibility guard")
    var listed: Array = saves.list_lan_persistent()
    _check(listed.size() == 1 and listed[0].id == published and listed[0].published, "host picker can distinguish the terrain copy")
    _check(saves.load_lan_state(published) == {"edits": PackedInt32Array(), "players": {}}, "host journal opens empty")
    var edits := PackedInt32Array([-1, 71, 0, Ids.PLANKS])
    _check(saves.save_lan_state(published, edits, {}) and saves.load_lan_edits(published) == edits and
        FileAccess.get_file_as_bytes(published_path.path_join(Saves.LAN_PUBLISHED_TERRAIN_FILE)) == wire,
        "host journal changes independently; immutable base retained")
    var changed := wire.duplicate()
    changed.encode_double(12, 1.0)
    _check(Envelope.unpack_terrain(changed) != null and
        Storage.atomic_write_bytes(published_path.path_join(Saves.LAN_PUBLISHED_TERRAIN_FILE), changed) and
        Store.read(saves, published) == null, "different but valid same-size terrain is not substituted")
    _check(Storage.atomic_write_bytes(published_path.path_join(Saves.LAN_PUBLISHED_TERRAIN_FILE), wire.slice(0, 23))
        and Store.read(saves, published) == null, "truncated baseline never falls back to seed")
    _check(DirAccess.remove_absolute(published_path.path_join(Saves.LAN_PUBLISHED_TERRAIN_FILE)) == OK
        and Store.read(saves, published) == null, "missing baseline never falls back to seed")
    _check(game.host_lan_persistent(seed, 28683, "127.0.0.1", 2, published) == ERR_FILE_CORRUPT and
        not game.lan_active(), "reopening without a valid base fails before listener startup")
    var normal: String = saves.create_lan_persistent(seed)
    _check(not normal.is_empty() and Store.read(saves, normal) == null and
        int(saves.load_meta(normal).version) == Saves.DEFAULT_SAVE_VERSION and saves.load_lan_state(normal) != null,
        "ordinary LAN format unchanged")
    _check(Capture.capture_closed_solo(saves, solo) == original and not FileAccess.file_exists(published_path.path_join("entities.json")),
        "source unchanged; private state absent in destination")
    print("PUBLISHED TERRAIN STORE CHECKS %d/%d" % [passed, total])
    quit(0 if passed == total else 1)
