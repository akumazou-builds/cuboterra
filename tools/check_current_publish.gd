extends SceneTree

const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const SCALE := 1.25
const LEFT := Vector2i(-1, 0)
const RIGHT := Vector2i(0, 0)
const NEIGHBOR := Vector2i(1, 0)
const SEED := 1557406479
const ADDRESS := "127.0.0.1"
var folder := ""
var port := 0
var manager: Node
var saves: Node
var lan: Node
var count := 0


func _initialize() -> void:
    _run.call_deferred()


func _mark(name: String, value: String = "ok") -> bool:
    return Storage.atomic_write_bytes(folder.path_join(name), value.to_utf8_buffer())


func _has(name: String) -> bool:
    return FileAccess.file_exists(folder.path_join(name))


func _wait(probe: Callable) -> bool:
    var until := Time.get_ticks_msec() + 25000
    while Time.get_ticks_msec() < until and not _has("failed"):
        if probe.call():
            return true
        await process_frame
    return false


func _check(ok: bool, label: String) -> bool:
    count += int(ok)
    print("PASS " if ok else "FAIL ", label)
    if not ok:
        _mark("failed", label)
    return ok


func _world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("/game_world.tscn") and current_scene.started


func _menu() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("/main_menu.tscn") and not manager.lan_active()


func _press(action: StringName) -> void:
    var input_event := InputEventAction.new()
    input_event.action = action
    input_event.pressed = true
    root.push_input(input_event)
    var released := input_event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, command: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    if not game.chat.visible:
        return ""
    game.chat.input.text = command
    game.chat.input.text_submitted.emit(game.chat.input.text)
    return game.chat._entries.back()


func _submit_raw(game: Node, command: String) -> void:
    if not game.chat.visible:
        _press("command_chat")
    game.chat.input.text_submitted.emit(command)


func _fingerprint(path: String) -> Dictionary:
    var contents := {}
    for item: String in DirAccess.get_files_at(path):
        var absolute := path.path_join(item)
        contents[absolute] = FileAccess.get_sha256(absolute)
    for item: String in DirAccess.get_directories_at(path):
        contents.merge(_fingerprint(path.path_join(item)))
    return contents


func _generate(key: Vector2i, published: bool) -> PackedByteArray:
    var terrain := Terrain.new(SEED, SCALE if published else 1.0, false, 2, 1, int(published), int(published))
    var ch := Chunk.new(key.x, key.y)
    terrain.generate_chunk(ch)
    return ch.blocks


func _fixture(path: String) -> Dictionary:
    var l := _generate(LEFT, true)
    var r := _generate(RIGHT, true)
    var add := Vector3i(-1, -1, 0)
    var remove := Vector3i(0, -1, 0)
    for z: int in range(1, 15):
        for y: int in range(10, 100):
            var offset := (z << 4) + (y << 8)
            if add.y == -1 and l[15 + offset] == Ids.AIR:
                add = Vector3i(-1, y, z)
            if remove.y == -1 and r[offset] != Ids.BEDROCK and Blocks.is_solid_block(r[offset]):
                remove = Vector3i(0, y, z)
            if add.y != -1 and remove.y != -1:
                break
        if add.y != -1 and remove.y != -1:
            break
    if add.y < 0 or remove.y < 0:
        return {}
    l[15 + (add.z << 4) + (add.y << 8)] = Ids.BRICKS
    r[(remove.z << 4) + (remove.y << 8)] = Ids.AIR
    if not Storage.write_chunk(path, LEFT.x, LEFT.y, l) or not Storage.write_chunk(path, RIGHT.x, RIGHT.y, r):
        return {}
    return {"add": [add.x, add.y, add.z], "remove": [remove.x, remove.y, remove.z]}


func _chunk_ready(world: Node, key: Vector2i) -> bool:
    var ch = world.chunks.get(key)
    return ch != null and ch.state == 1 and not ch.surface_only and ch.storage_error == OK


