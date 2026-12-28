@abstract
extends Node3D
## Barão, Ferrúm e Vitral compartilham os tempos de preparação, golpe e recuo.
## Uma tentativa sem visada adia o próximo aviso. Só o ator avança a pose.

signal defeated
signal damaged(amount: float)
signal deflected
signal phase_changed(phase: StringName)

const Targeting = preload("res://scripts/entities/boss_targeting.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const CUE_RADIUS := 20.0

var body := Body.new()
var duel
var hp: float
var phase: StringName = &"idle"
var creative_practice := false
var _retry_delay: float
var _hit_volumes: Array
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


func _init(health: float, retry_delay: float, volumes: Array) -> void:
    hp = health
    _retry_delay = retry_delay
    _hit_volumes = volumes


@abstract func _attack_ready() -> bool
@abstract func _clear_attack() -> void
@abstract func _warn() -> bool
@abstract func _step_attack(step: float) -> void
@abstract func _deflect_cue() -> void
@abstract func _defeat_cue() -> void


func _ready() -> void:
    set_physics_process(false)


func _exit_tree() -> void:
    if is_instance_valid(_contacts):
        _contacts.remove(body)
    _clear_attack()


func set_active(enabled: bool) -> void:
    var next := enabled and hp > 0.0 and _attack_ready() and _target_available()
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
    _clear_attack()
    if not _active and hp > 0.0 and not is_queued_for_deletion():
        _enter(&"idle")
        if phase == &"idle":
            _pose(0.0)


func hurt(amount: float, from_pos: Vector3, _impulse: float = 1.0) -> void:
    if not _fighting() or not _target_available() or not is_finite(amount) or amount <= 0.0:
        return
    if not from_pos.is_finite() or not _bounds.has_point(from_pos):
        return
    if duel != null:
        amount = duel.strike(amount,from_pos)
        if not _fighting():
            return
        if amount <= 0.:
            _deflect_cue()
            deflected.emit()
            return
    var applied := minf(hp, amount)
    hp = maxf(0.0, hp - applied)
    if hp <= 0.0:
        _enter(&"dead")
        set_active(false)
        if not is_queued_for_deletion():
            _pose(0.0)
            _defeat_cue()
        damaged.emit(applied)
        defeated.emit()
    else:
        damaged.emit(applied)


func raycast_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not _fighting() or not _target_available():
        return -1.0
    if duel != null:
        var weak: float = duel.weak_distance(origin,direction,max_distance)
        if weak>=0.:
            return weak
    return Targeting.raycast_distance(self, _hit_volumes, origin, direction, max_distance)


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
                _retry = _retry_delay
        &"exposed":
            if _remaining == 0.0:
                _enter(&"idle")
        _:
            _step_attack(step)
    if _fighting():
        _pose(step)


func _fighting() -> bool:
    return _active and hp > 0.0 and is_inside_tree() and not is_queued_for_deletion() and not get_tree().paused


func _target_available() -> bool:
    return Targeting.target_available(_world, _target, _bounds, creative_practice)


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
        _visual.set_pose(delta, phase, _pose_progress(progress))


func _pose_progress(progress: float) -> float:
    return progress
