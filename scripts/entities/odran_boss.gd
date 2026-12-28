extends "res://scripts/entities/radial_boss.gd"
## Guardião enraizado. A coroa anuncia um anel com abertura segura.
## O lado da abertura só muda ao publicar um novo aviso.
signal telegraph(origin: Vector3, gap_axis: Vector3, reach: float, gap_half_angle: float, duration: float)
signal ring_advanced(origin: Vector3, gap_axis: Vector3, inner: float, outer: float, gap_half_angle: float, progress: float)

const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")

const MAX_HP := 124.0
const BODY_RADIUS := 0.76
const BODY_HEIGHT := 2.05
# Tronco/coroa e mangas medidos nos dois estágios e no recuo.
# As mangas ampliam só a consulta de mira, não o contato físico.
const HIT_CORE := AABB(Vector3(-0.75, 0.0, -0.64), Vector3(1.50, 2.57, 1.36))
const HIT_ARMS := AABB(Vector3(-1.07, 0.38, -0.53), Vector3(2.14, 1.34, 1.20))
const HIT_VOLUMES := [HIT_CORE, HIT_ARMS]
const WINDUP_TIME := 1.48
const EXPOSED_TIME := 0.98
const FRONT_SPEED := 3.65
const FRONT_WIDTH := 0.54
const MIN_RANGE := 2.20
const MAX_RANGE := 3.10
const MIN_ANGLE := 0.28
const MAX_ANGLE := 0.95
const GAP_EDGE_TOLERANCE := 0.00008
const RING_DAMAGE := 6.0
const RING_KNOCKBACK := 4.0

var ring_progress: float:
    get:
        return _front_progress
var ritual_stage := 1
var _ring_origin := Vector3.ZERO
var _primary_gap := Vector3.ZERO
var _gap_axis := Vector3.ZERO
var _gap_sign := 1
var _gap_cos := 0.0


func _init() -> void:
    super(MAX_HP, &"ring", WINDUP_TIME, EXPOSED_TIME)


## Chamar após posicionar e orientar o ator no ponto certificado.
## Origem no nível dos pés; gap_axis é horizontal, gap_half_angle em radianos.
func _configure_attack(arena: Dictionary) -> void:
    body.half_w = BODY_RADIUS
    body.height = BODY_HEIGHT
    _reach = 0.0
    var origin_value: Variant = arena.get("ring_origin")
    var axis_value: Variant = arena.get("gap_axis")
    var reach_value: Variant = arena.get("ring_range")
    var angle_value: Variant = arena.get("gap_half_angle")
    if not origin_value is Vector3 or not axis_value is Vector3 \
            or (not reach_value is float and not reach_value is int) \
            or (not angle_value is float and not angle_value is int):
        return
    var origin: Vector3 = origin_value
    var axis: Vector3 = axis_value
    var reach := float(reach_value)
    var angle := float(angle_value)
    if not origin.is_finite() or not axis.is_finite() or not is_finite(reach) or not is_finite(angle) \
            or absf(axis.y) > 0.001 or axis.is_zero_approx() or reach < MIN_RANGE or reach > MAX_RANGE \
            or angle < MIN_ANGLE or angle > MAX_ANGLE or not _bounds.has_point(origin) \
            or not _bounds.has_point(global_position) or absf(origin.y - roundf(origin.y)) > 0.01:
        return
    axis.y = 0.0
    if axis.is_zero_approx():
        return
    axis = axis.normalized()
    # As duas aberturas possíveis ficam dentro do disco já certificado.
    var margin := Vector3(reach, 0.0, reach)
    if not _bounds.has_point(origin - margin) or not _bounds.has_point(origin + margin):
        return
    _floor_y = roundi(origin.y) - 1
    if _floor_y < 0 or _floor_y + 2 >= Chunk.HEIGHT:
        return
    _ring_origin = origin
    _primary_gap = axis
    _gap_axis = axis
    _gap_sign = 1
    _reach = reach
    _half_angle = angle
    _gap_cos = cos(angle)


func raycast_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not _fighting() or not _target_available():
        return -1.0
    return Targeting.raycast_distance(self, HIT_VOLUMES, origin, direction, max_distance)


func _deflect_cue() -> void:
    _play_cue("odran_deflect", global_position + Vector3.UP * 0.60, -8.0, 0.93)


func _defeat_cue() -> void:
    _play_cue("odran_break", global_position + Vector3.UP * 1.01, -4.0, 0.65)


func _impact_cue() -> void:
    _play_cue("odran_impact", _ring_origin + Vector3.UP * 0.48, -5.0, 0.62)


func _warn(id: int) -> void:
    _enter(&"windup", WINDUP_TIME)
    if not _same_run(id, &"windup"):
        return
    var next_stage := 2 if hp < MAX_HP * 0.5 else 1
    _gap_sign = -_gap_sign if next_stage == 2 else 1
    _gap_axis = _primary_gap * _gap_sign
    if next_stage != ritual_stage:
        ritual_stage = next_stage
        if is_instance_valid(_visual) and _visual.has_method("set_ritual_stage"):
            _visual.set_ritual_stage(ritual_stage == 2)
    _advertised = true
    if not get_tree().paused:
        _play_cue("odran_warn", _ring_origin + Vector3.UP * 0.86, -5.0, 0.76)
    telegraph.emit(_ring_origin, _gap_axis, _reach, _half_angle, WINDUP_TIME)
    _same_run(id, &"windup")


func _advance(id: int, step: float) -> void:
    # Testa a união da posição anterior e atual, sem um buraco radial
    # se a física atrasar. A frente anunciada nunca extrapola o raio.
    var previous_inner := maxf(0.0, _outer - FRONT_WIDTH)
    _outer = minf(_reach, _outer + FRONT_SPEED * step)
    var inner := maxf(0.0, _outer - FRONT_WIDTH)
    _front_progress = _outer / _reach
    ring_advanced.emit(_ring_origin, _gap_axis, inner, _outer, _half_angle, _front_progress)
    if _continues(id, &"ring") and not _connected:
        _try_hit(id, previous_inner)


func _try_hit(id: int, inner: float) -> void:
    var feet := _target.global_position
    var relative := feet - _ring_origin
    if relative.y > FLOOR_ABOVE or relative.y < -FLOOR_BELOW:
        return
    relative.y = 0.0
    var radius := relative.length()
    # O centro não tem direção. Nas bordas, tolerância submilimétrica
    # compensa o arredondamento da posição mundial a favor do vão seguro.
    if radius <= 0.001 or radius < inner or radius > _outer \
            or relative.dot(_gap_axis) + GAP_EDGE_TOLERANCE >= radius * _gap_cos:
        return
    var x := floori(feet.x)
    var z := floori(feet.z)
    var support: int = _world.get_block(x, _floor_y, z)
    if support not in Anchor.NATURAL_FLOORS or Chunk.falls(support) \
            or _world.get_block(x, _floor_y + 1, z) != Ids.AIR \
            or _world.get_block(x, _floor_y + 2, z) != Ids.AIR:
        return
    if not _world.raycast(_ring_origin + Vector3.UP * 0.45, relative, radius, true).is_empty():
        return
    # Antes de chamar o escudo/dano nativo. Mesmo bloqueada, a mesma frente
    # não tenta de novo e não consome durabilidade em quadros seguintes.
    _connected = true
    if not creative_practice:
        _target.take_damage(RING_DAMAGE, _ring_origin, RING_KNOCKBACK)
    _same_run(id, &"ring")
