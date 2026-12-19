extends RefCounted
## Bounded play-clock scheduler for predefined local command routines.
const DataPack = preload("res://scripts/systems/command_datapack.gd")
const Functions = preload("res://scripts/systems/command_function.gd")
const USAGE := "/schedule function <id> <time>[t|s|d] [append|replace] · /schedule clear <id>"
const SAVE_KEY := "command_schedule_v1"
const MAX_ENTRIES := 16
const MAX_RUNS_PER_FRAME := 4
const TICKS_PER_SECOND := 20.0
const TICKS_PER_DAY := 24000.0
const MAX_DELAY_TICKS := 7.0 * TICKS_PER_DAY
var _queue: Array[Dictionary] = []


func apply(game: Node, args: PackedStringArray) -> String:
    if not _available(game):
        return _text("Comando indisponível. Use /help.")
    if args.size() == 3 and args[1] == "clear":
        var id := args[2]
        if not Functions.has_function(id):
            return _text("Função desconhecida. Veja /help function.")
        var removed := _remove_all(id)
        return _text("Execuções removidas de %s: %d.") % [id, removed]
    if args.size() < 4 or args.size() > 5 or args[1] != "function" or (args.size() == 5 and args[4] not in ["append", "replace"]):
        return _text("Uso: %s") % USAGE
    var id := args[2]
    if not Functions.has_function(id):
        return _text("Função desconhecida. Veja /help function.")
    if not DataPack.routines_enabled(game.meta):
        return _text(DataPack.DISABLED)
    var delay := _seconds(args[3])
    if delay <= 0.0:
        return _text("Use um atraso de 1 a 168.000 ticks.")
    var now: float = game.play_time
    if not is_finite(now) or now < 0.0 or now + delay <= now:
        return _text("Relógio de jogo inválido para agendamento.")
    if args.size() == 5 and args[4] == "append":
        if _queue.size() >= MAX_ENTRIES:
            return _text("A fila de rotinas está cheia (16 execuções).")
    else:
        _remove_all(id)
        if _queue.size() >= MAX_ENTRIES:
            return _text("A fila de rotinas está cheia (16 execuções).")
    _insert({"id": id, "due": now + delay})
    return _text("Rotina %s agendada para daqui a %.2f s de jogo.") % [id, delay]


func tick(game: Node) -> void:
    # Empty queue and not-yet-due paths check only the next run.
    var now: float = game.play_time
    if _queue.is_empty() or now < float(_queue[0]["due"]) or not _available(game) or game.get_tree().paused or not DataPack.routines_enabled(game.meta):
        return
    for _step in MAX_RUNS_PER_FRAME:
        if _queue.is_empty() or now < float(_queue[0]["due"]):
            break
        var entry: Dictionary = _queue.pop_front()
        var id: String = entry["id"]
        var feedback: String = Functions.run(game, id, Callable(game.chat, "_command"), Callable(game.chat, "_execute_query"))
        # The trusted routine already returns a bounded specific status.
        game.hud.add_message(_text("Rotina agendada · %s") % feedback.left(256))


func restore(raw: Variant, now: float) -> void:
    _queue.clear()
    if not raw is Array or not is_finite(now) or now < 0.0:
        return
    for i in range(mini(raw.size(), MAX_ENTRIES)):
        var entry: Variant = raw[i]
        if not entry is Dictionary:
            continue
        var id: Variant = entry.get("id")
        var due: Variant = entry.get("due")
        if not id is String or not Functions.has_function(id) or not (due is int or due is float):
            continue
        var target := float(due)
        if not is_finite(target) or target < 0.0 or target > now + MAX_DELAY_TICKS / TICKS_PER_SECOND:
            continue
        _insert({"id": id, "due": target})


func save_state() -> Array:
    return _queue.duplicate(true)


func has_pending() -> bool:
    return not _queue.is_empty()


func _remove_all(id: String) -> int:
    var removed := 0
    for i in range(_queue.size() - 1, -1, -1):
        if _queue[i]["id"] == id:
            _queue.remove_at(i)
            removed += 1
    return removed


func _insert(entry: Dictionary) -> void:
    # Stable due ordering also preserves insertion order for tied runs.
    for i in range(_queue.size()):
        if float(entry["due"]) < float(_queue[i]["due"]):
            _queue.insert(i, entry)
            return
    _queue.append(entry)


static func _seconds(token: String) -> float:
    if token.is_empty() or token.length() > 24:
        return 0.0
    var unit := token.right(1)
    var value := token.left(token.length() - 1) if unit in ["t", "s", "d"] else token
    if not value.is_valid_float():
        return 0.0
    for ch in value:
        if not ch in "0123456789.":
            return 0.0
    var factor := TICKS_PER_DAY if unit == "d" else (TICKS_PER_SECOND if unit == "s" else 1.0)
    var ticks := roundf(float(value) * factor)
    return ticks / TICKS_PER_SECOND if is_finite(ticks) and ticks >= 1.0 and ticks <= MAX_DELAY_TICKS else 0.0


static func _available(game: Node) -> bool:
    return Functions.can_run(game)


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
