extends SceneTree
## Full scene fixture for opt-in CBT2 with disposable Linux/XDG worlds.
## The test constructs a small bridge, walks across the real negative chunk
## edge, and only teleports to exercise unloading/return via the normal streamer.
const Ids = preload("res://scripts/core/ids.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const LEGACY_MAGIC := 0x43425431
const TRIAL_MAGIC := 0x43425432
const SEED := 1557406479
const LEFT := Vector2i(-2, 0)
const RIGHT := Vector2i(-1, 0)
const UNTOUCHED := Vector2i(-2, 1)
const CORRUPT := Vector2i(-1, 1)
const UNKNOWN := Vector2i(-2, -1)
const START := Vector3(-18.5, 110.001, 8.5)
const LEFT_MARK := Vector3i(-17, 112, 9)
const RIGHT_MARK := Vector3i(-16, 112, 9)
const HIGH_MARK := Vector3i(-15, 117, 10)
const BAD_MARK := Vector3i(-16, 118, 16)
const UNKNOWN_MARK := Vector3i(-17, 118, -1)

var failures := 0
var game
var saves
var flow
var normal_dir := ""
var trial_dir := ""
var normal_bytes := PackedByteArray()
var untouched_bytes := PackedByteArray()
var corrupt_bytes := PackedByteArray()
var unknown_bytes := PackedByteArray()


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
    return ok


func location(dir: String, key: Vector2i) -> String:
    return Storage.chunk_path(dir, key.x, key.y)


func file_bytes(dir: String, key: Vector2i) -> PackedByteArray:
    return FileAccess.get_file_as_bytes(location(dir, key))


func inspect(dir: String, key: Vector2i, allow_cbt2: bool) -> Dictionary:
    return Storage.read_checked(dir, key.x, key.y, allow_cbt2)


func write_fixture(dir: String, key: Vector2i, blocks: PackedByteArray, format: int) -> bool:
    return Storage.write_chunk(dir, key.x, key.y, blocks, format)


func offset(cell: Vector3i) -> int:
    return (cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)


func make_voxels(key: Vector2i) -> PackedByteArray:
    var raw := PackedByteArray()
    raw.resize(Chunk.VOLUME)
    if key in [LEFT, RIGHT, UNTOUCHED]:
        # Seal the synthetic air volume from the generated world's groundwater.
        # The only opening connects the two staged chunks at the bridge height.
        for y: int in Chunk.HEIGHT:
            for z: int in Chunk.SIZE:
                for x: int in Chunk.SIZE:
                    if x not in [0, Chunk.SIZE - 1] and z not in [0, Chunk.SIZE - 1]:
                        continue
                    var bridge := z == 8 and y in [110, 111, 112] and (
                        (key == LEFT and x == Chunk.SIZE - 1) or (key == RIGHT and x == 0))
                    if not bridge:
                        raw[x + (z << 4) + (y << 8)] = Ids.STONE
    if key in [LEFT, RIGHT]:
        for x: int in range(key.x * Chunk.SIZE, (key.x + 1) * Chunk.SIZE):
            raw[offset(Vector3i(x, 109, 8))] = Ids.COBBLE
        if key == LEFT:
            raw[offset(LEFT_MARK)] = Ids.COBBLE
        else:
            raw[offset(RIGHT_MARK)] = Ids.BRICKS
            raw[offset(HIGH_MARK)] = Ids.COBBLE
    return raw


func size_format(dir: String, key: Vector2i, expected: int) -> bool:
    var raw := file_bytes(dir, key)
    var magic := TRIAL_MAGIC if expected == 2 else LEGACY_MAGIC
    var decoded := inspect(dir, key, expected == 2)
    return raw.size() >= 4 and raw.decode_u32(0) == magic and decoded.error == OK \
        and decoded.format == expected and decoded.blocks.size() == Chunk.VOLUME


func meta_file(dir: String, name: String) -> Dictionary:
    var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + name))
    return raw if raw is Dictionary else {}


func move_spawn(id: String) -> bool:
    var meta: Dictionary = saves.load_meta(id)
    if meta.is_empty():
        return false
    meta["player"] = {"pos": [START.x, START.y, START.z]}
    return saves.save_meta(id, meta)


func start(id: String) -> bool:
    if not check(flow.start_world(id), "normal Game.start_world accepts explicit id"):
        return false
    await scene_changed
    game = current_scene
    for i in 1800:
        if game.started:
            return true
        await physics_frame
    return check(false, "world started before deadline")


func close_scene() -> void:
    game._leave_to_menu()
    await scene_changed
    game = null


func wait_chunks(keys: Array, resident: bool) -> bool:
    for i in 1800:
        var matched := true
        for key: Vector2i in keys:
            var chunk = game.world.chunks.get(key)
            if resident:
                matched = matched and chunk != null and chunk.state == 1
            else:
                matched = matched and chunk == null
        if matched:
            return true
        await physics_frame
    return false


func world_block(cell: Vector3i) -> int:
    return game.world.get_block(cell.x, cell.y, cell.z)


