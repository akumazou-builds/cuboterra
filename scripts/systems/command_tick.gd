extends RefCounted
## Read-only snapshot of Godot's existing engine monitors. No sampler or timer.
const USAGE := "/tick query"


static func apply(game: Node, args: PackedStringArray) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games:
        return _text("Comando indisponível. Use /help.")
    if args.size() != 2 or args[1] != "query":
        return _text("Uso: %s") % USAGE
    var target := maxi(1, Engine.physics_ticks_per_second)
    var budget := 1000.0 / float(target)
    var physics_ms := _milliseconds(Performance.TIME_PHYSICS_PROCESS)
    var frame_ms := _milliseconds(Performance.TIME_PROCESS)
    var fps := maxi(0, int(Performance.get_monitor(Performance.TIME_FPS)))
    var lines := PackedStringArray([
        _text("Física: alvo de %d ticks/s · intervalo de %.2f ms.") % [target, budget],
        _text("Medições do motor: passo físico %.2f ms · quadro %.2f ms · %d FPS.") % [physics_ms, frame_ms, fps],
        game.world.debug_counts(),
    ])
    return "\n".join(lines)


static func _milliseconds(monitor: Performance.Monitor) -> float:
    return maxf(0.0, Performance.get_monitor(monitor) * 1000.0)


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
