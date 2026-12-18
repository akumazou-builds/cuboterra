extends Node3D
## Guardião plantado. Três placas no chão, uma ordem travada e três pulsos
## espaçados. A arena certifica o piso; este ator nunca altera voxels.

signal defeated
signal damaged(amount: float)
signal deflected
signal phase_changed(phase: StringName)
signal telegraph(points: PackedVector3Array, radius: float, duration: float, spacing: float)
signal impact_at(index: int, point: Vector3, radius: float)
signal cleared

const Ids = preload("res://scripts/core/ids.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const MAX_HP := 48.0
const BODY_RADIUS := 0.72
const BODY_HEIGHT := 1.95
# Medidos no modelo em preparação, pulsos, exposição e recuos. Os martelos
# ampliam a mira apenas na faixa que ocupam, nunca o contato voxel do ator.
const HIT_CORE := AABB(Vector3(-0.80, 0.0, -0.74), Vector3(1.60, 2.13, 1.35))
const HIT_ARMS := AABB(Vector3(-1.26, 0.10, -0.87), Vector3(2.52, 1.32, 1.58))
const HIT_VOLUMES := [HIT_CORE, HIT_ARMS]
const PULSE_COUNT := 3
const WINDUP_TIME := 1.10
const PULSE_SPACING := 0.56
const LAST_PULSE_TAIL := 0.24
const EXPOSED_TIME := 2.65
const MAX_PULSE_RADIUS := 1.15
const PULSE_HEIGHT := 0.82
const PULSE_DAMAGE := 5.0
const PULSE_KNOCKBACK := 3.7
const FLOOR_TOLERANCE := 0.06
const RETRY := 0.25
const CUE_RADIUS := 20.0

var body := Body.new()
var hp := MAX_HP
var phase: StringName = &"idle"
var pulse_index := -1
var _world: Node3D
var _target: Node3D
var _visual: Node3D
var _contacts: RefCounted
var _bounds: AABB
var _radius := 0.0
var _pads := PackedVector3Array()
var _pattern := PackedVector3Array()
var _active := false
var _remaining := 0.0
var _duration := 0.0
var _retry := 0.0
var _pulse_visible := false
@onready var _sfx: Node = get_node_or_null("/root/Sfx")


## Chamar após posicionar o ator em arena.boss. `strikes` contém três
## centros mundiais já alinhados ao piso, com raio e área certificados.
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
    _configure_pads(arena)
    if is_instance_valid(visual) and _visual == null:
        _visual = visual
        add_child(_visual)
    set_active(true)


func _configure_pads(arena: Dictionary) -> void:
    _pads.clear()
    var radius: Variant = arena.get("radius")
    var strikes: Variant = arena.get("strikes")
    if (not radius is float and not radius is int) or not is_finite(float(radius)):
        return
    _radius = minf(float(radius), MAX_PULSE_RADIUS)
    if _radius <= 0.0 or (not strikes is Array and not strikes is PackedVector3Array) or strikes.size() != PULSE_COUNT:
        return
    var corners := Vector3(_radius, 0.0, _radius)
    var selected := PackedVector3Array()
    var separation := _radius * 2.0 + 0.10
    for point: Variant in strikes:
        if not point is Vector3 or not point.is_finite() or not _bounds.has_point(point - corners) \
                or not _bounds.has_point(point + corners):
            return
        for other: Vector3 in selected:
            if Vector2(other.x - point.x, other.z - point.z).length_squared() < separation * separation:
                return
        selected.append(point)
    _pads = selected


func _ready() -> void:
    set_physics_process(false)


func _exit_tree() -> void:
    if is_instance_valid(_contacts):
        _contacts.remove(body)
    _clear_pattern()


func set_active(enabled: bool) -> void:
    var next := enabled and hp > 0.0 and _pads.size() == PULSE_COUNT and _target_available()
    if next == _active:
        return
    _active = next
    set_physics_process(_active)
    if is_instance_valid(_contacts):
        if _active:
            _contacts.track(body)
        else:
            _contacts.remove(body)
    if _active:
        return
    _retry = 0.0
    _clear_pattern()
    if not _active and hp > 0.0 and not is_queued_for_deletion():
        _enter(&"idle")
        if phase == &"idle":
            _pose(0.0)


func hurt(amount: float, from_pos: Vector3, _impulse: float = 1.0) -> void:
    if not _fighting() or not _target_available() or not is_finite(amount) or amount <= 0.0 \
            or not from_pos.is_finite() or not _bounds.has_point(from_pos):
        return
    if phase != &"exposed":
        _play_cue("ferrum_deflect", global_position + Vector3.UP * 0.75, -8.0, 1.12)
        deflected.emit()
        return
    var applied := minf(amount, hp)
    hp = maxf(0.0, hp - applied)
    if hp <= 0.0:
        _enter(&"dead")
        set_active(false)
        if not is_queued_for_deletion():
            _pose(0.0)
            _play_cue("ferrum_break", global_position + Vector3.UP, -3.0, 0.70)
        damaged.emit(applied)
        defeated.emit()
    else:
        damaged.emit(applied)


func raycast_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not _fighting() or not _target_available() or not is_finite(max_distance) or max_distance <= 0.0:
        return -1.0
    if not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
        return -1.0
    var a := to_local(origin)
    var b := to_local(origin + direction.normalized() * max_distance)
    var nearest := INF
    for box: AABB in HIT_VOLUMES:
        if box.has_point(a):
            return 0.0
        var hit: Variant = box.intersects_segment(a, b)
        if hit != null:
            nearest = minf(nearest, origin.distance_to(to_global(hit)))
    return nearest if is_finite(nearest) else -1.0


func _physics_process(delta: float) -> void:
    if not _fighting() or not is_finite(delta) or delta <= 0.0:
        return
    if not _target_available():
        set_active(false)
        return
    # Nem um quadro atrasado pode consumir dois intervalos de golpe.
    var step := minf(delta, 0.10)
    _remaining = maxf(0.0, _remaining - step)
    match phase:
        &"idle":
            _retry = maxf(0.0, _retry - step)
            if _retry == 0.0 and not _warn():
                _retry = RETRY
        &"windup":
            if _remaining == 0.0:
                _enter(&"pulse", PULSE_SPACING)
                if _fighting() and phase == &"pulse":
                    _pulse()
        &"pulse":
            if _remaining == 0.0:
                if pulse_index < PULSE_COUNT - 1:
                    _pulse()
                else:
                    _clear_pattern()
                    if _fighting() and phase == &"pulse":
                        _enter(&"exposed", EXPOSED_TIME)
        &"exposed":
            if _remaining == 0.0:
                _enter(&"idle")
    if _fighting():
        _pose(step)


func _warn() -> bool:
    var nearest := INF
    var first := 0
    var feet := _target.global_position
    for i in _pads.size():
        var point: Vector3 = _pads[i]
        if not _valid_plate(point):
            return false
        var dist := Vector2(point.x - feet.x, point.z - feet.z).length_squared()
        if dist < nearest:
            nearest = dist
            first = i
    _enter(&"windup", WINDUP_TIME)
    if not _fighting() or phase != &"windup" or not _target_available():
        return false
    for i in PULSE_COUNT:
        _pattern.append(_pads[(first + i) % PULSE_COUNT])
    pulse_index = -1
    _play_cue("ferrum_warn", global_position + Vector3.UP * 0.7, -5.0, 0.78)
    telegraph.emit(_pattern.duplicate(), _radius, WINDUP_TIME, PULSE_SPACING)
    if _active and not _target_available():
        set_active(false)
    return true


func _pulse() -> void:
    if not _target_available():
        set_active(false)
        return
    if _pattern.size() != PULSE_COUNT:
        set_active(false)
        return
    pulse_index += 1
    _pulse_visible = false
    var at: Vector3 = _pattern[pulse_index]
    _duration = LAST_PULSE_TAIL if pulse_index == PULSE_COUNT - 1 else PULSE_SPACING
    _remaining = _duration
    # Se alguém fechou uma placa depois do aviso, ela perde o impacto;
    # as outras conservam sua ordem e a guarda só abre no último tempo.
    if not _valid_plate(at):
        return
    _pulse_visible = true
    _play_cue("ferrum_impact", at, -5.0, 1.06 - float(pulse_index) * 0.08)
    impact_at.emit(pulse_index, at, _radius)
    if not _fighting() or phase != &"pulse":
        return
    if not _target_available():
        set_active(false)
        return
    var feet := _target.global_position
    var offset := feet - at
    if offset.y < -FLOOR_TOLERANCE or offset.y > PULSE_HEIGHT \
            or Vector2(offset.x, offset.z).length_squared() > _radius * _radius:
        return
    if not _flat_dry_floor(Vector3(feet.x, at.y, feet.z)) \
            or not _clear_line(at + Vector3.UP * 0.46, feet + Vector3.UP * 0.46):
        return
    if not creative_practice:
        _target.take_damage(PULSE_DAMAGE, global_position, PULSE_KNOCKBACK)


func _valid_plate(at: Vector3) -> bool:
    return _flat_dry_floor(at) and _clear_line(global_position + Vector3.UP * 0.86, at + Vector3.UP * 0.46)


func _flat_dry_floor(point: Vector3) -> bool:
    var x := floori(point.x)
    var z := floori(point.z)
    var y := floori(point.y - FLOOR_TOLERANCE)
    var ground: int = _world.get_block(x, y, z)
    if (not creative_practice and ground not in Anchor.NATURAL_FLOORS) or ground in [Ids.SAND, Ids.GRAVEL]:
        return false
    var height: float = _world.collision_height(x, y, z, point.z, point.x, 0.0)
    return height > 0.0 and absf(float(y) + height - point.y) <= FLOOR_TOLERANCE \
        and _world.get_block(x, y + 1, z) == Ids.AIR


func _clear_line(origin: Vector3, destination: Vector3) -> bool:
    var delta := destination - origin
    var distance := delta.length()
    return distance < 0.001 or _world.raycast(origin, delta, distance, true).is_empty()


func _fighting() -> bool:
    return _active and hp > 0.0 and is_inside_tree() and not is_queued_for_deletion() and not get_tree().paused


func _target_available() -> bool:
    if not is_instance_valid(_world) or not is_instance_valid(_target) or _target.is_queued_for_deletion() \
            or _target.get("spectator") == true or (not creative_practice and _target.get("creative") == true) \
            or not _bounds.has_point(_target.global_position):
        return false
    var stats: Variant = _target.get("stats")
    return not stats is Object or stats.get("dead") != true


func _clear_pattern() -> void:
    if _pattern.is_empty():
        return
    _pattern.clear()
    pulse_index = -1
    cleared.emit()


func _enter(next: StringName, duration: float = 0.0) -> void:
    if phase == next:
        return
    phase = next
    _remaining = duration
    _duration = duration
    phase_changed.emit(next)


func _play_cue(clip: String, at: Vector3, db: float, pitch: float) -> void:
    if is_instance_valid(_sfx):
        _sfx.play_effect_at(clip, at, get_instance_id(), db, pitch, CUE_RADIUS)


func _pose(delta: float) -> void:
    if is_instance_valid(_visual):
        var progress := clampf(1.0 - _remaining / _duration, 0.0, 1.0) if _duration > 0.0 else 0.0
        # Placa invalidada não repete a martelada da marca anterior.
        _visual.set_pose(delta, phase, 1.0 if phase == &"pulse" and not _pulse_visible else progress)
