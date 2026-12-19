extends "res://scripts/entities/timed_boss.gd"
## Guardião enraizado. O encontro fornece margens, direção e pistas molhadas
## já certificadas. A crista só avança dentro da pista anunciada.

signal telegraph(start: Vector3, axis: Vector3, length: float, half_width: float, duration: float)
signal crest_advanced(center: Vector3, axis: Vector3, half_width: float, half_depth: float, progress: float)
signal cleared


const MAX_HP := 46.0
const BODY_RADIUS := 0.72
const BODY_HEIGHT := 1.95
# Medidos no modelo em 360 poses/recuos. As folhas só prolongam a
# mira na frente, abaixo da copa; não alargam o contato real do guardião.
const HIT_CORE := AABB(Vector3(-0.81, 0.0, -0.58), Vector3(1.62, 2.15, 1.18))
const HIT_GATES := AABB(Vector3(-0.77, 0.50, -0.97), Vector3(1.54, 1.21, 0.42))
const HIT_VOLUMES := [HIT_CORE, HIT_GATES]
const AXES := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
const WINDUP_TIME := 1.16
const EXPOSED_TIME := 2.70
const WAVE_SPEED := 4.6
const WAVE_HALF_DEPTH := 0.30
const HALF_WIDTH_LIMIT := 0.48
const MAX_LANE_LENGTH := 8.0
const WAVE_HEIGHT_ABOVE := 0.49
const WAVE_HEIGHT_BELOW := 0.77
const WAVE_DAMAGE := 5.0
const WAVE_KNOCKBACK := 3.4
const RETRY := 0.22

var wave_origin := Vector3.INF
var crest_center := Vector3.INF
var wave_progress := 0.0
var _axis := Vector3.ZERO
var _lateral := Vector3.ZERO
var _center_start := Vector3.ZERO
var _offsets: Array[float] = []
var _length := 0.0
var _half_width := 0.0
var _first_cell_y := -1
var _front_cell := Vector3i.ZERO
var _advanced := 0.0
var _wave_done := false
var _connected := false


func _init() -> void:
    super(MAX_HP, RETRY, HIT_VOLUMES)


## Chame após posicionar/orientar o ator em arena.boss. A arena informa
## os centros da primeira e da última célula de água, na altura da borda.
func configure(world: Node3D, duel_bounds: AABB, target: Node3D, visual: Node3D = null,
        arena: Dictionary = {}) -> void:
    set_active(false)
    _world = world
    _target = target
    _bounds = duel_bounds
    _contacts = world.get("contacts") if is_instance_valid(world) else null
    body.pos = global_position
    body.half_w = BODY_RADIUS
    body.height = BODY_HEIGHT
    _configure_lanes(arena)
    if is_instance_valid(visual) and _visual == null:
        _visual = visual
        add_child(_visual)
    set_active(true)


func _configure_lanes(arena: Dictionary) -> void:
    _offsets.clear()
    var start: Variant = arena.get("wave_from")
    var endpoint: Variant = arena.get("wave_to")
    var dir: Variant = arena.get("lane_axis")
    var aperture: Variant = arena.get("half_width")
    if not start is Vector3 or not endpoint is Vector3 or not dir is Vector3 \
            or dir not in AXES or (not aperture is float and not aperture is int):
        return
    if not start.is_finite() or not endpoint.is_finite() or not is_finite(float(aperture)):
        return
    _axis = dir
    _lateral = Vector3(-_axis.z, 0.0, _axis.x)
    var delta: Vector3 = endpoint - start
    _length = delta.dot(_axis)
    if _length < 1.0 or _length > MAX_LANE_LENGTH or absf(_length - roundf(_length)) > 0.01 \
            or not delta.is_equal_approx(_axis * _length) \
            or absf(start.x - floorf(start.x) - 0.5) > 0.01 \
            or absf(start.z - floorf(start.z) - 0.5) > 0.01:
        return
    _half_width = clampf(float(aperture), 0.0, HALF_WIDTH_LIMIT)
    _first_cell_y = floori(start.y - 0.05)
    if _first_cell_y < 1 or _first_cell_y > 126 or _half_width < 0.15:
        return
    _center_start = Vector3(start.x, float(_first_cell_y) + Ids.water_height(Ids.WATER), start.z)
    var candidates: Variant = arena.get("lane_offsets", [-1.0, 0.0, 1.0])
    if not candidates is Array:
        return
    for value: Variant in candidates:
        if not value is float and not value is int:
            continue
        var offset := float(value)
        if not is_finite(offset) or absf(offset) > 1.0 or offset != roundf(offset) or offset in _offsets:
            continue
        var first := _center_start + _lateral * offset - _axis * WAVE_HALF_DEPTH
        var last := first + _axis * (_length + 2.0 * WAVE_HALF_DEPTH)
        var side := _lateral * _half_width
        if _bounds.has_point(first + side) and _bounds.has_point(first - side) \
                and _bounds.has_point(last + side) and _bounds.has_point(last - side):
            _offsets.append(offset)


func _attack_ready() -> bool:
    return not _offsets.is_empty()


