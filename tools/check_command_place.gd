extends SceneTree
## Real Creative world, slash + Enter, loaded chunk boundaries, callback
## rollback and same-world save/reopen. No production setters are mocked.

const Ids = preload("res://scripts/core/ids.gd")
const Place = preload("res://scripts/systems/command_place.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _block(game: Node, p: Vector3i) -> int:
    return game.world.get_block(p.x, p.y, p.z)


func _put(game: Node, p: Vector3i, id: int) -> bool:
    return game.world.set_block(p.x, p.y, p.z, id)


func _open_world(id: String) -> Node:
    if not root.get_node("Game").start_world(id):
        return null
    var deadline := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < deadline:
        if (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
                and current_scene.get("started") and current_scene.get("world_id") == id):
            return current_scene
        await process_frame
    return null


func _height(game: Node, p: Vector3i) -> int:
    return 3 + (int(game.world.generator._hash3(p.x >> 2, p.z >> 2, 101)) & 3)


func _shape(game: Node, p: Vector3i) -> Dictionary[Vector3i, int]:
    # Independent analytical witness of the native fungus geometry.
    var h := _height(game, p)
    var shape: Dictionary[Vector3i, int] = {}
    for y in h:
        shape[p + Vector3i.UP * y] = Ids.MUSHROOM_STEM
    for z in range(-2, 3):
        for x in range(-2, 3):
            if absi(x) + absi(z) < 4:
                shape[p + Vector3i(x, h, z)] = Ids.MUSHROOM_CAP
            if absi(x) <= 1 and absi(z) <= 1:
                shape[p + Vector3i(x, h + 1, z)] = Ids.MUSHROOM_CAP
    return shape


func _terrain_witness(game: Node, expected: Dictionary[Vector3i, int], absent := false, except := Vector3i(0, -1, 0)) -> bool:
    for cell: Vector3i in expected:
        if cell == except:
            continue
        if _block(game, cell) != (Ids.AIR if absent else expected[cell]):
            return false
    return true


func _site(game: Node, origin: Vector3i, used: Array[Vector3i], border := false) -> Vector3i:
    for x in range(origin.x - 22, origin.x + 23):
        if border and (x & 15) != 15:
            continue
        for z in range(origin.z - 22, origin.z + 23):
            if not game.world.is_simulation_active(x, z):
                continue
            var foot := Vector3i(x, game.world.column_top(x, z) + 1, z)
            if foot.y < 2 or foot.y > 113 or _block(game, foot + Vector3i.DOWN) not in Place.SOIL:
                continue
            var too_close := false
            for previous in used:
                if absi(x - previous.x) <= 5 and absi(z - previous.z) <= 5:
                    too_close = true
                    break
            if too_close:
                continue
            var clear := true
            for cell in _shape(game, foot):
                if (game.chat._edit_blocked(cell) or _block(game, cell) != Ids.AIR
                        or cell.y <= game.world.column_top(cell.x, cell.z)
                        or cell.y <= game.world.generator.height_at(cell.x, cell.z)):
                    clear = false
                    break
            if clear:
                return foot
    return Vector3i.ZERO


func _cmd(p: Vector3i) -> String:
    return "place feature cuboterra:giant_mushroom %d %d %d" % [p.x, p.y, p.z]


func _key(code: Key, codepoint := 0) -> void:
    var press := InputEventKey.new()
    press.keycode = code
    press.physical_keycode = code
    press.unicode = codepoint
    press.pressed = true
    Input.parse_input_event(press)
    await process_frame
    var released := press.duplicate() as InputEventKey
    released.pressed = false
    Input.parse_input_event(released)
    await process_frame


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("Place feature QA", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    var game := await _open_world(id)
    if game == null:
        quit(2)
        return
    var origin := Vector3i(game.player.global_position.floor())
    var used: Array[Vector3i] = []
    for i in 4:
        var p := _site(game, origin, used, i == 0)
        if p == Vector3i.ZERO:
            push_error("No exposed natural QA site for " + str(i))
            quit(2)
            return
        used.append(p)
    var placed := used[0]
    var expected := _shape(game, placed)
    var ground := _block(game, placed + Vector3i.DOWN)
    _check(game.chat._command("help place").contains(Place.USAGE), "/help lists the exact supported native feature")
    await _key(KEY_SLASH, 47)
    var submitted: bool = game.chat.visible and game.chat.input.has_focus()
    if submitted:
        game.chat.input.text = "/" + _cmd(placed)
        await _key(KEY_ENTER)
    _check(submitted and not game.chat.visible and game.chat._entries.back() == "Giant mushroom placed: %d blocks." % expected.size(),
        "slash and Enter call /place through the real command chat")
    _check((placed.x & 15) == 15 and _terrain_witness(game, expected) and _block(game, placed + Vector3i.DOWN) == ground,
        "native stem and cap cross a chunk boundary and leave natural support intact")
    var revision: int = game.world.terrain_revision
    _check(game.chat._command(_cmd(placed)).contains("clear, loaded") and game.world.terrain_revision == revision,
        "second placement cannot overwrite any part of the first")
    var invalid := used[1]
    var invalid_shape := _shape(game, invalid)
    var roof := invalid + Vector3i.UP * (_height(game, invalid) + 2)
    _check(_put(game, roof, Ids.GLASS), "test prepares a roof above an otherwise clear native shape")
    revision = game.world.terrain_revision
    _check(game.chat._command(_cmd(invalid)).contains("open to the sky") and _terrain_witness(game, invalid_shape, true)
        and game.world.terrain_revision == revision and _block(game, roof) == Ids.GLASS,
        "outdoor preflight aborts beneath a roof without changing any cell")
    _put(game, roof, Ids.AIR)
    var guard := invalid + Vector3i(1, _height(game, invalid), 0)
    game.world.set_mine_barrier(guard, true)
    revision = game.world.terrain_revision
    _check(game.chat._command(_cmd(invalid)).contains("clear, loaded") and _block(game, invalid) == Ids.AIR
        and game.world.terrain_revision == revision, "a protected cap cell aborts all writes")
    game.world.set_mine_barrier(guard, false)
    var interrupted := used[2]
    var interrupted_shape := _shape(game, interrupted)
    var foreign := interrupted + Vector3i(1, _height(game, interrupted) + 1, 1)
    var hook := {"fired": false}
    var change := func(cell: Vector3i, _old: int, new: int) -> void:
        if cell == interrupted and new == Ids.MUSHROOM_STEM and not hook.fired:
            hook.fired = true
            _put(game, foreign, Ids.GLASS)
    game.world.block_changed.connect(change)
    var response: String = game.chat._command(_cmd(interrupted))
    game.world.block_changed.disconnect(change)
    _check(hook.fired and response.contains("rolled back") and _block(game, foreign) == Ids.GLASS
        and _terrain_witness(game, interrupted_shape, true, foreign),
        "synchronous interference rolls back the mushroom and preserves the external edit")
    var other := used[3]
    var outside := Vector3i(4000, other.y, 4000)
    var chunk_keys: Array = game.world.chunks.keys()
    revision = game.world.terrain_revision
    _check(game.chat._command(_cmd(outside)).contains("clear, loaded")
        and game.world.chunks.keys() == chunk_keys and game.world.terrain_revision == revision,
        "unloaded target is rejected without loading a chunk or editing terrain")
    _check(game.chat._command("place feature minecraft:oak").contains("Unknown feature")
        and game.chat._command("place structure minecraft:village").contains("Usage:")
        and game.chat._command("place feature cuboterra:giant_mushroom 1 bad 1").contains("building limits"),
        "rejects unsupported feature IDs, structures and malformed coordinates")
    var player := Vector3i(game.player.global_position.floor())
    _check(game.chat._command("place feature cuboterra:giant_mushroom") == game.chat._command(_cmd(player)),
        "omitted coordinates use the normal local block origin")
    game.set_command_mode(false)
    _check(game.chat._command(_cmd(other)).contains("Creative") and _block(game, other) == Ids.AIR,
        "Survival does not edit terrain")
    game.set_command_mode(true)
    game._lan_mode = true
    _check(game.chat._command(_cmd(other)).contains("single-player") and _block(game, other) == Ids.AIR,
        "LAN does not edit terrain")
    game._lan_mode = false
    game.hunger_games = true
    game.spectator = true
    _check(game.chat._command(_cmd(other)).contains("Creative") and _block(game, other) == Ids.AIR,
        "special competitive mode does not edit terrain")
    game.hunger_games = false
    game.spectator = false
    var delta := other - Vector3i(game.player.global_position.floor())
    _check(game.chat._command("minecraft:place feature cuboterra:giant_mushroom ~%d ~%d ~%d"
            % [delta.x, delta.y, delta.z]).contains("placed:") and _terrain_witness(game, _shape(game, other)),
        "namespace and relative coordinates use the existing parser")
    _check(game.save_game(), "save writes the native blocks through the normal terrain format")
    root.get_node("Game").return_to_menu()
    await scene_changed
    game = await _open_world(id)
    if game == null:
        quit(2)
        return
    _check(_terrain_witness(game, expected) and _terrain_witness(game, _shape(game, other))
        and _block(game, foreign) == Ids.GLASS and _block(game, interrupted) == Ids.AIR,
        "reopening preserves both mushrooms and the external edit, not the rolled-back blocks")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("PLACE CHECKS ", checks - failures, "/", checks)
    quit(int(failures > 0))
