extends RefCounted
## Experiência em níveis e pontos inteiros da faixa atual, não XP acumulado de carreira.

signal changed

const MAX_LEVEL := 10000
const MAX_COMMAND_DELTA := 1000000000
const SELF_TARGETS := ["@s", "@p", "@a"]
const USAGE := "Uso: /experience add|set <alvo> <quantidade> [points|levels], ou /experience query <alvo> <points|levels>"

var _level := 0
var _points := 0

var level: int:
    get:
        return _level

var points: int:
    get:
        return _points


static func required_for_next(current_level: int) -> int:
    var l := clampi(current_level, 0, MAX_LEVEL)
    if l >= 31:
        return 9 * l - 158
    if l >= 16:
        return 5 * l - 38
    return 2 * l + 7


static func _points_at_level(l: int) -> int:
    if l <= 16:
        return l * (l + 6)
    if l <= 31:
        var d := l - 16
        @warning_ignore("integer_division")
        return 352 + 42 * d + 5 * d * (d - 1) / 2
    var d := l - 31
    @warning_ignore("integer_division")
    return 1507 + 121 * d + 9 * d * (d - 1) / 2


func restore(data: Variant) -> void:
    if not data is Dictionary:
        _replace(0, 0)
        return
    var saved_level := _read_integer(data.get("level"), MAX_LEVEL)
    var saved_points := _read_integer(data.get("points"), required_for_next(saved_level) - 1)
    _replace(saved_level, saved_points)


static func _read_integer(value: Variant, bound: int) -> int:
    if not (value is int or value is float):
        return 0
    var number := float(value)
    if not is_finite(number) or number < 0.0 or number > float(bound) or number != floorf(number):
        return 0
    return int(number)


func save_state() -> Dictionary:
    return {"level": level, "points": points}


## Retorna se a experiência efetivamente mudou. Rejeita prêmio negativo e satura no teto.
func award(amount: int) -> bool:
    if amount <= 0:
        return false
    return _add_points(amount)


func _add_points(amount: int) -> bool:
    var current := _points_at_level(level) + points
    var maximum := _points_at_level(MAX_LEVEL) + required_for_next(MAX_LEVEL) - 1
    # Limita o delta antes da soma; não estoura nem com int64 vindo de outro sistema.
    var target := current + clampi(amount, -current, maximum - current)
    var lo := 0
    var hi := MAX_LEVEL
    while lo < hi:
        var mid := (lo + hi + 1) >> 1
        if _points_at_level(mid) <= target:
            lo = mid
        else:
            hi = mid - 1
    return _replace(lo, target - _points_at_level(lo))


func _set_level(next: int) -> bool:
    @warning_ignore("integer_division")
    var scaled := points * required_for_next(next) / required_for_next(level)
    return _replace(next, scaled)


func _replace(next_level: int, next_points: int) -> bool:
    if next_level == level and next_points == points:
        return false
    _level = next_level
    _points = next_points
    changed.emit()
    return true


## Recebe tokens com o nome do comando em args[0]. Permissões ficam no chat.
func query_value(target: String, unit: String) -> Variant:
    if target not in SELF_TARGETS or unit not in ["points", "levels"]:
        return null
    return level if unit == "levels" else points


func command(args: PackedStringArray) -> String:
    if args.size() < 4 or args.size() > 5:
        return _tr(USAGE)
    var action := args[1]
    if action not in ["query", "add", "set"]:
        return _tr(USAGE)
    if args[2] not in SELF_TARGETS:
        return _tr("Use @s, @p ou @a para o jogador local.")
    if action == "query":
        if args.size() != 4:
            return _tr(USAGE)
        var queried: Variant = query_value(args[2], args[3])
        if queried == null:
            return _tr(USAGE)
        return _tr("Nível de experiência: %d.") % queried if args[3] == "levels" else _tr("Pontos de experiência neste nível: %d.") % queried
    var unit := args[4] if args.size() == 5 else "points"
    if unit not in ["points", "levels"] or args[3].length() > 11 or not args[3].is_valid_int():
        return _tr(USAGE)
    var amount := int(args[3])
    if amount < -MAX_COMMAND_DELTA or amount > MAX_COMMAND_DELTA:
        return _tr("Quantidade de experiência fora do limite.")
    if action == "set":
        if amount < 0:
            return _tr("A experiência não pode ser definida como negativa.")
        if unit == "levels":
            if amount > MAX_LEVEL:
                return _tr("O nível máximo de experiência é %d.") % MAX_LEVEL
            _set_level(amount)
        elif amount >= required_for_next(level):
            return _tr("Este nível aceita de 0 a %d pontos.") % (required_for_next(level) - 1)
        else:
            _replace(level, amount)
    elif unit == "levels":
        var next := level + amount
        if next < 0:
            _replace(0, 0)
        else:
            _set_level(mini(next, MAX_LEVEL))
    else:
        _add_points(amount)
    return _tr("Experiência: nível %d · %d/%d pontos.") % [level, points, required_for_next(level)]


static func _tr(message: String) -> String:
    return String(TranslationServer.translate(message))
