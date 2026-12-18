extends Node3D
## Guardião enraizado. A coroa anuncia um anel com abertura segura.
## O lado da abertura só muda ao publicar um novo aviso.
signal defeated
signal damaged(amount: float)
signal deflected
signal phase_changed(phase: StringName)
signal telegraph(origin: Vector3, gap_axis: Vector3, reach: float, gap_half_angle: float, duration: float)
signal ring_advanced(origin: Vector3, gap_axis: Vector3, inner: float, outer: float, gap_half_angle: float, progress: float)
signal cleared

const Ids = preload("res://scripts/core/ids.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")

const MAX_HP := 64.0
const BODY_RADIUS := 0.76
const BODY_HEIGHT := 2.05
# Tronco/coroa e mangas medidos nos dois estágios e no recuo.
# As mangas ampliam só a consulta de mira, não o contato físico.
const HIT_CORE := AABB(Vector3(-0.75, 0.0, -0.64), Vector3(1.50, 2.57, 1.36))
const HIT_ARMS := AABB(Vector3(-1.07, 0.38, -0.53), Vector3(2.14, 1.34, 1.20))
const HIT_VOLUMES := [HIT_CORE, HIT_ARMS]
const WINDUP_TIME := 1.48
const EXPOSED_TIME := 2.75
const FRONT_SPEED := 3.65
const FRONT_WIDTH := 0.54
const MIN_RANGE := 2.20
const MAX_RANGE := 3.10
const MIN_ANGLE := 0.28
const MAX_ANGLE := 0.95
const GAP_EDGE_TOLERANCE := 0.00008
const FLOOR_ABOVE := 0.72
const FLOOR_BELOW := 0.12
const RING_DAMAGE := 6.0
const RING_KNOCKBACK := 4.0
const CUE_RADIUS := 20.0

var body := Body.new()
var hp := MAX_HP
var phase: StringName = &"idle"
var ring_progress := 0.0
var ritual_stage := 1
var _world: Node3D
var _target: Node3D
var _visual: Node3D
var _contacts: RefCounted
var _bounds: AABB
var _ring_origin := Vector3.ZERO
var _primary_gap := Vector3.ZERO
var _gap_axis := Vector3.ZERO
var _gap_sign := 1
var _reach := 0.0
var _half_angle := 0.0
var _gap_cos := 0.0
var _floor_y := 0
var _outer := 0.0
var _remaining := 0.0
var _active := false
var _advertised := false
var _connected := false
var _activation := 0
var _leaving := true
@onready var _sfx: Node = get_node_or_null("/root/Sfx")


## Chamar após posicionar e orientar o ator no ponto certificado.
## Origem no nível dos pés; gap_axis é horizontal, gap_half_angle em radianos.
var creative_practice := false


func configure(world: Node3D, duel_bounds: AABB, player: Node3D, visual: Node3D = null,
        arena: Dictionary = {}) -> void:
    set_active(false)
    _world = world
    _target = player
    _bounds = duel_bounds
    _contacts = world.get("contacts") if is_instance_valid(world) else null
    body.pos = global_position
    body.half_w = BODY_RADIUS
    body.height = BODY_HEIGHT
    _configure_ring(arena)
    if is_instance_valid(visual) and _visual == null:
        _visual = visual
        add_child(_visual)
    set_active(true)


func _configure_ring(arena: Dictionary) -> void:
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


func _enter_tree() -> void:
    _leaving = false


func _ready() -> void:
    set_physics_process(false)


func _exit_tree() -> void:
    _leaving = true
    _activation += 1
    _active = false
    if is_instance_valid(_contacts):
        _contacts.remove(body)
    _clear_front()


func set_active(enabled: bool) -> void:
    var next := enabled and hp > 0.0 and _reach > 0.0 and is_inside_tree() \
        and not _leaving and not is_queued_for_deletion() and _target_available()
    if next == _active:
        return
    _active = next
    _activation += 1
    set_physics_process(_active)
    if is_instance_valid(_contacts):
        if _active:
            _contacts.track(body)
        else:
            _contacts.remove(body)
    if _active:
        return
    # Limpa a fase antes dos callbacks síncronos. Uma reativação a partir
    # de cleared já começa neutra e não herda o anel nem o timer antigo.
    var id := _activation
    var went_idle := hp > 0.0 and phase != &"idle"
    if went_idle:
        phase = &"idle"
        _remaining = 0.0
    _clear_front()
    if id == _activation and hp > 0.0 and not is_queued_for_deletion():
        if went_idle:
            phase_changed.emit(&"idle")
        if id == _activation:
            _pose(0.0)


