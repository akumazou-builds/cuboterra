extends Node
## Sob demanda, mede etapas da thread principal do terreno, não workers/GPU.
const CommandFunction = preload("res://scripts/systems/command_function.gd")
const USAGE := "/debug <start|stop>"
const NODE_NAME := "CommandDebug"
const LIMIT_USEC := 15_000_000
const STAGES := ["Carregamento e integração de chunks", "Envio de malhas e câmera", "Simulação do terreno", "Despacho de trabalhos"]
var end_usec := 0
var frame_count := 0
var _total := PackedInt64Array([0, 0, 0, 0])
var _peak := PackedInt64Array([0, 0, 0, 0])
var _result := ""


static func apply(game: Node, args: PackedStringArray) -> String:
    if not CommandFunction.can_run(game):
        return _text("Comando indisponível. Use /help.")
    if args.size() != 2 or args[1] not in ["start", "stop"]:
        return _text("Uso: %s") % USAGE
    var capture: Node = game.get_node_or_null(NODE_NAME)
    if args[1] == "stop":
        if capture == null:
            return _text("Não há um perfil de terreno disponível.")
        if game.world.main_thread_probe == capture:
            return capture.finish()
        return capture._result if not capture._result.is_empty() else _text("Não há um perfil de terreno disponível.")
    if capture == null:
        capture = load("res://scripts/systems/command_debug.gd").new()
        capture.name = NODE_NAME
        game.add_child(capture)
    if game.world.main_thread_probe != null:
        return _text("O terreno já está sendo medido.")
    capture._start()
    game.world.main_thread_probe = capture
    return _text("Medindo o terreno por até 15 s. Use /debug stop para ler os tempos.")


static func cancel(game: Node) -> void:
    game.world.main_thread_probe = null


func _start() -> void:
    _result = ""
    frame_count = 0
    _total.fill(0)
    _peak.fill(0)
    end_usec = Time.get_ticks_usec() + LIMIT_USEC


func record_frame(t0: int, t1: int, t2: int, t3: int, t4: int) -> void:
    frame_count += 1
    _record_stage(0, t1 - t0)
    _record_stage(1, t2 - t1)
    _record_stage(2, t3 - t2)
    _record_stage(3, t4 - t3)
    if t4 >= end_usec:
        finish()
        get_parent().hud.add_message(_text("Perfil de terreno pronto. Digite /debug stop para ver o resultado."), true)


func _record_stage(i: int, usec: int) -> void:
    _total[i] += usec
    _peak[i] = maxi(_peak[i], usec)


func finish() -> String:
    get_parent().world.main_thread_probe = null
    if frame_count == 0:
        return _text("O perfil foi encerrado sem quadros de terreno.")
    var lines := PackedStringArray([_text("Perfil de terreno: %d quadros da thread principal.") % frame_count])
    for i in STAGES.size():
        lines.append(_text("%s: média %.3f ms · pico %.3f ms.") % [
            _text(STAGES[i]), float(_total[i]) / float(frame_count) / 1000.0, float(_peak[i]) / 1000.0])
    _result = "\n".join(lines)
    return _result


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
