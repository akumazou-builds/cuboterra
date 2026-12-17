extends SceneTree
## Persistence seam through real world/worker, not a scene/menu playtest.
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const OLD_KEY := Vector2i(-3, 1)
const NEW_KEY := Vector2i(-2, 1)
const DAMAGED_KEY := Vector2i(-1, 1)
const OLD_ONLY_KEY := Vector2i(0, 1)
const PROTECTED_POS := 120
const SAVED_EDIT_Y := 70
const NO_EDIT_Y := 85
var failed := 0
var count := 0
var world_dir := "user://cbt2_worker_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    count += 1
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _path(key: Vector2i) -> String:
    return Storage.chunk_path(world_dir, key.x, key.y)


func _world(format_number: int = 1):
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    if format_number == 1:
        world.setup(SEED, world_dir, 2, false)
    else:
        world.setup(SEED, world_dir, 2, false, 1.0, false, 0, format_number)
    world._last_focus_chunk = NEW_KEY
    return world


func _load_worker(world, key: Vector2i):
    var chunk := Chunk.new(key.x, key.y)
    world.chunks[key] = chunk
    world._start_gen_job(key, chunk)
    var job_id: int = world._task_ids.back()
    for i in range(200):
        if WorkerThreadPool.is_task_completed(job_id):
            world._reap_tasks()
            world._integrate_results(100000)
            return chunk
        await create_timer(0.003).timeout
    return null


func _write(key: Vector2i, blocks: PackedByteArray, mode: int) -> bool:
    return Storage.write_chunk(world_dir, key.x, key.y, blocks, mode)


func _read(key: Vector2i, opt_in: bool = false) -> Dictionary:
    return Storage.read_checked(world_dir, key.x, key.y, opt_in)


func _at(world, key: Vector2i, y: int) -> int:
    return world.get_block(key.x * 16, y, key.y * 16)


func _edit(world, key: Vector2i, y: int, id: int) -> bool:
    return world.set_block(key.x * 16, y, key.y * 16, id)


func _finish(worlds: Array) -> void:
    for world in worlds:
        world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("World/worker CBT2: %d verificações, %d falhas" % [count, failed])
    quit(int(failed != 0))


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        _check(false, "requires disposable XDG_DATA_HOME")
        quit(1)
        return
    var marker := PackedByteArray()
    marker.resize(Storage.VOLUME)
    marker[PROTECTED_POS << 8] = Ids.STONE
    _check(_write(OLD_KEY, marker, 1), "staged CBT1 in mixed terrain")
    _check(_write(NEW_KEY, marker, 2), "staged CBT2 in mixed terrain")
    _check(_write(DAMAGED_KEY, marker, 2), "staged CBT2 for truncation fixture")
    var bad := FileAccess.get_file_as_bytes(_path(DAMAGED_KEY))
    bad.resize(bad.size() - 1)
    _check(Storage.atomic_write_bytes(_path(DAMAGED_KEY), bad), "staged truncated CBT2 bytes")

    var v2 = _world(2)
    var old = await _load_worker(v2, OLD_KEY)
    var current = await _load_worker(v2, NEW_KEY)
    var damaged = await _load_worker(v2, DAMAGED_KEY)
    _check(old != null and current != null and damaged != null, "three real worker requests integrated")
    if old == null or current == null or damaged == null:
        await _finish([v2])
        return
    _check(old.storage_error == OK and old.simulating and _at(v2, OLD_KEY, PROTECTED_POS) == Ids.STONE, "CBT2 world loads legacy CBT1 voxel")
    _check(current.storage_error == OK and current.simulating and _at(v2, NEW_KEY, PROTECTED_POS) == Ids.STONE, "CBT2 world loads opted-in CBT2 voxel")
    _check(not v2.sky_exposed(NEW_KEY.x * 16, PROTECTED_POS - 1, NEW_KEY.y * 16), "recomputed height and shadow from loaded CBT2")
    _check(damaged.storage_error == ERR_FILE_CORRUPT and not damaged.simulating and not _edit(v2, DAMAGED_KEY, NO_EDIT_Y, Ids.BRICKS), "truncated CBT2 protected against editing and simulation")
    _check(v2.save_modified_chunks() == 0 and FileAccess.get_file_as_bytes(_path(DAMAGED_KEY)) == bad, "truncated source preserved on save")
    _check(_read(OLD_KEY, true).format == 1, "loading did not migrate an untouched CBT1 file")
    _check(_edit(v2, NEW_KEY, SAVED_EDIT_Y, Ids.BRICKS) and v2.save_modified_chunks() == 1 and _read(NEW_KEY, true).format == 2, "world explicit save uses opted-in format")
    _check(_read(NEW_KEY, true).blocks[SAVED_EDIT_Y << 8] == Ids.BRICKS, "CBT2 explicit save retained edited voxel")
    _check(_edit(v2, OLD_KEY, SAVED_EDIT_Y, Ids.COBBLE), "loaded CBT1 edited in explicit CBT2 world")
    v2._unload_chunk(OLD_KEY)
    var migrated := _read(OLD_KEY, true)
    _check(not v2.chunks.has(OLD_KEY) and migrated.format == 2 and migrated.blocks[SAVED_EDIT_Y << 8] == Ids.COBBLE, "unload writes CBT2 only for edited chunk")
    var reloaded = await _load_worker(v2, OLD_KEY)
    _check(reloaded != null and reloaded.storage_error == OK and _at(v2, OLD_KEY, SAVED_EDIT_Y) == Ids.COBBLE, "worker reads edited CBT2 on later reload")

    var v1 = _world()
    var denied = await _load_worker(v1, NEW_KEY)
    _check(denied != null and denied.storage_error == ERR_FILE_UNRECOGNIZED and not denied.simulating, "default setup did not opt in to CBT2")
    var fresh = await _load_worker(v1, OLD_ONLY_KEY)
    _check(fresh != null and fresh.storage_error == OK and _edit(v1, OLD_ONLY_KEY, SAVED_EDIT_Y, Ids.COBBLE), "default missing chunk remains editable")
    v1._unload_chunk(OLD_ONLY_KEY)
    _check(_read(OLD_ONLY_KEY, true).format == 1, "default world unload uses CBT1")

    # A valid chunk was already in memory when its disk file changed.
    # Failed save/unload must preserve both the target and the pending edit.
    _check(_edit(v2, OLD_KEY, NO_EDIT_Y, Ids.SNOW), "edit pending before corrupt replacement")
    _check(Storage.atomic_write_bytes(_path(OLD_KEY), bad), "simulate target changed after worker loaded")
    _check(v2.save_modified_chunks() == 0 and v2.has_unsaved_chunks(), "failed explicit save retains pending edit")
    v2._unload_chunk(OLD_KEY)
    _check(v2.chunks.has(OLD_KEY) and _at(v2, OLD_KEY, NO_EDIT_Y) == Ids.SNOW
        and FileAccess.get_file_as_bytes(_path(OLD_KEY)) == bad, "failed unload keeps modified world and preserves changed disk target")
    await _finish([v1, v2])
