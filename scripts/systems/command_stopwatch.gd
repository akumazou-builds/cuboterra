extends RefCounted
## Timers use the world's saved play clock, never a background timer.
const USAGE := "/stopwatch <create|restart|query|remove> <id> [scale]"
const SAVE_KEY := "command_stopwatches_v1"
const MAX_TIMERS := 16
const MAX_VALUE := 1000000.0
const Bossbar = preload("res://scripts/systems/command_bossbar.gd")


static func apply(game: Node, args: PackedStringArray) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games or game.player.spectator:
        return _tr("Comando indisponível. Use /help.")
    if args.size() < 3 or args.size() > 4 or (args.size() == 4 and args[1] != "query"):
        return _usage()
    var verb := args[1]
    if verb not in ["create", "restart", "query", "remove"]:
        return _usage()
    var id := Bossbar._id(args[2])
    if id.is_empty():
        return _usage()
    var now: float = game.play_time
    if not is_finite(now) or now < 0.0:
        return _tr("Comando indisponível. Use /help.")
    var timers := _read(game.meta.get(SAVE_KEY), now)
    if verb == "create":
        if timers.has(id):
            return _tr("O cronômetro %s já existe.") % id
        if timers.size() >= MAX_TIMERS:
            return _tr("Limite de %d cronômetros por mundo.") % MAX_TIMERS
        timers[id] = now
        game.meta[SAVE_KEY] = timers
        return _tr("Cronômetro %s iniciado.") % id
    if not timers.has(id):
        return _tr("O cronômetro %s não existe.") % id
    if verb == "query":
        var scale := 1.0
        if args.size() == 4:
            if args[3].length() > 24 or not args[3].is_valid_float():
                return _usage()
            for character in args[3]:
                if character not in "0123456789.+-":
                    return _usage()
            scale = float(args[3])
            if not is_finite(scale) or absf(scale) > MAX_VALUE:
                return _usage()
        var elapsed: float = now - float(timers[id])
        var result := scale * elapsed
        if not is_finite(result):
            return _usage()
        if args.size() == 4:
            return _tr("Cronômetro %s: %.3f (escalado).") % [id, result]
        return _tr("Cronômetro %s: %.3f s.") % [id, elapsed]
    if verb == "restart":
        timers[id] = now
        game.meta[SAVE_KEY] = timers
        return _tr("Cronômetro %s reiniciado.") % id
    timers.erase(id)
    if timers.is_empty():
        game.meta.erase(SAVE_KEY)
    else:
        game.meta[SAVE_KEY] = timers
    return _tr("Cronômetro %s removido.") % id


static func elapsed_seconds(game: Node, raw_id: String) -> Variant:
    var id := Bossbar._id(raw_id)
    var now: float = game.play_time
    if id.is_empty() or not is_finite(now) or now < 0.0:
        return null
    var timers := _read(game.meta.get(SAVE_KEY), now)
    return now - float(timers[id]) if timers.has(id) else null


static func _read(data: Variant, now: float) -> Dictionary:
    var safe := {}
    if not data is Dictionary or data.size() > MAX_TIMERS:
        return safe
    for id: Variant in data:
        if not id is String or Bossbar._id(id) != id:
            continue
        var value: Variant = data[id]
        if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
            continue
        var start := float(value)
        if is_finite(start) and start >= 0.0 and start <= now:
            safe[id] = start
    return safe


static func _usage() -> String:
    return _tr("Uso: %s") % USAGE


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
