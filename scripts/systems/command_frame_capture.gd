extends Node
## Relógio e gravação comuns a /perf e /jfr. Cada comando mantém suas próprias
## amostras, regras de encerramento e formato de relatório.
const CommandFunction = preload("res://scripts/systems/command_function.gd")
const REPORT_DIR := "user://diagnostics"

var recording := false
var _started_usec := 0
var _prev_usec := -1


static func available(game: Node) -> bool:
    return is_instance_valid(game) and is_instance_valid(game.stats) and CommandFunction.can_run(game)


static func _validate(game: Node, args: PackedStringArray, usage: String) -> String:
    if not available(game):
        return _text("Comando indisponível. Use /help.")
    if args.size() != 2 or args[1] not in ["start", "stop"]:
        return _text("Uso: %s") % usage
    return ""


func _ready() -> void:
    # Observar a pausa para descartar o intervalo do menu, mesmo com o jogo parado.
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)


func _start() -> void:
    _started_usec = Time.get_ticks_usec()
    _prev_usec = -1
    recording = true
    set_process(true)


func _interval_usec(now: int) -> int:
    if get_tree().paused:
        _prev_usec = -1
        return 0
    var elapsed := now - _prev_usec if _prev_usec >= 0 else 0
    _prev_usec = now
    return elapsed


func _stop() -> void:
    recording = false
    set_process(false)
    _prev_usec = -1


static func _export(report: Dictionary, path: String, temp_path: String) -> bool:
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPORT_DIR)) != OK:
        return false
    var file := FileAccess.open(temp_path, FileAccess.WRITE)
    if file == null:
        return false
    file.store_string(JSON.stringify(report, "\t") + "\n")
    file.flush()
    var ok := file.get_error() == OK
    file.close()
    var temp := ProjectSettings.globalize_path(temp_path)
    if ok and DirAccess.rename_absolute(temp, ProjectSettings.globalize_path(path)) == OK:
        return true
    DirAccess.remove_absolute(temp)
    return false


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
