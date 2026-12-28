extends "res://scripts/entities/timed_boss.gd"
## Guardião plantado. Três placas no chão, uma ordem travada e três pulsos
## espaçados. A arena certifica o piso; este ator nunca altera voxels.

signal telegraph(points: PackedVector3Array, radius: float, duration: float, spacing: float)
signal impact_at(index: int, point: Vector3, radius: float)
signal cleared

const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")

const MAX_HP := 92.0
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
const EXPOSED_TIME := 2.35
const MAX_PULSE_RADIUS := 1.15
const PULSE_HEIGHT := 0.82
const PULSE_DAMAGE := 5.0
const PULSE_KNOCKBACK := 3.7
const FLOOR_TOLERANCE := 0.06
const RETRY := 0.25

var pulse_index := -1
var _radius := 0.0
var _pads := PackedVector3Array()
var _pattern := PackedVector3Array()
var _pulse_visible := false


func _init() -> void:
    super(MAX_HP, RETRY, HIT_VOLUMES)


## Chamar após posicionar o ator em arena.boss. `strikes` contém três
## centros mundiais já alinhados ao piso, com raio e área certificados.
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


func _attack_ready() -> bool:
    return _pads.size() == PULSE_COUNT


func _deflect_cue() -> void:
    _play_cue("ferrum_deflect", global_position + Vector3.UP * 0.75, -8.0, 1.12)


func _defeat_cue() -> void:
    _play_cue("ferrum_break", global_position + Vector3.UP, -3.0, 0.70)


func _step_attack(_step: float) -> void:
    match phase:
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
                    _clear_attack()
                    if _fighting() and phase == &"pulse":
                        _enter(&"exposed", EXPOSED_TIME)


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


func _clear_attack() -> void:
    if _pattern.is_empty():
        return
    _pattern.clear()
    pulse_index = -1
    cleared.emit()


func _pose_progress(progress: float) -> float:
    # Placa invalidada não repete a martelada da marca anterior.
    return 1.0 if phase == &"pulse" and not _pulse_visible else progress
