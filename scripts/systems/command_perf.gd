extends Node
## Explicit local-only stopwatch with constant memory and no work while idle.
const USAGE := "/perf <start|stop>"
const NODE_NAME := "CommandPerf"
const CAPTURE_USEC := 10_000_000
const REPORT_DIR := "user://diagnostics"
const REPORT_PATH := REPORT_DIR + "/perf_latest.json"
const TEMP_PATH := REPORT_DIR + "/perf_latest.json.tmp"
var recording := false
var _started_usec := 0
var _prev_usec := -1
var _count := 0
var _sum_usec := 0
var _peak_usec := 0
var _hitches_33 := 0
var _hitches_50 := 0
var _physics_peak_ms := 0.0


static func apply(game: Node, args: PackedStringArray) -> String:
    if not _available(game):
        return _text("Comando indisponível. Use /help.")
    if args.size() != 2 or args[1] not in ["start", "stop"]:
        return _text("Uso: %s") % USAGE
    var capture = game.get_node_or_null(NODE_NAME)
    if args[1] == "stop":
        if not is_instance_valid(capture) or not capture.recording:
            return _text("Não há uma medição de desempenho em andamento.")
        return capture._finish()
    if not is_instance_valid(capture):
        capture = load("res://scripts/systems/command_perf.gd").new()
        capture.name = NODE_NAME
        game.add_child(capture)
    if capture.recording:
        return _text("Já há uma medição de desempenho em andamento.")
    capture._start()
    return _text("Gravando por até 10 s. /perf stop encerra antes; o relatório local mais recente será substituído.")


func _ready() -> void:
    # An open pause menu is not a 2-second gameplay stutter. Detect pauses
    # even while the parent gameplay tree is not processing.
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)


func _start() -> void:
    _started_usec = Time.get_ticks_usec()
    _prev_usec = -1
    _count = 0
    _sum_usec = 0
    _peak_usec = 0
    _hitches_33 = 0
    _hitches_50 = 0
    _physics_peak_ms = 0.0
    recording = true
    set_process(true)


func _process(_delta: float) -> void:
    var game := get_parent()
    if not _available(game):
        _stop()
        if game.started and not game._leaving:
            game.hud.add_message(_text("Medição cancelada porque a partida deixou o modo solo ativo."), true)
        return
    var now := Time.get_ticks_usec()
    if get_tree().paused:
        _prev_usec = -1
    else:
        if _prev_usec >= 0 and now > _prev_usec:
            var elapsed := now - _prev_usec
            _count += 1
            _sum_usec += elapsed
            _peak_usec = maxi(_peak_usec, elapsed)
            _hitches_33 += int(elapsed >= 33_330)
            _hitches_50 += int(elapsed >= 50_000)
            _physics_peak_ms = maxf(_physics_peak_ms, 1000.0 * Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
        _prev_usec = now
    if now - _started_usec >= CAPTURE_USEC:
        game.hud.add_message(_finish(), true)


func _stop() -> void:
    recording = false
    set_process(false)


func _finish() -> String:
    var duration := float(Time.get_ticks_usec() - _started_usec) / 1_000_000.0
    _stop()
    if _count == 0:
        return _text("Medição encerrada sem intervalos suficientes para salvar.")
    var average := float(_sum_usec) / float(_count) / 1000.0
    var peak := float(_peak_usec) / 1000.0
    var report := {
        "schema_version": 1,
        "capture_wall_seconds": duration,
        "sampled_interval_count": _count,
        "sampled_interval_total_ms": float(_sum_usec) / 1000.0,
        "main_loop_interval_mean_ms": average,
        "main_loop_interval_peak_ms": peak,
        "main_loop_intervals_at_least_33_33_ms": _hitches_33,
        "main_loop_intervals_at_least_50_ms": _hitches_50,
        "physics_frame_sampled_peak_ms": _physics_peak_ms,
        "physics_target_ticks_per_second": Engine.physics_ticks_per_second,
    }
    var summary := _text("Medição: %d intervalos do jogo · média %.2f ms · pico %.2f ms · %d de 50 ms ou mais.") % [_count, average, peak, _hitches_50]
    if _export(report):
        return summary + " " + _text("Relatório local: %s") % REPORT_PATH
    return summary + " " + _text("Não foi possível gravar o relatório local.")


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


static func _available(game: Node) -> bool:
    return game.started and not game._leaving and not game._lan_mode and not game.hunger_games and not game.spectator and not game.stats.dead


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
