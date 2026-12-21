extends "res://scripts/systems/command_frame_capture.gd"
## Explicit local-only stopwatch with constant memory and no work while idle.
const USAGE := "/perf <start|stop>"
const NODE_NAME := "CommandPerf"
const CAPTURE_USEC := 10_000_000
const REPORT_PATH := REPORT_DIR + "/perf_latest.json"
const TEMP_PATH := REPORT_PATH + ".tmp"

var _count := 0
var _sum_usec := 0
var _peak_usec := 0
var _hitches_33 := 0
var _hitches_50 := 0
var _physics_peak_ms := 0.0


static func apply(game: Node, args: PackedStringArray) -> String:
    var error := _validate(game, args, USAGE)
    if not error.is_empty():
        return error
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


func _start() -> void:
    super._start()
    _count = 0
    _sum_usec = 0
    _peak_usec = 0
    _hitches_33 = 0
    _hitches_50 = 0
    _physics_peak_ms = 0.0


func _process(_delta: float) -> void:
    var game := get_parent()
    if not available(game):
        _stop()
        if is_instance_valid(game) and game.started and not game._leaving:
            game.hud.add_message(_text("Medição cancelada porque a partida deixou o modo solo ativo."), true)
        return
    var now := Time.get_ticks_usec()
    var elapsed := _interval_usec(now)
    if elapsed > 0:
        _count += 1
        _sum_usec += elapsed
        _peak_usec = maxi(_peak_usec, elapsed)
        _hitches_33 += int(elapsed >= 33_330)
        _hitches_50 += int(elapsed >= 50_000)
        _physics_peak_ms = maxf(_physics_peak_ms, 1000.0 * Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
    if now - _started_usec >= CAPTURE_USEC:
        game.hud.add_message(_finish(), true)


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
    if _export(report, REPORT_PATH, TEMP_PATH):
        return summary + " " + _text("Relatório local: %s") % REPORT_PATH
    return summary + " " + _text("Não foi possível gravar o relatório local.")
