extends RefCounted
## Host-only storage stage. No listener or game scene is opened here.
## The immutable terrain is the redacted envelope; later LAN edits use a separate journal.
## Version 5 deliberately fails closed in builds that cannot install the terrain base.

const Saves = preload("res://scripts/core/save_manager.gd")
const Envelope = preload("res://scripts/core/terrain_snapshot_envelope.gd")


static func create(saves: Node, seed: int, baseline: PackedByteArray) -> String:
    var image = Envelope.unpack_terrain(baseline)
    if image == null or image.seed() != seed:
        return ""
    var home := DirAccess.open("user://")
    if home == null or home.is_link(Saves.LAN_DIR.get_file()):
        return ""
    var journal: PackedByteArray = saves._encode_lan_state(seed, PackedInt32Array(), {})
    var digest := _digest(baseline)
    if journal.is_empty() or digest.is_empty():
        return ""
    var meta: Dictionary = saves._new_lan_meta("Mundo compartilhado", seed)
    meta["version"] = Saves.LAN_PUBLISHED_VERSION
    meta["lan_persistent"] = true
    meta["lan_baseline_digest"] = digest
    return saves._create_isolated_world(Saves.LAN_DIR, Saves.LAN_ID_PREFIX, meta, journal, baseline)


## null = not a published save, mismatched metadata, or corrupt/missing baseline.
## Caller must stop startup on null for a manifest that declares a published save.
static func read(saves: Node, id: String) -> Variant:
    var folder: DirAccess = saves._lan_directory(id)
    if folder == null or folder.is_link(Saves.LAN_PUBLISHED_TERRAIN_FILE):
        return null
    var meta: Dictionary = saves._lan_persistent_meta(id)
    if int(meta.get("version", 0)) != Saves.LAN_PUBLISHED_VERSION:
        return null
    var file := FileAccess.open(saves.world_path(id).path_join(Saves.LAN_PUBLISHED_TERRAIN_FILE), FileAccess.READ)
    if file == null:
        return null
    var size := file.get_length()
    if size < Envelope.HEADER or size > Envelope.MAX_BYTES:
        return null
    var baseline := file.get_buffer(size)
    if baseline.size() != size or _digest(baseline) != meta.lan_baseline_digest:
        return null
    var image = Envelope.unpack_terrain(baseline)
    if image == null or image.seed() != int(meta.seed):
        return null
    return {"wire": baseline, "image": image}


static func _digest(bytes: PackedByteArray) -> String:
    var integrity := HashingContext.new()
    if integrity.start(HashingContext.HASH_SHA256) != OK or integrity.update(bytes) != OK:
        return ""
    return integrity.finish().hex_encode()