func hurt(amount: float, from_pos: Vector3, _impulse: float = 1.0) -> void:
    if not _fighting() or not _target_available() or not is_finite(amount) or amount <= 0.0 \
            or not from_pos.is_finite() or not _bounds.has_point(from_pos):
        return
    if phase != &"exposed":
        _play_cue("odran_deflect", global_position + Vector3.UP * 0.60, -8.0, 0.93)
        deflected.emit()
        return
    var applied := minf(hp, amount)
    hp -= applied
    if hp > 0.0:
        damaged.emit(applied)
        return
    # Retira o próprio contato antes de publicar a derrota; não toca
    # outros atores que listeners possam criar de forma síncrona.
    set_active(false)
    _enter(&"dead")
    if not is_queued_for_deletion():
        _pose(0.0)
        _play_cue("odran_break", global_position + Vector3.UP * 1.01, -4.0, 0.65)
    damaged.emit(applied)
    defeated.emit()


func raycast_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not _fighting() or not _target_available() or not is_finite(max_distance) or max_distance <= 0.0 \
            or not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
        return -1.0
    var a := to_local(origin)
    var b := to_local(origin + direction.normalized() * max_distance)
    var nearest := INF
    for volume: AABB in HIT_VOLUMES:
        if volume.has_point(a):
            return 0.0
        var hit: Variant = volume.intersects_segment(a, b)
        if hit != null:
            nearest = minf(nearest, origin.distance_to(to_global(hit)))
    return nearest if is_finite(nearest) else -1.0


func _physics_process(delta: float) -> void:
    if not _fighting() or not is_finite(delta) or delta <= 0.0:
        return
    if not _target_available():
        set_active(false)
        return
    var id := _activation
    var step := minf(delta, 0.10)
    _remaining = maxf(0.0, _remaining - step)
    match phase:
        &"idle":
            _warn(id)
        &"windup":
            if _remaining == 0.0:
                _enter(&"ring")
                if _continues(id, &"ring"):
                    _play_cue("odran_impact", _ring_origin + Vector3.UP * 0.48, -5.0, 0.62)
                    _advance(id, step)
        &"ring":
            if not _advertised or _outer >= _reach:
                _clear_front()
                if _continues(id, &"ring"):
                    _enter(&"exposed", EXPOSED_TIME)
            else:
                _advance(id, step)
        &"exposed":
            if _remaining == 0.0:
                _enter(&"idle")
    if id == _activation and _fighting():
        _pose(step)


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
    ring_progress = _outer / _reach
    ring_advanced.emit(_ring_origin, _gap_axis, inner, _outer, _half_angle, ring_progress)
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


func _continues(id: int, expected: StringName) -> bool:
    return _same_run(id, expected) and not get_tree().paused


func _same_run(id: int, expected: StringName) -> bool:
    if id != _activation or not _active or _leaving or is_queued_for_deletion() or phase != expected:
        return false
    if not _target_available():
        set_active(false)
        return false
    return true


func _fighting() -> bool:
    return _active and hp > 0.0 and is_inside_tree() and not is_queued_for_deletion() and not get_tree().paused


func _target_available() -> bool:
    if not is_instance_valid(_world) or not is_instance_valid(_target) or _target.is_queued_for_deletion() \
            or _target.get("spectator") == true or (not creative_practice and _target.get("creative") == true) \
            or not _target.global_position.is_finite() or not _bounds.has_point(_target.global_position):
        return false
    var stats: Variant = _target.get("stats")
    return not stats is Object or stats.get("dead") != true


func _clear_front() -> void:
    var visible := _advertised
    _advertised = false
    _outer = 0.0
    _connected = false
    ring_progress = 0.0
    if visible:
        cleared.emit()


func _enter(next: StringName, duration: float = 0.0) -> void:
    if phase == next:
        return
    phase = next
    _remaining = duration
    phase_changed.emit(next)


func _play_cue(clip: String, at: Vector3, db: float, pitch: float) -> void:
    if is_instance_valid(_sfx):
        _sfx.play_effect_at(clip, at, get_instance_id(), db, pitch, CUE_RADIUS)


func _pose(delta: float) -> void:
    if not is_instance_valid(_visual):
        return
    var progress := 0.0
    match phase:
        &"windup":
            progress = clampf(1.0 - _remaining / WINDUP_TIME, 0.0, 1.0)
        &"ring":
            progress = ring_progress
        &"exposed":
            progress = clampf(1.0 - _remaining / EXPOSED_TIME, 0.0, 1.0)
    _visual.set_pose(delta, phase, progress)
