extends Node3D
## Guardião enraizado. A arena pronta e o jogador são fornecidos pelo encontro;
## a cruz reflete nos eixos do mundo e só consulta piso e visada localmente.

signal defeated
signal damaged(amount: float)
signal deflected
signal phase_changed(phase: StringName)
signal telegraph(center: Vector3, half_length: float, half_width: float, seconds: float)
signal telegraph_cleared
signal refraction_at(center: Vector3, half_length: float, half_width: float)

const Ids = preload("res://scripts/core/ids.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const MAX_HP := 42.0
const BODY_RADIUS := 0.71
const BODY_HEIGHT := 1.95
# Silhueta local medida nas poses, inclusive recuo. A copa estreita e as
# placas laterais não precisam alargar a colisão ou a mira em todos os eixos.
const HIT_CORE := AABB(Vector3(-0.73, 0.0, -0.58), Vector3(1.46, 2.26, 1.10))
const HIT_PANES := AABB(Vector3(-1.08, 0.67, -0.62), Vector3(2.19, 1.31, 1.08))
const HIT_VOLUMES := [HIT_CORE, HIT_PANES]
const WINDUP_TIME := 1.24
const REFRACTION_TIME := 0.28
const EXPOSED_TIME := 2.65
const CROSS_HALF_LENGTH := 4.0
const CROSS_HALF_WIDTH := 0.72
const REFRACTION_HEIGHT := 0.82
const REFRACTION_DAMAGE := 6.0
const REFRACTION_KNOCKBACK := 4.0
const VISIBILITY_RETRY := 0.19
const FLOOR_TOLERANCE := 0.06
const CUE_RADIUS := 20.0

var body := Body.new()
var hp := MAX_HP
var phase: StringName = &"idle"
var attack_center := Vector3.INF
var cross_half_length := 0.0
var _world: Node3D
var _target: Node3D
var _visual: Node3D
var _contacts: RefCounted
var _bounds: AABB
var _active := false
var _remaining := 0.0
var _duration := 0.0
var _retry := 0.0
@onready var _sfx: Node = get_node_or_null("/root/Sfx")


## Posicione sobre `arena.boss` antes de configurar. O comprimento é uma
## meia extensão nos quatro sentidos, não um raio circular.
var creative_practice := false


func configure(world: Node3D, duel_bounds: AABB, player: Node3D, visual: Node3D = null,
        half_length: float = CROSS_HALF_LENGTH) -> void:
    set_active(false)
    _world = world
    _target = player
    _bounds = duel_bounds
    _contacts = world.get("contacts") if is_instance_valid(world) else null
    body.pos = global_position
    body.half_w = BODY_RADIUS
    body.height = BODY_HEIGHT
    cross_half_length = 0.0
    if _bounds.has_point(global_position) and is_finite(half_length):
        var lower := global_position - _bounds.position
        var upper := _bounds.end - global_position
        var symmetric_space := minf(minf(lower.x, lower.z), minf(upper.x, upper.z))
        cross_half_length = maxf(0.0, minf(minf(half_length, CROSS_HALF_LENGTH), symmetric_space - 0.02))
    if is_instance_valid(visual) and _visual == null:
        _visual = visual
        add_child(_visual)
    set_active(true)


func _ready() -> void:
    set_physics_process(false)


func _exit_tree() -> void:
    if is_instance_valid(_contacts):
        _contacts.remove(body)
    _clear_telegraph()


## O controlador da região volta a ativar explicitamente ao entrar no duelo.
## Sem alvo válido, a mira, os contatos e a atualização do ator ficam desligados.
func set_active(enabled: bool) -> void:
    var next := enabled and hp > 0.0 and cross_half_length >= CROSS_HALF_WIDTH and _target_available()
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
    _clear_telegraph()
    if not _active and hp > 0.0 and not is_queued_for_deletion():
        _enter(&"idle")
        if phase == &"idle":
            _pose(0.0)


func hurt(amount: float, from_pos: Vector3, _impulse: float = 1.0) -> void:
    if not _fighting() or not _target_available() or not is_finite(amount) or amount <= 0.0:
        return
    if not from_pos.is_finite() or not _bounds.has_point(from_pos):
        return
    if phase != &"exposed":
        _play_cue("vitral_deflect", global_position + Vector3.UP * 0.80, -8.0, 1.16)
        deflected.emit()
        return
    var applied := minf(hp, amount)
    hp = maxf(0.0, hp - applied)
    if hp <= 0.0:
        _enter(&"dead")
        set_active(false)
        if not is_queued_for_deletion():
            _pose(0.0)
            _play_cue("vitral_break", global_position + Vector3.UP, -3.0, 0.72)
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


## Mesma união dos dois retângulos usados no aviso/impacto visual. A altura
## e a arena são verificadas separadamente pelo golpe, não por esta geometria.
static func cross_contains(at: Vector3, center: Vector3, half_length: float, half_width: float) -> bool:
    var dx := absf(at.x - center.x)
    var dz := absf(at.z - center.z)
    return (dx <= half_length and dz <= half_width) or (dz <= half_length and dx <= half_width)


func _physics_process(delta: float) -> void:
    if not _fighting() or not is_finite(delta) or delta <= 0.0:
        return
    if not _target_available():
        set_active(false)
        return
    var step := minf(delta, 0.10)
    _remaining = maxf(0.0, _remaining - step)
    match phase:
        &"idle":
            _retry = maxf(0.0, _retry - step)
            if _retry == 0.0 and not _warn():
                _retry = VISIBILITY_RETRY
        &"windup":
            if _remaining == 0.0:
                _refract()
        &"refraction":
            if _remaining == 0.0:
                _enter(&"exposed", EXPOSED_TIME)
        &"exposed":
            if _remaining == 0.0:
                _enter(&"idle")
    if _fighting():
        _pose(step)


func _fighting() -> bool:
    return _active and hp > 0.0 and is_inside_tree() and not is_queued_for_deletion() and not get_tree().paused


func _target_available() -> bool:
    if not is_instance_valid(_world) or not is_instance_valid(_target) or _target.is_queued_for_deletion() \
            or _target.get("spectator") == true or (not creative_practice and _target.get("creative") == true) \
            or not _bounds.has_point(_target.global_position):
        return false
    var stats: Variant = _target.get("stats")
    return not stats is Object or stats.get("dead") != true


func _warn() -> bool:
    var center := global_position
    var target_chest := _target.global_position + Vector3.UP * 0.75
    if not _flat_dry_floor(center) or not _clear_line(center + Vector3.UP * 0.75, target_chest):
        return false
    _enter(&"windup", WINDUP_TIME)
    if not _fighting() or phase != &"windup" or not _target_available():
        return false
    attack_center = center
    _play_cue("vitral_warn", center + Vector3.UP * 0.55, -5.5, 0.84)
    telegraph.emit(center, cross_half_length, CROSS_HALF_WIDTH, WINDUP_TIME)
    return true


func _refract() -> void:
    var center := attack_center
    _clear_telegraph()
    if not _fighting() or phase != &"windup":
        return
    _enter(&"refraction", REFRACTION_TIME)
    if not _fighting() or phase != &"refraction" or not _target_available() \
            or not center.is_finite() or not _flat_dry_floor(center):
        return
    _play_cue("vitral_impact", center, -4.0, 1.05)
    refraction_at.emit(center, cross_half_length, CROSS_HALF_WIDTH)
    # Os ouvintes podem deslocar o jogador, invalidar o encontro ou pausar.
    if not _fighting() or phase != &"refraction" or not _target_available():
        return
    var feet := _target.global_position
    if feet.y < center.y - FLOOR_TOLERANCE or feet.y > center.y + REFRACTION_HEIGHT \
            or not cross_contains(feet, center, cross_half_length, CROSS_HALF_WIDTH):
        return
    var floor_point := Vector3(feet.x, center.y, feet.z)
    if not _flat_dry_floor(floor_point) or not _clear_line(center + Vector3.UP * 0.64, feet + Vector3.UP * 0.64):
        return
    if not creative_practice:
        _target.take_damage(REFRACTION_DAMAGE, center, REFRACTION_KNOCKBACK)


func _flat_dry_floor(point: Vector3) -> bool:
    var x := floori(point.x)
    var z := floori(point.z)
    var y := floori(point.y - FLOOR_TOLERANCE)
    var surface: int = _world.get_block(x, y, z)
    if (not creative_practice and surface not in Anchor.NATURAL_FLOORS) or surface in [Ids.SAND, Ids.GRAVEL]:
        return false
    var height: float = _world.collision_height(x, y, z, point.z, point.x, 0.0)
    return height > 0.0 and absf(float(y) + height - point.y) <= FLOOR_TOLERANCE \
        and _world.get_block(x, y + 1, z) == Ids.AIR


func _clear_line(origin: Vector3, destination: Vector3) -> bool:
    var delta := destination - origin
    var distance := delta.length()
    return distance < 0.001 or _world.raycast(origin, delta, distance, true).is_empty()


func _clear_telegraph() -> void:
    if attack_center.is_finite():
        attack_center = Vector3.INF
        telegraph_cleared.emit()


func _enter(next: StringName, duration: float = 0.0) -> void:
    if phase == next:
        return
    phase = next
    _remaining = duration
    _duration = duration
    phase_changed.emit(next)


func _play_cue(clip: String, point: Vector3, db: float, pitch: float) -> void:
    if is_instance_valid(_sfx):
        _sfx.play_effect_at(clip, point, get_instance_id(), db, pitch, CUE_RADIUS)


func _pose(delta: float) -> void:
    if is_instance_valid(_visual):
        var progress := clampf(1.0 - _remaining / _duration, 0.0, 1.0) if _duration > 0.0 else 0.0
        _visual.set_pose(delta, phase, progress)