func _relocate_for_test(game: Node) -> void:
    # A scoped QA reposition only: it drives ordinary streaming, not saves or RPC contents.
    game.player.global_position = Vector3(1.2, 80.0, 7.2)
    game.player.rotation.y = 0.0


func _world_behavior(game: Node, published: bool, witness: Dictionary) -> bool:
    var world: Node = game.world
    _relocate_for_test(game)
    if not _check(await _wait(func(): return _chunk_ready(world, LEFT) and _chunk_ready(world, RIGHT) and _chunk_ready(world, NEIGHBOR)),
        "streaming reaches both seam chunks and an unsaved neighbor"):
        return false
    var add := Vector3i(witness.add[0], witness.add[1], witness.add[2])
    var remove := Vector3i(witness.remove[0], witness.remove[1], witness.remove[2])
    if published:
        if not _check(is_equal_approx(world.biome_scale, SCALE) and not world.legacy_biomes and world.cave_layout == 2
            and world.generator.silent_lakes_layout == 1 and world.generator.enchanter_layout == 1 and world.generator.farm_water_layout == 1,
            "published scene uses every frozen solo generator flag"):
            return false
        if not _check(world.get_block(add.x, add.y, add.z) == Ids.BRICKS and world.collision_height(add.x, add.y, add.z) == 1.0
            and world.get_block(remove.x, remove.y, remove.z) == Ids.AIR and world.collision_height(remove.x, remove.y, remove.z) == 0.0,
            "actual published world has solid placed bricks and open removed block across the negative seam"):
            return false
    else:
        if not _check(is_equal_approx(world.biome_scale, 1.0) and world.generator.enchanter_layout == 0
            and world.generator.farm_water_layout == 0 and world.get_block(add.x, add.y, add.z) != Ids.BRICKS,
            "new same-seed normal LAN room uses old flags and inherits no snapshot edit"):
            return false
    return _check(world.chunks[NEIGHBOR].blocks == _generate(NEIGHBOR, published),
        "unsaved chunk bytes match an independently initialized original generator")


