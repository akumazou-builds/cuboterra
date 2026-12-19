extends SceneTree
## Exercises the real chat, runtime cache, function executor and saved schedule.
const Ids = preload("res://scripts/core/ids.gd")
const Functions = preload("res://scripts/systems/command_function.gd")
const DataPack = preload("res://scripts/systems/command_datapack.gd")
const DAWN := "cuboterra:camp_dawn"
const PACK := "cuboterra:routines"
var failures := 0
var checks := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> void:
    print("PASS " if ok else "FAIL ", message)
    checks += 1
    failures += int(not ok)


func _submit(game: Node, message: String) -> String:
    game.chat.open(message)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    var response: String = game.chat._entries.back()
    game.chat.close()
    return response


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA routine reload", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var deadline := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < deadline:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            break
        await process_frame
    var game := current_scene
    if not is_instance_valid(game) or not game.get("started"):
        quit(2)
        return
    _check("/reload" in _submit(game, "/help reload"), "reload has actual in-game help")
    game.chat.open("/relo")
    game.chat._complete_command()
    _check(game.chat.input.text == "/reload ", "Tab discovers reload")
    game.chat.close()

    var result := _submit(game, "/reload")
    var programs: Dictionary = game.get_meta(Functions.CACHE_META, {})
    _check("6" in result and programs.size() == 6 and programs.has(DAWN), "fresh world builds the complete bundle")
    _submit(game, "/weather rain")
    game.sky.set_daytime_ticks(7000)
    _submit(game, "/schedule function " + DAWN + " 44s")
    var queue: Array = game._command_schedule.save_state()
    var initial_meta: Dictionary = game.meta.duplicate(true)
    var initial_position: Vector3 = game.player.global_position

    # Simulate stale compiled data using a harmless bundled command, then prove
    # the real dispatcher uses the replacement, not merely the response text.
    programs[DAWN][0] = {"text": "pos", "tokens": PackedStringArray(["pos"])}
    _submit(game, "/function " + DAWN)
    _check(game.sky.daytime_ticks() == 7000, "dispatcher actually consumes the cached instructions")
    _submit(game, "/weather rain")
    _check("/reload" in _submit(game, "/reload ../../outside"), "no path arguments are accepted")
    _check(game.get_meta(Functions.CACHE_META)[DAWN][0]["text"] == "pos", "invalid syntax does not rebuild the cache")

    result = _submit(game, "/minecraft:reload")
    _check("6" in result and game.get_meta(Functions.CACHE_META)[DAWN][0]["text"] == "$local_dawn",
        "namespaced command replaces stale compiled instructions")
    _check(game._command_schedule.save_state() == queue and queue.size() == 1, "queued ID and deadline are preserved")
    _check(game.meta == initial_meta and game.player.global_position == initial_position
        and game.sky.daytime_ticks() == 7000 and game.weather.kind == game.weather.Kind.RAIN,
        "reload does not run routines or modify world progress")
    _submit(game, "/function " + DAWN)
    _check(game.sky.daytime_ticks() == 1000 and game.weather.kind == game.weather.Kind.CLEAR,
        "restored original instructions execute correctly in-game")

    _submit(game, "/schedule clear " + DAWN)
    _submit(game, "/datapack disable " + PACK)
    _submit(game, "/reload")
    _check(not DataPack.routines_enabled(game.meta) and not game._command_schedule.has_pending(),
        "reload does not enable a disabled pack or recreate cleared schedules")
    game.sky.set_daytime_ticks(7000)
    _submit(game, "/function " + DAWN)
    _check(game.sky.daytime_ticks() == 7000, "disabled routines stay blocked after rebuilding")
    game._lan_mode = true
    var rejected: String = Functions.reload_bundle(game, PackedStringArray(["reload"]))
    game._lan_mode = false
    game.spectator = true
    var spectator_rejection: String = _submit(game, "/reload")
    game.spectator = false
    var unavailable := String(TranslationServer.translate("Comando indisponível. Use /help."))
    _check(rejected == unavailable and spectator_rejection == unavailable, "LAN and spectator are rejected by real authority checks")
    _check(not game.meta.has(Functions.CACHE_META), "compiled data stays out of persistent world metadata")
    print("RELOAD_RESULT checks=%d/%d" % [checks - failures, checks])
    game._leave_to_menu()
    await process_frame
    quit(int(failures > 0))