func set_block(cell: Vector3i, id: int) -> bool:
    return game.world.set_block(cell.x, cell.y, cell.z, id)


func walk_to_neighbor() -> bool:
    game.player.rotation.y = -PI * 0.5
    Input.action_press("move_forward")
    for i in 180:
        await physics_frame
        if game.player.global_position.x >= -15.6:
            break
    Input.action_release("move_forward")
    var here: Vector3 = game.player.global_position
    return (floori(here.x) >> 4) == RIGHT.x and absf(here.y - START.y) < 0.1 and not game.stats.dead


func prove_bad_chunks(label: String) -> void:
    var bad = game.world.chunks.get(CORRUPT)
    var future = game.world.chunks.get(UNKNOWN)
    check(bad != null and bad.storage_error == ERR_FILE_CORRUPT and not bad.modified and not bad.simulating,
        label + ": corrupt CBT2 loads only as protected provisional terrain")
    check(future != null and future.storage_error == ERR_FILE_UNRECOGNIZED and not future.modified and not future.simulating,
        label + ": unknown format is not editable or simulated")
    check(not set_block(BAD_MARK, Ids.BRICKS) and not set_block(UNKNOWN_MARK, Ids.BRICKS),
        label + ": ordinary block edit rejects protected chunks")


func unchanged_protected(label: String) -> void:
    check(file_bytes(trial_dir, CORRUPT) == corrupt_bytes and file_bytes(trial_dir, UNKNOWN) == unknown_bytes,
        label + ": both original unreadable files are byte-for-byte unchanged")


func run_normal() -> bool:
    var id: String = saves.create_world("CBT2 QA", SEED, 0, 2, 2)
    if not check(not id.is_empty(), "normal world created"):
        return false
    normal_dir = saves.world_path(id)
    var meta: Dictionary = saves.load_meta(id)
    check(int(meta.get("version", 0)) == 3 and int(meta.get("chunk_format", 1)) == 1 and not bool(meta.get("cbt2_trial", false)),
        "ordinary world uses v3 metadata without CBT2 opt-in")
    if not check(write_fixture(normal_dir, LEFT, make_voxels(LEFT), 1) and move_spawn(id), "normal fixture bridge and spawn saved"):
        return false
    if not await start(id):
        return false
    check(world_block(LEFT_MARK) == Ids.COBBLE, "ordinary GameWorld reads existing CBT1")
    check(set_block(LEFT_MARK, Ids.POLISHED_STONE) and game.save_game(), "ordinary GameWorld saves edit on the negative border")
    check(size_format(normal_dir, LEFT, 1) and inspect(normal_dir, LEFT, false).blocks[offset(LEFT_MARK)] == Ids.POLISHED_STONE,
        "ordinary writer still produces CBT1 with the edit intact")
    check(int(meta_file(normal_dir, "world.json.bak").get("version", 0)) == 3, "ordinary fallback metadata remains v3")
    await close_scene()
    normal_bytes = file_bytes(normal_dir, LEFT)
    return true


func setup_trial() -> String:
    var id: String = saves.create_cbt2_trial_world("CBT2 QA", SEED, 0, 2, 2)
    if not check(not id.is_empty(), "CBT2 trial created by explicit entry point"):
        return ""
    trial_dir = saves.world_path(id)
    var meta: Dictionary = saves.load_meta(id)
    check(int(meta.get("version", 0)) == 4 and int(meta.get("chunk_format", 0)) == 2 and bool(meta.get("cbt2_trial", false)),
        "trial metadata is explicit v4 CBT2 opt-in")
    var listed := false
    for entry: Dictionary in saves.list_worlds():
        listed = listed or str(entry.get("id", "")) == id
    check(not listed and trial_dir.get_base_dir() != normal_dir.get_base_dir(), "trial uses a separate namespace and is absent from ordinary world list")
    if not check(write_fixture(trial_dir, LEFT, make_voxels(LEFT), 1)
            and write_fixture(trial_dir, RIGHT, make_voxels(RIGHT), 2)
            and write_fixture(trial_dir, UNTOUCHED, make_voxels(UNTOUCHED), 1)
            and write_fixture(trial_dir, CORRUPT, make_voxels(CORRUPT), 2)
            and move_spawn(id), "mixed CBT1 and CBT2 chunks staged and trial spawn saved"):
        return ""
    untouched_bytes = file_bytes(trial_dir, UNTOUCHED)
    corrupt_bytes = file_bytes(trial_dir, CORRUPT)
    corrupt_bytes[corrupt_bytes.size() - 1] = corrupt_bytes[corrupt_bytes.size() - 1] ^ 0xff
    unknown_bytes.resize(32)
    unknown_bytes.encode_u32(0, 0x4342547E)
    unknown_bytes[9] = 0x79
    if not check(Storage.atomic_write_bytes(location(trial_dir, CORRUPT), corrupt_bytes)
            and Storage.atomic_write_bytes(location(trial_dir, UNKNOWN), unknown_bytes), "corrupt payload and unknown magic staged only in the disposable trial"):
        return ""
    check(inspect(trial_dir, RIGHT, false).error == ERR_FILE_UNRECOGNIZED
            and size_format(trial_dir, RIGHT, 2) and size_format(trial_dir, LEFT, 1),
        "non-opted reader refuses CBT2 while opted reader accepts mixed data")
    return id