func _host(listen_port: int) -> bool:
    var id: String = saves.create_world("Publish source", SEED, Ids.MODE_SURVIVAL, 0, 2, SCALE)
    var path: String = saves.world_path(id)
    var meta: Dictionary = saves.load_meta(id)
    if meta.is_empty() or not _check(meta.get("cave_layout") == 2 and meta.get("silent_lakes_layout") == 1
        and meta.get("enchanter_layout") == 1 and meta.get("farm_water_layout") == 1, "baseline source owns nondefault generator configuration"):
        return false
    var witness := _fixture(path)
    if witness.is_empty() or not manager.start_world(id) or not await _wait(_world):
        return false
    var original := current_scene
    var old_scene_id := original.get_instance_id()
    _relocate_for_test(original)
    # The fixture verifies the actual in-world command and existing dialog.
    _submit(original, "/publish " + str(listen_port))
    var pane = original.get("_command_publish_dialog")
    if not _check(is_instance_valid(pane) and not manager.lan_active() and manager.current_id == id,
        "actual /publish opens consent with no active listener or transition"):
        return false
    var before_cancel := _fingerprint(path)
    pane._back.pressed.emit()
    if not _check(current_scene == original and not manager.lan_active() and _fingerprint(path) == before_cancel,
        "cancel keeps source state byte-for-byte unchanged"):
        return false
    _submit(original, "/publish " + str(listen_port))
    pane = original.get("_command_publish_dialog")
    if not is_instance_valid(pane):
        return false
    pane._host_bind.text = ADDRESS
    pane._player_limit.text = "3"
    # Capture the source's exact bytes after the explicitly authorized normal checkpoint.
    var exact_at_boundary: Array[Dictionary] = []
    if pane.before_host.is_valid():
        var checkpoint: Callable = pane.before_host
        pane.before_host = func() -> bool:
            var ok: bool = checkpoint.call()
            if ok:
                exact_at_boundary.append(_fingerprint(path))
            return ok
    pane._submit.pressed.emit()
    if not _check(await _wait(func(): return _world() and current_scene.get_instance_id() != old_scene_id and manager.lan_active()),
        "authorization opens an actual secured published world instead of leaving source solo active"):
        return false
    if not _check(manager.current_id != id and not exact_at_boundary.is_empty() and _fingerprint(path) == exact_at_boundary[0],
        "published host uses separate runtime and matches source checkpoint bytes"):
        return false
    if not await _world_behavior(current_scene, true, witness):
        return false
    var published_id: String = manager.current_id
    _mark("publish.cells", JSON.stringify(witness))
    if not _mark("published.invite", manager.create_lan_invite())         or not await _wait(func(): return _has("guest.published")):
        return false
    _submit(current_scene, "/stop")
    if not await _wait(_menu) or not _check(_fingerprint(path) == exact_at_boundary[0], "disconnect and stop do not touch original solo data"):
        return false
    if not _check(manager.host_lan_persistent(SEED, listen_port, ADDRESS, 3, published_id) == OK
        and await _wait(_world), "host can reopen the saved terrain copy"):
        return false
    if not await _world_behavior(current_scene, true, witness) or not _mark("reopened.invite", manager.create_lan_invite()) \
            or not await _wait(func(): return _has("guest.reopened")):
        return false
    _submit(current_scene, "/stop")
    if not await _wait(_menu) or not _check(_fingerprint(path) == exact_at_boundary[0],
        "reopening and closing the saved copy preserves the source"):
        return false
    if manager.host_lan_persistent(SEED, listen_port, ADDRESS, 3) != OK or not await _wait(_world):
        return false
    if not await _world_behavior(current_scene, false, witness) or not _mark("normal.invite", manager.create_lan_invite())         or not await _wait(func(): return _has("guest.normal")):
        return false
    _submit(current_scene, "/stop")
    return await _wait(_menu)


func _guest() -> bool:
    for mode in ["published", "reopened", "normal"]:
        if not await _wait(func(): return _has(mode + ".invite")):
            return false
        var invite := FileAccess.get_file_as_string(folder.path_join(mode + ".invite"))
        if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
            return false
        var witness: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("publish.cells")))
        if not witness is Dictionary or not await _world_behavior(current_scene, mode != "normal", witness):
            return false
        if not _check(manager.current_id == saves.LAN_GUEST_RUNTIME_ID and not DirAccess.dir_exists_absolute("user://lan_sandboxes"),
            "guest never creates local LAN save in " + mode + " mode"):
            return false
        _mark("guest." + mode)
        if not await _wait(_menu):
            return false
    return true


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 3 or args[0] not in ["host", "guest"] or not profile.begins_with("/tmp/cuboterra-current-publish.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-current-publish.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
        quit(2)
        return
    Engine.max_fps = 25
    root.get_node("Settings").render_distance = 2
    root.get_node("Settings").surface_cache_mb = 128
    root.get_node("Settings").quality = 0
    root.get_node("Settings").set_language("en")
    manager = root.get_node("Game")
    lan = root.get_node("Lan")
    saves = root.get_node("SaveManager")
    var witness_id: String = saves.create_world("Isolated solo witness", SEED, Ids.MODE_SURVIVAL, 2, 3)
    var path: String = saves.world_path(witness_id).path_join("world.json")
    var checksum := FileAccess.get_sha256(path)
    if checksum.is_empty():
        quit(2)
        return
    var ok := await _host(port) if args[0] == "host" else await _guest()
    ok = _check(FileAccess.get_sha256(path) == checksum, "isolated solo witness unchanged") and ok
    if not ok:
        print("FAIL CURRENT_PUBLISH ", args[0])
        _mark("failed")
    print("CURRENT_PUBLISH ", args[0], " checks=", count)
    quit(int(not ok))
