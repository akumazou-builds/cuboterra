extends RefCounted
## Faixas de proximidade e tendência da posição mundial do jogador.

const WINDOW_SECONDS := 60.0
const SAMPLE_SECONDS := 1.0
const SECTION_COUNT := 8

var displacement := Vector3.ZERO
var revision: int = 0
var _clock: float = 0.0
var _next_sample: float = SAMPLE_SECONDS
var _times := PackedFloat64Array()
var _positions := PackedVector3Array()
var _horizontal := Vector2.ZERO
var _vertical: int = 0
var _ranked_horizontal := Vector2.ZERO


func reset(position: Vector3) -> void:
    _clock = 0.0
    _next_sample = SAMPLE_SECONDS
    _times = PackedFloat64Array([0.0])
    _positions = PackedVector3Array([position])
    # Reiniciar a janela também é válido para teletransportes sem mudança de rumo.
    # Só invalide as filas se as pontuações puderem mudar.
    var ranked := _vertical != 0 or not _horizontal.is_zero_approx() or not _ranked_horizontal.is_zero_approx()
    _update_trend(Vector3.ZERO)
    _ranked_horizontal = Vector2.ZERO
    if ranked:
        revision += 1


func record(position: Vector3, delta: float) -> void:
    if _times.is_empty():
        reset(position)
        return
    _clock += maxf(0.0, delta)
    if _clock + 0.00001 < _next_sample:
        return
    _next_sample = _clock + SAMPLE_SECONDS
    _times.append(_clock)
    _positions.append(position)
    var cutoff: float = _clock - WINDOW_SECONDS
    while _times.size() > 2 and _times[1] <= cutoff:
        _times.remove_at(0)
        _positions.remove_at(0)
    var start: Vector3 = _positions[0]
    if cutoff > _times[0]:
        var weight: float = (cutoff - _times[0]) / (_times[1] - _times[0])
        start = start.lerp(_positions[1], clampf(weight, 0.0, 1.0))
    var old_vertical: int = _vertical
    _update_trend(position - start)
    if _ranked_horizontal.distance_squared_to(_horizontal) > 0.003 or old_vertical != _vertical:
        _ranked_horizontal = _horizontal
        revision += 1


func _update_trend(offset: Vector3) -> void:
    displacement = offset
    var horizontal := Vector2(offset.x, offset.z)
    _horizontal = horizontal.normalized() if horizontal.length_squared() >= 16.0 else Vector2.ZERO
    _vertical = int(signf(offset.y)) if absf(offset.y) >= 3.0 else 0


static func base_level(distance_squared: int) -> int:
    if distance_squared <= 1:
        return 6
    if distance_squared <= 9:
        return 5
    if distance_squared <= 36:
        return 4
    if distance_squared <= 100:
        return 3
    return 2 if distance_squared <= 256 else 1


func _horizontal_bonus(offset: Vector2i) -> int:
    if _horizontal.is_zero_approx() or offset == Vector2i.ZERO:
        return 0
    return 1 if Vector2(offset).normalized().dot(_horizontal) >= 0.55 else 0


func chunk_level(offset: Vector2i) -> int:
    var base: int = base_level(offset.length_squared())
    return 6 if base == 6 else mini(5, base + _horizontal_bonus(offset))


func section_level(offset: Vector2i, height_difference: float) -> int:
    var height_penalty: int = maxi(0, floori((absf(height_difference) - 8.0) / 32.0))
    var base: int = clampi(base_level(offset.length_squared()) - height_penalty, 1, 6)
    if base == 6:
        return 6
    var rising_toward_section: bool = float(_vertical) * height_difference >= 8.0
    var bonus: int = maxi(_horizontal_bonus(offset), int(rising_toward_section))
    return mini(5, base + bonus)


func chunk_score(offset: Vector2i) -> int:
    return chunk_level(offset) * 1000000 - offset.length_squared()


func section_score(offset: Vector2i, height_difference: float) -> int:
    var level: int = section_level(offset, height_difference)
    var vertical_tie: int = 32 if level < 6 and float(_vertical) * height_difference >= 8.0 else 0
    return level * 1000000 - 256 * offset.length_squared() - roundi(absf(height_difference)) + vertical_tie


func section_order(offset: Vector2i, player_y: float) -> Array[int]:
    var sections: Array[int] = []
    var scores := PackedInt32Array()
    scores.resize(SECTION_COUNT)
    for sy in range(SECTION_COUNT):
        sections.append(sy)
        scores[sy] = section_score(offset, sy * 16 + 8.0 - player_y)
    sections.sort_custom(func(a: int, b: int) -> bool: return scores[a] > scores[b])
    return sections
