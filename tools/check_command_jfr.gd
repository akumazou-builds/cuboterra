extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Jfr = preload("res://scripts/systems/command_jfr.gd")
const Perf = preload("res://scripts/systems/command_perf.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> void:
    print("PASS " if ok else "FAIL ", message)
    failures += int(not ok)


func _submit(game: Node, text: String) -> String:
    game.chat.open(text)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    var reply: String = game.chat._entries.back()
    print("CHAT ", reply)
    if game.chat.visible:
        game.chat.close()
    return reply


func _frames(count: int) -> void:
    for i in count:
        await process_frame


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA native frame recording", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < until and (not is_instance_valid(current_scene) or not current_scene.get("started")):
        await process_frame
    var game := current_scene
    if game == null or not game.get("started"):
        quit(2)
        return
    var help := _submit(game, "/help jfr")
    _check(Jfr.USAGE in help and "Java JFR" in help, "help distinguishes native JSON from Java JFR")
    game.chat.open("/jf")
    game.chat._complete_command()
    _check(game.chat.input.text == "/jfr ", "command discovery works in the ordinary solo world")
    game.chat.close()
    _submit(game, "/jfr stop")
    game.chat._command("jfr start")
    game.chat._command("execute if loaded ~ ~ ~ run jfr start")
    _check(game.get_node_or_null(Jfr.NODE_NAME) == null, "stop and automated calls cannot create a recorder")
    _submit(game, "/minecraft:jfr start")
    var capture := game.get_node_or_null(Jfr.NODE_NAME)
    if capture == null:
        quit(2)
        return
    var start: int = capture._started_usec
    _submit(game, "/jfr start")
    _check(capture.recording and capture.is_processing() and capture._started_usec == start, "chat starts the sampler once")
    await _frames(4)
    var count := _total(capture._buckets)
    paused = true
    await _frames(4)
    _check(_total(capture._buckets) == count, "paused frames are not sampled")
    paused = false
    await _frames(4)
    OS.delay_msec(80)
    await _frames(4)
    _check(Jfr.REPORT_PATH in _submit(game, "/jfr stop") and not capture.is_processing(), "manual stop writes file and stops work")
    var previous := FileAccess.get_file_as_string(Jfr.REPORT_PATH)
    var raw: Variant = JSON.parse_string(previous)
    var good := _valid_report(raw, "manual")
    var found_hitch := false
    if good:
        for bucket: Dictionary in raw.buckets:
            found_hitch = found_hitch or (bucket.interval_peak_ms >= 70.0 and bucket.hitches_at_least_50ms >= 1)
    _check(good and found_hitch and not FileAccess.file_exists(Perf.REPORT_PATH), "bounded timestamped metrics capture test hitch and do not touch /perf")
    DirAccess.make_dir_absolute(ProjectSettings.globalize_path(Jfr.TEMP_PATH))
    _submit(game, "/perf start")
    var perf := game.get_node_or_null(Perf.NODE_NAME)
    _submit(game, "/jfr start")
    await _frames(4)
    _submit(game, "/jfr stop")
    _check(FileAccess.get_file_as_string(Jfr.REPORT_PATH) == previous, "blocked temporary output does not replace previous recording")
    _check(is_instance_valid(perf) and perf.recording and perf._count > 0, "failed JFR export leaves simultaneous /perf capture running")
    _check(Perf.REPORT_PATH in _submit(game, "/perf stop") and FileAccess.get_file_as_string(Jfr.REPORT_PATH) == previous,
        "/perf saves independently of the blocked JFR output")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(Jfr.TEMP_PATH))
    _submit(game, "/jfr start")
    game.spectator = true
    await _frames(2)
    game.spectator = false
    _check(not capture.is_processing() and FileAccess.get_file_as_string(Jfr.REPORT_PATH) == previous, "status change cancels without writing")
    game._lan_mode = true
    _submit(game, "/jfr start")
    game._lan_mode = false
    _check(not capture.is_processing(), "LAN cannot record")
    _submit(game, "/jfr start")
    until = Time.get_ticks_msec() + 25000
    while capture.recording and Time.get_ticks_msec() < until:
        await process_frame
    raw = JSON.parse_string(FileAccess.get_file_as_string(Jfr.REPORT_PATH))
    _check(not capture.recording and not capture.is_processing() and _valid_report(raw, "time_limit")
        and raw.capture_window_seconds == 20 and raw.buckets.size() >= 15, "20 s wall budget auto-stops and writes chronology")
    print("JFR RESULT failures=", failures)
    quit(int(failures > 0))


func _total(buckets: Array) -> int:
    var count := 0
    for bucket: Dictionary in buckets:
        count += int(bucket["interval_count"])
    return count


func _valid_report(raw: Variant, reason: String) -> bool:
    if not raw is Dictionary or raw.size() != 7 or raw.get("format") != "cuboterra_godot_frame_timeline" \
            or raw.get("end_reason") != reason or not raw.get("buckets") is Array or raw.buckets.size() > 20:
        return false
    if raw.sampled_interval_count != _total(raw.buckets) or raw.sampled_interval_count <= 0:
        return false
    var last := -1
    for bucket: Dictionary in raw.buckets:
        if bucket.size() != 8 or bucket.second <= last or bucket.second >= 20 or bucket.interval_count <= 0:
            return false
        for value: Variant in bucket.values():
            if not value is float and not value is int:
                return false
        last = int(bucket.second)
    return true
