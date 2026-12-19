extends Node
## Opt-in Godot performance timeline. This is not JVM profiling or .jfr output.
const CommandFunction = preload("res://scripts/systems/command_function.gd")
const USAGE := "/jfr <start|stop>"
const NODE_NAME := "CommandJfr"
const MAX_SECONDS := 20
const SECOND_USEC := 1_000_000
const REPORT_DIR := "user://diagnostics"
const REPORT_PATH := REPORT_DIR + "/jfr_latest.json"
const TEMP_PATH := REPORT_PATH + ".tmp"

var recording := false
var _started_usec := 0
var _prev_usec := -1
var _renderer_available := false
var _buckets: Array[Dictionary] = []


static func available(game: Node) -> bool:
    return is_instance_valid(game) and is_instance_valid(game.stats) and CommandFunction.can_run(game)


static func apply(game: Node, args: PackedStringArray) -> String:
    if not available(game):
        return _text("Comando indisponível. Use /help.")
    if args.size() != 2 or args[1] not in ["start", "stop"]:
        return _text("Uso: %s") % USAGE
    var capture = game.get_node_or_null(NODE_NAME)
    if args[1] == "stop":
        if not is_instance_valid(capture) or not capture.recording:
            return _text("Não há um registro de quadros ativo.")
        return capture._finish("manual", Time.get_ticks_usec())
    if is_instance_valid(capture) and capture.recording:
        return _text("Já há um registro de quadros ativo.")
    if not is_instance_valid(capture):
        capture = load("res://scripts/systems/command_jfr.gd").new()
        capture.name = NODE_NAME
        game.add_child(capture)
    capture._start()
    return _text("Registrando quadros por até %d s. /jfr stop encerra; um novo relatório substitui o anterior.") % MAX_SECONDS


func _ready() -> void:
    # Observe pause transitions only while capturing so menus do not count as hitches.
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)


func _start() -> void:
    _started_usec = Time.get_ticks_usec()
    _prev_usec = -1
    _renderer_available = DisplayServer.get_name() != "headless"
    _buckets.clear()
    recording = true
    set_process(true)


func _process(_delta: float) -> void:
    var game := get_parent()
    if not available(game):
        _stop()
        _buckets.clear()
        if is_instance_valid(game) and game.started and not game._leaving:
            game.hud.add_message(_text("Registro cancelado: o mundo solo não está mais ativo."), true)
        return
    var now := Time.get_ticks_usec()
    var offset := now - _started_usec
    if offset >= MAX_SECONDS * SECOND_USEC:
        game.hud.add_message(_finish("time_limit", now), true)
        return
    if get_tree().paused:
        _prev_usec = -1
        return
    if _prev_usec >= 0 and now > _prev_usec:
        _sample(int(offset / float(SECOND_USEC)), now - _prev_usec)
    _prev_usec = now


func _sample(second: int, elapsed_usec: int) -> void:
    if _buckets.is_empty() or int(_buckets.back()["second"]) != second:
        var init := {
            "second": second,
            "interval_count": 0,
            "interval_total_usec": 0,
            "interval_peak_usec": 0,
            "hitches_at_least_33ms": 0,
            "hitches_at_least_50ms": 0,
            "engine_process_sample_ms": 1000.0 * Performance.get_monitor(Performance.TIME_PROCESS),
            "engine_physics_sample_ms": 1000.0 * Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS),
        }
        if _renderer_available:
            init["draw_calls_sample"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
        _buckets.append(init)
    var bucket: Dictionary = _buckets.back()
    bucket["interval_count"] += 1
    bucket["interval_total_usec"] += elapsed_usec
    bucket["interval_peak_usec"] = maxi(bucket["interval_peak_usec"], elapsed_usec)
    bucket["hitches_at_least_33ms"] += int(elapsed_usec >= 33_000)
    bucket["hitches_at_least_50ms"] += int(elapsed_usec >= 50_000)


func _stop() -> void:
    recording = false
    set_process(false)
    _prev_usec = -1


func _finish(reason: String, now: int) -> String:
    _stop()
    if _buckets.is_empty():
        return _text("Registro encerrado sem intervalos suficientes para salvar.")
    var count := 0
    for bucket: Dictionary in _buckets:
        count += int(bucket["interval_count"])
        bucket["interval_mean_ms"] = float(bucket["interval_total_usec"]) / float(bucket["interval_count"]) / 1000.0
        bucket["interval_peak_ms"] = float(bucket["interval_peak_usec"]) / 1000.0
        bucket.erase("interval_total_usec")
        bucket.erase("interval_peak_usec")
    var report := {
        "schema_version": 1,
        "format": "cuboterra_godot_frame_timeline",
        "end_reason": reason,
        "capture_window_seconds": minf(float(now - _started_usec) / float(SECOND_USEC), MAX_SECONDS),
        "bucket_width_seconds": 1,
        "sampled_interval_count": count,
        "buckets": _buckets,
    }
    var saved := _export(report)
    _buckets.clear()
    if saved:
        return _text("Registro de quadros salvo: %s") % REPORT_PATH
    return _text("Não foi possível salvar o registro de quadros.")


static func _export(report: Dictionary) -> bool:
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPORT_DIR)) != OK:
        return false
    var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
    if file == null:
        return false
    file.store_string(JSON.stringify(report, "\t") + "\n")
    file.flush()
    var ok := file.get_error() == OK
    file.close()
    var temp := ProjectSettings.globalize_path(TEMP_PATH)
    if ok and DirAccess.rename_absolute(temp, ProjectSettings.globalize_path(REPORT_PATH)) == OK:
        return true
    DirAccess.remove_absolute(temp)
    return false


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
