extends "res://scripts/entities/radial_boss.gd"
## Guardião enraizado. O aviso e a frente de calor compartilham um
## setor certificado; o arco não produz fogo nem altera terreno.
signal telegraph(origin: Vector3, axis: Vector3, reach: float, half_angle: float, duration: float)
signal sweep_advanced(origin: Vector3, axis: Vector3, inner: float, outer: float, half_angle: float, progress: float)

const Anchor = preload("res://scripts/voxel/earth_furnace_anchor.gd")

const MAX_HP := 88.0
const BODY_RADIUS := 0.69
const BODY_HEIGHT := 1.45
# Caixas locais medidas em preparo, varredura, abertura e recuo. A ponta
# da cauda é adorno; a mira do focinho/patas não aumenta o contato físico.
const HIT_TORSO := AABB(Vector3(-0.56, 0.22, -0.62), Vector3(1.12, 1.06, 1.37))
const HIT_HEAD := AABB(Vector3(-0.37, 0.16, -1.08), Vector3(0.74, 0.88, 0.86))
const HIT_FEET := AABB(Vector3(-0.61, 0.0, -0.72), Vector3(1.22, 0.46, 1.40))
const HIT_TAIL_BASE := AABB(Vector3(-0.32, 0.25, 0.40), Vector3(0.77, 0.73, 0.90))
const HIT_VOLUMES := [HIT_TORSO, HIT_HEAD, HIT_FEET, HIT_TAIL_BASE]
const WINDUP_TIME := 1.65
const EXPOSED_TIME := 1.12
const FRONT_SPEED := 4.45
const FRONT_WIDTH := 0.58
const MIN_RANGE := 2.0
const MAX_RANGE := 8.0
const MIN_ANGLE := 0.10
const MAX_ANGLE := 1.05
const SWEEP_DAMAGE := 5.0
const SWEEP_KNOCKBACK := 3.6
const CARDINALS := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]


var sweep_progress: float:
    get:
        return _front_progress
var _fan_origin := Vector3.ZERO
var _fan_axis := Vector3.ZERO
var _fan_cos := 0.0


func _init() -> void:
    super(MAX_HP, &"sweep", WINDUP_TIME, EXPOSED_TIME)


## Chamar após posicionar e orientar o ator no ponto certificado.
## Origem no nível dos pés; fan_axis é horizontal, fan_half_angle em radianos.
func _configure_attack(arena: Dictionary) -> void:
    body.half_w = BODY_RADIUS
    body.height = BODY_HEIGHT
    _reach = 0.0
    var origin_value: Variant = arena.get("fan_origin")
    var axis_value: Variant = arena.get("fan_axis")
    var reach_value: Variant = arena.get("fan_range")
    var angle_value: Variant = arena.get("fan_half_angle")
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
    var cosine := cos(angle)
    # Os extremos X/Z de um arco num AABB são as pontas ou uma direção
    # cardinal que esteja incluída. Só geometria, e apenas ao configurar.
    if not _bounds.has_point(origin + axis.rotated(Vector3.UP, -angle) * reach) \
            or not _bounds.has_point(origin + axis.rotated(Vector3.UP, angle) * reach):
        return
    for cardinal: Vector3 in CARDINALS:
        if axis.dot(cardinal) >= cosine and not _bounds.has_point(origin + cardinal * reach):
            return
    _floor_y = roundi(origin.y) - 1
    if _floor_y < 0 or _floor_y + 2 >= Chunk.HEIGHT:
        return
    _fan_origin = origin
    _fan_axis = axis
    _reach = reach
    _half_angle = angle
    _fan_cos = cosine


func raycast_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not _fighting() or not _target_available():
        return -1.0
    return Targeting.raycast_distance(self, HIT_VOLUMES, origin, direction, max_distance)


func _deflect_cue() -> void:
    _play_cue("ardelume_deflect", global_position + Vector3.UP * 0.60, -8.0, 0.93)


func _defeat_cue() -> void:
    _play_cue("ardelume_extinguish", global_position + Vector3.UP * 0.62, -4.0, 0.70)


func _impact_cue() -> void:
    _play_cue("ardelume_impact", _fan_origin + Vector3.UP * 0.38, -5.0, 0.65)


func _warn(id: int) -> void:
    _enter(&"windup", WINDUP_TIME)
    if not _same_run(id, &"windup"):
        return
    _advertised = true
    if not get_tree().paused:
        _play_cue("ardelume_warn", _fan_origin + Vector3.UP * 0.56, -5.0, 0.74)
    telegraph.emit(_fan_origin, _fan_axis, _reach, _half_angle, WINDUP_TIME)
    _same_run(id, &"windup")


func _advance(id: int, step: float) -> void:
    # Testa a união da posição anterior e atual, sem um buraco radial
    # se a física atrasar. A frente anunciada nunca extrapola o raio.
    var previous_inner := maxf(0.0, _outer - FRONT_WIDTH)
    _outer = minf(_reach, _outer + FRONT_SPEED * step)
    var inner := maxf(0.0, _outer - FRONT_WIDTH)
    _front_progress = _outer / _reach
    sweep_advanced.emit(_fan_origin, _fan_axis, inner, _outer, _half_angle, _front_progress)
    if _continues(id, &"sweep") and not _connected:
        _try_hit(id, previous_inner)


func _try_hit(id: int, inner: float) -> void:
    var feet := _target.global_position
    var relative := feet - _fan_origin
    if relative.y > FLOOR_ABOVE or relative.y < -FLOOR_BELOW:
        return
    relative.y = 0.0
    var radius := relative.length()
    if radius < inner or radius > _outer or relative.dot(_fan_axis) < radius * _fan_cos:
        return
    var x := floori(feet.x)
    var z := floori(feet.z)
    if _world.get_block(x, _floor_y, z) not in Anchor.NATURAL_SUPPORTS \
            or _world.get_block(x, _floor_y + 1, z) != Ids.AIR \
            or _world.get_block(x, _floor_y + 2, z) != Ids.AIR:
        return
    if radius > 0.001 and not _world.raycast(_fan_origin + Vector3.UP * 0.45, relative, radius, true).is_empty():
        return
    # Antes de chamar o escudo/dano nativo. Mesmo bloqueada, a mesma frente
    # não tenta de novo e não consome durabilidade em quadros seguintes.
    _connected = true
    if not creative_practice:
        _target.take_damage(SWEEP_DAMAGE, _fan_origin, SWEEP_KNOCKBACK)
    _same_run(id, &"sweep")
