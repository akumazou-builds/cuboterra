extends RefCounted
## O HUD guarda um minuto de trajeto. A fila usa apenas o movimento recente.

const WINDOW_SECONDS := 60.0
const SAMPLE_SECONDS := 1.0
const HEADING_SECONDS := 0.125
const ROUTE_COSINE := 0.65
const SECTION_COUNT := 8

var displacement := Vector3.ZERO
var revision: int = 0
var _clock: float = 0.0
var _next_sample: float = SAMPLE_SECONDS
var _times := PackedFloat64Array()
var _positions := PackedVector3Array()
var travel := Vector2.ZERO
var fast_travel := false
var _last_position := Vector3.ZERO
var _last_time := 0.0
var _look := Vector2.ZERO
var _vertical: int = 0


func reset(position: Vector3) -> void:
    _clock = 0.0
    _next_sample = SAMPLE_SECONDS
    _times = PackedFloat64Array([0.0])
    _positions = PackedVector3Array([position])
    _last_position = position
    _last_time = 0.0
    displacement = Vector3.ZERO
    if _vertical != 0 or travel != Vector2.ZERO:
        revision += 1
    travel = Vector2.ZERO
    fast_travel = false
    _vertical = 0


func set_view(forward: Vector3) -> void:
    var look := Vector2(forward.x, forward.z)
    look = look.normalized() if look.length_squared() > 0.01 else Vector2.ZERO
    if look.distance_squared_to(_look) > 0.04:
        _look = look
        if travel == Vector2.ZERO:
            revision += 1


func record(position: Vector3, delta: float) -> void:
    if _times.is_empty():
        reset(position)
        return
    _clock += maxf(0.0, delta)
    var elapsed := _clock - _last_time
    if elapsed >= HEADING_SECONDS:
        var velocity := (position - _last_position) / elapsed
        _last_time = _clock
        _last_position = position
        var motion := Vector2(velocity.x, velocity.z)
        var heading := motion.normalized() if motion.length_squared() >= 0.25 else Vector2.ZERO
        var vertical := int(signf(velocity.y)) if absf(velocity.y) >= 2.0 else 0
        var fast := motion.length_squared() > 40.0 * 40.0
        _vertical = vertical
        if heading.distance_squared_to(travel) > 0.02 or fast != fast_travel:
            travel = heading
            fast_travel = fast
            revision += 1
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
    displacement = position - start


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


func on_route(offset: Vector2i) -> bool:
    return travel != Vector2.ZERO and Vector2(offset).normalized().dot(travel) >= ROUTE_COSINE


func chunk_level(offset: Vector2i) -> int:
    var base: int = base_level(offset.length_squared())
    return base if base >= 5 else base + int(on_route(offset))


func chunk_score(offset: Vector2i) -> int:
    var distance_squared := offset.length_squared()
    var direction := _look if travel == Vector2.ZERO else travel
    var alignment := Vector2(offset).normalized().dot(direction)
    var level := base_level(distance_squared)
    if level < 5 and travel != Vector2.ZERO and alignment >= ROUTE_COSINE:
        level += 1
    # Dentro dos três primeiros chunks, o rumo só desempata distâncias iguais.
    var weight := 96 if level >= 5 else 2048
    return level * 1000000 - 256 * distance_squared + roundi(alignment * weight)


func section_order(player_y: float, ymax: int, surface_only: bool) -> Array[int]:
    var sections: Array[int] = []
    var top := clampi(ymax >> 4, 0, SECTION_COUNT - 1)
    var first := top if surface_only else clampi(floori(player_y) >> 4, 0, top)
    sections.append(first)
    # Próximo do jogador, começar na altura dos pés. Na subida ou descida,
    # a próxima faixa no sentido do movimento vem antes da faixa oposta.
    var up_first := _vertical > 0 or (_vertical == 0 and player_y >= first * 16 + 8)
    var step := 1 if up_first else -1
    for distance in range(1, maxi(first, top - first) + 1):
        var next := first + distance * step
        var other := first - distance * step
        if next >= 0 and next <= top:
            sections.append(next)
        if other >= 0 and other <= top:
            sections.append(other)
    # Mesmo se o topo baixar, retirar a geometria antiga das seções vazias.
    for sy in range(top + 1, SECTION_COUNT):
        sections.append(sy)
    return sections
