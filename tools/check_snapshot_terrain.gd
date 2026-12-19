extends SceneTree

const RamTerrainImage = preload("res://scripts/core/solo_snapshot_image.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const GenJob = preload("res://scripts/voxel/gen_job.gd")
const Results = preload("res://scripts/voxel/chunk_results.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
var total := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(value: bool, label: String) -> void:
    total += 1
    failures += int(not value)
    print("PASS " if value else "FAIL ", label)


func _load(world, coords: Array[Vector2i]) -> void:
    for key in coords:
        var chunk := Chunk.new(key.x, key.y)
        world.chunks[key] = chunk
        world._start_gen_job(key, chunk)
    var start := Time.get_ticks_msec()
    while world._gen_inflight > 0 and Time.get_ticks_msec() - start < 5000:
        await process_frame
        world._reap_tasks()
        world._integrate_results(100000)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME")
    if not profile.begins_with("/tmp/snapshot-qa-") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var before := DirAccess.get_directories_at("user://")
    var cells := PackedByteArray()
    cells.resize(Storage.VOLUME)
    var meta := {"version": 3, "seed": 876, "mode": 0, "biome_layout": 2, "biome_scale": 1.25,
        "cave_layout": 2, "enchanter_layout": 1, "farm_water_layout": 1, "silent_lakes_layout": 1}
    var terrain := {"world.json": JSON.stringify(meta).to_utf8_buffer()}
    var floor_y := 18
    cells.fill(Ids.BEDROCK)
    cells[15 + (floor_y << 8)] = Ids.STONE
    terrain["chunks/c.-1.0.chk"] = Storage._encode_cbt1(cells)
    cells[0 + (floor_y << 8)] = Ids.AIR
    terrain["chunks/c.0.0.chk"] = Storage._encode_cbt1(cells)
    var img := RamTerrainImage.load_native_files(terrain) as RamTerrainImage
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    w.setup(876, "", 2, false, 1.25, false, 2, 1, 1, 1, 1)
    w.set_process(false)
    _check(not w.install_ram_terrain_image(img), "requires the non-saving runtime")
    _check(w.apply_lan_edits(PackedInt32Array()), "attach empty runtime overlay without networking")
    meta["enchanter_layout"] = 0
    terrain["world.json"] = JSON.stringify(meta).to_utf8_buffer()
    _check(not w.install_ram_terrain_image(RamTerrainImage.load_native_files(terrain) as RamTerrainImage),
        "mismatched original generator flag refuses install")
    _check(w.install_ram_terrain_image(img) and not w.install_ram_terrain_image(img), "image installs once before streaming")
    var left := Vector2i(-1, 0)
    var right := Vector2i(0, 0)
    var fresh := Vector2i(1, 0)
    await _load(w, [left, right, fresh])
    _check(w.get_block(-1, floor_y, 0) == Ids.STONE and w.is_solid(-1, floor_y, 0)
        and w.collision_height(-1, floor_y, 0) == 1.0, "native added wall is solid at negative chunk seam")
    _check(w.get_block(0, floor_y, 0) == Ids.AIR and not w.is_solid(0, floor_y, 0)
        and w.collision_height(0, floor_y, 0) == 0.0, "native excavated cell is open directly across seam")
    var generated := Chunk.new(fresh.x, fresh.y)
    w.generator.generate_chunk(generated)
    _check(w.chunks[fresh].blocks == generated.blocks, "unsaved neighbor uses matching original generator")
    w._unload_chunk(left)
    w._unload_chunk(right)
    _check(not w.chunks.has(left) and not w.chunks.has(right), "both native chunks really unload")
    await _load(w, [left, right])
    _check(w.is_solid(-1, floor_y, 0) and not w.is_solid(0, floor_y, 0), "revisiting restores seam collision from RAM")
    var invalid := GenJob.new()
    invalid.has_ram_chunk = true
    invalid.results = Results.new()
    invalid.run()
    _check(invalid.finished and invalid.results.take_all()[0].get("invalid_ram") == true, "invalid present chunk never falls back to generation")
    _check(w.world_dir.is_empty() and not w.has_unsaved_chunks() and before == DirAccess.get_directories_at("user://"),
        "no guest persistence or save files")
    w.queue_free()
    await process_frame
    print("SNAPSHOT TERRAIN CHECKS %d/%d" % [total - failures, total])
    quit(0 if failures == 0 else 1)