func run_trial() -> void:
    var id := setup_trial()
    if id.is_empty() or not await start(id):
        return
    var keys := [LEFT, RIGHT, UNTOUCHED, CORRUPT, UNKNOWN]
    if not check(await wait_chunks(keys, true), "mixed, corrupt and unknown chunks all reached the GameWorld"):
        return
    check(world_block(LEFT_MARK) == Ids.COBBLE and world_block(RIGHT_MARK) == Ids.BRICKS,
        "player scene loads both CBT1 and CBT2 marker voxels")
    check(game.world.is_simulation_active(LEFT_MARK.x, LEFT_MARK.z) and game.world.is_simulation_active(RIGHT_MARK.x, RIGHT_MARK.z),
        "both valid chunks simulate normally")
    check(world_block(HIGH_MARK) == Ids.COBBLE and not game.world.sky_exposed(HIGH_MARK.x, HIGH_MARK.y - 1, HIGH_MARK.z),
        "CBT2 chunk rebuilds sky obstruction from stored blocks")
    prove_bad_chunks("before save")
    var left = game.world.chunks[LEFT]
    var edit_ok := set_block(LEFT_MARK, Ids.BRICKS)
    var left_snapshot: PackedByteArray = left.blocks.duplicate()
    check(edit_ok and game.save_game(), "ordinary save in the trial records a real edit")
    check(size_format(trial_dir, LEFT, 2) and inspect(trial_dir, LEFT, true).blocks == left_snapshot,
        "edited CBT1 border chunk becomes CBT2, retaining all voxel bytes")
    check(file_bytes(trial_dir, UNTOUCHED) == untouched_bytes and size_format(trial_dir, UNTOUCHED, 1),
        "unedited CBT1 neighbor stays byte-identical: no background conversion")
    unchanged_protected("manual save")
    check(await walk_to_neighbor(), "normal controller walks from x=-17 to x=-16 across the negative chunk edge")
    var right = game.world.chunks[RIGHT]
    check(set_block(RIGHT_MARK, Ids.POLISHED_STONE) and right.modified, "edit on the CBT2 side awaits chunk unload")
    var right_snapshot: PackedByteArray = right.blocks.duplicate()
    var come_back: Vector3 = game.player.global_position
    game.player.frozen = true
    game.player.teleport(Vector3(1024.5, 124.0, 1024.5))
    check(await wait_chunks(keys, false), "normal focus movement evicts both valid and protected chunks")
    check(size_format(trial_dir, RIGHT, 2) and inspect(trial_dir, RIGHT, true).blocks == right_snapshot,
        "unsaved edit flushes as CBT2 during chunk unload, retaining all voxel bytes")
    unchanged_protected("unload")
    game.player.teleport(come_back)
    if not check(await wait_chunks(keys, true), "return to border reloads both formats and protected chunks"):
        return
    game.player.frozen = false
    check(game.world.chunks[LEFT].blocks == left_snapshot and game.world.chunks[RIGHT].blocks == right_snapshot,
        "reloaded runtime chunks match both complete pre-unload voxel snapshots")
    prove_bad_chunks("after unload and return")
    check(game.save_game(), "trial metadata can be saved after returning")
    check(int(meta_file(trial_dir, "world.json.bak").get("version", 0)) == 4,
        "trial backup metadata cannot masquerade as a legacy world")
    await close_scene()
    if not await start(id):
        return
    if not check(await wait_chunks(keys, true), "reopened trial restored the border"):
        return
    check(world_block(LEFT_MARK) == Ids.BRICKS and world_block(RIGHT_MARK) == Ids.POLISHED_STONE,
        "both boundary edits survive closing to menu and reopening the trial")
    check(game.world.chunks[LEFT].blocks == left_snapshot and game.world.chunks[RIGHT].blocks == right_snapshot,
        "after reopen full voxel payloads still match both snapshots")
    prove_bad_chunks("after menu reopen")
    await close_scene()
    unchanged_protected("menu reopen and save again")
    check(file_bytes(trial_dir, UNTOUCHED) == untouched_bytes, "untouched legacy trial payload stays byte-identical throughout")
    check(file_bytes(normal_dir, LEFT) == normal_bytes and size_format(normal_dir, LEFT, 1),
        "all trial actions leave the ordinary world's bytes and format unchanged")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use a fresh temporary XDG_DATA_HOME under /tmp; never run against real saves.")
        quit(1)
        return
    saves = root.get_node("SaveManager")
    flow = root.get_node("Game")
    if await run_normal():
        await run_trial()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("CBT2 trial integrated failures: ", failures)
    quit(int(failures != 0))
