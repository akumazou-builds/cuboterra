@abstract
extends Node3D
## Ciclo comum aos ataques com uma frente radial. O chefe concreto define a
## geometria, as pistas sonoras e o que acerta o jogador em cada avanço.

signal defeated
signal damaged(amount: float)
signal deflected
signal phase_changed(phase: StringName)
signal cleared

const Targeting = preload("res://scripts/entities/boss_targeting.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const FLOOR_ABOVE := 0.72
const FLOOR_BELOW := 0.12
const CUE_RADIUS := 20.0

var body := Body.new()
var duel
var hp: float
var phase: StringName = &"idle"
var creative_practice := false
var _attack_phase: StringName
var _windup_time: float
var _exposed_time: float
var _front_progress := 0.0
var _world: Node3D
var _target: Node3D
var _visual: Node3D
var _contacts: RefCounted
var _bounds: AABB
var _reach := 0.0
var _half_angle := 0.0
var _floor_y := 0
var _outer := 0.0
var _remaining := 0.0
var _active := false
var _advertised := false
var _connected := false
var _activation := 0
var _leaving := true
@onready var _sfx: Node = get_node_or_null("/root/Sfx")


func _init(health: float, attack: StringName, windup: float, exposed: float) -> void:
    hp = health
    _attack_phase = attack
    _windup_time = windup
    _exposed_time = exposed


@abstract func _configure_attack(arena: Dictionary) -> void
@abstract func _warn(id: int) -> void
@abstract func _advance(id: int, step: float) -> void
@abstract func _impact_cue() -> void
@abstract func _deflect_cue() -> void
@abstract func _defeat_cue() -> void


func configure(world: Node3D, duel_bounds: AABB, player: Node3D, visual: Node3D = null,
        arena: Dictionary = {}) -> void:
    set_active(false)
    _world = world
    _target = player
    _bounds = duel_bounds
    _contacts = world.get("contacts") if is_instance_valid(world) else null
    body.pos = global_position
    _configure_attack(arena)
    if is_instance_valid(visual) and _visual == null:
        _visual = visual
        add_child(_visual)
    set_active(true)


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
    # de cleared já começa neutra e não herda a frente nem o timer antigo.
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
    if duel != null:
        amount = duel.strike(amount,from_pos)
        if not _fighting():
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
        _defeat_cue()
    damaged.emit(applied)
    defeated.emit()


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
                _enter(_attack_phase)
                if _continues(id, _attack_phase):
                    _impact_cue()
                    _advance(id, step)
        var current when current == _attack_phase:
            if not _advertised or _outer >= _reach:
                _clear_front()
                if _continues(id, _attack_phase):
                    _enter(&"exposed", _exposed_time)
            else:
                _advance(id, step)
        &"exposed":
            if _remaining == 0.0:
                _enter(&"idle")
    if id == _activation and _fighting():
        _pose(step)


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
    return Targeting.target_available(_world, _target, _bounds, creative_practice, true)


func _clear_front() -> void:
    var was_advertised := _advertised
    _advertised = false
    _outer = 0.0
    _connected = false
    _front_progress = 0.0
    if was_advertised:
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
            progress = clampf(1.0 - _remaining / _windup_time, 0.0, 1.0)
        var current when current == _attack_phase:
            progress = _front_progress
        &"exposed":
            progress = clampf(1.0 - _remaining / _exposed_time, 0.0, 1.0)
    _visual.set_pose(delta, phase, progress)