func _deflect_cue() -> void:
    _play_cue("barao_deflect", global_position + Vector3.UP * 0.78, -9.0, 0.76)


func _defeat_cue() -> void:
    _play_cue("barao_break", global_position + Vector3.UP, -3.0, 0.76)


func _step_attack(step: float) -> void:
    match phase:
        &"windup":
            if _remaining == 0.0:
                _launch()
        &"wave":
            if _wave_done:
                _finish_wave()
            else:
                _advance(minf(_length, _advanced + step * WAVE_SPEED))


func _warn() -> bool:
    var lateral := (_target.global_position - _center_start).dot(_lateral)
    var start := Vector3.INF
    var best := INF
    # Até três pares de pontos de uma geometria já certificada. Sem busca
    # em voxels intermediários até a crista chegar perto de cada célula.
    for offset: float in _offsets:
        var miss := absf(offset - lateral)
        var candidate := _center_start + _lateral * offset
        if miss < best and _lane_ends_wet(candidate):
            start = candidate
            best = miss
    if not start.is_finite():
        return false
    _enter(&"windup", WINDUP_TIME)
    if not _fighting() or phase != &"windup" or not _target_available():
        return false
    wave_origin = start
    _play_cue("barao_warn", global_position + Vector3.UP * 0.8, -5.0, 0.78)
    telegraph.emit(start - _axis * WAVE_HALF_DEPTH, _axis, _length + 2.0 * WAVE_HALF_DEPTH,
        _half_width, WINDUP_TIME)
    if _active and not _target_available():
        set_active(false)
    return true


func _launch() -> void:
    if not wave_origin.is_finite() or not _lane_ends_wet(wave_origin):
        _finish_wave()
        return
    _advanced = 0.0
    wave_progress = 0.0
    _wave_done = false
    _connected = false
    _front_cell = Vector3i(0, -1, 0)
    _enter(&"wave", _length / WAVE_SPEED)
    if not _fighting() or phase != &"wave":
        return
    if not _target_available():
        set_active(false)
        return
    _play_cue("barao_impact", wave_origin, -4.5, 0.79)
    _advance(0.0)


func _advance(distance: float) -> void:
    var center := wave_origin + _axis * distance
    # O topo da frente nunca ultrapassa uma célula seca. Com delta limitado,
    # a borda anda <1 voxel por passo e não pode pular uma célula no teste.
    var leading := _water_cell(center + _axis * WAVE_HALF_DEPTH)
    if leading != _front_cell:
        if not _wet(leading):
            _finish_wave()
            return
        _front_cell = leading
    var previous := _advanced
    _advanced = distance
    wave_progress = distance / _length
    crest_center = center
    _wave_done = distance >= _length
    crest_advanced.emit(center, _axis, _half_width, WAVE_HALF_DEPTH, wave_progress)
    if not _fighting() or phase != &"wave":
        return
    # Até ouvintes síncronos podem retirar o alvo antes de conferir dano.
    if not _target_available():
        set_active(false)
    elif not _connected:
        _try_hit(previous, distance)


func _try_hit(previous: float, distance: float) -> void:
    var feet := _target.global_position
    var relative := feet - wave_origin
    var along := relative.dot(_axis)
    if along < previous - WAVE_HALF_DEPTH or along > distance + WAVE_HALF_DEPTH \
            or absf(relative.dot(_lateral)) > _half_width:
        return
    var height := 1.8
    var target_body: Variant = _target.get("body")
    if target_body is Object:
        var collider_height: Variant = target_body.get("height")
        if collider_height is float or collider_height is int:
            height = clampf(float(collider_height), 1.0, 2.2)
    if relative.y > WAVE_HEIGHT_ABOVE or relative.y + height < -WAVE_HEIGHT_BELOW \
            or not _wet(_water_cell(feet)):
        return
    # Conta a tentativa antes do dano: escudo, invulnerabilidade ou
    # retorno síncrono de outro sinal nunca geram novo golpe nesta onda.
    _connected = true
    if not creative_practice:
        _target.take_damage(WAVE_DAMAGE, global_position, WAVE_KNOCKBACK)


func _lane_ends_wet(start: Vector3) -> bool:
    return _wet(_water_cell(start)) and _wet(_water_cell(start + _axis * _length))


func _water_cell(point: Vector3) -> Vector3i:
    return Vector3i(floori(point.x), _first_cell_y, floori(point.z))


func _wet(cell: Vector3i) -> bool:
    # No treino mostramos a crista mesmo em piso seco, sem criar fontes.
    return creative_practice or _world.get_block(cell.x, cell.y, cell.z) == Ids.WATER


func _finish_wave() -> void:
    _clear_attack()
    if _fighting() and phase in [&"windup", &"wave"]:
        _enter(&"exposed", EXPOSED_TIME)


func _clear_attack() -> void:
    if not wave_origin.is_finite():
        return
    wave_origin = Vector3.INF
    crest_center = Vector3.INF
    wave_progress = 0.0
    cleared.emit()


func _pose_progress(progress: float) -> float:
    return wave_progress if phase == &"wave" else progress
