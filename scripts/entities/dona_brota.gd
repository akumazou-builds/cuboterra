extends Node3D
## Guardiã plantada. O encontro local dá a arena e o jogador; não há busca global.

signal defeated
signal phase_changed(phase: StringName)
signal damaged(amount: float)
signal telegraph(point: Vector3, radius: float, duration: float)
signal telegraph_cleared
signal eruption_at(point: Vector3, radius: float)

const Ids = preload("res://scripts/core/ids.gd")
const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")

const MAX_HP := 66.0
const BODY_RADIUS := 0.75
const BODY_HEIGHT := 1.95
const HIT_RADIUS := 0.94
const HIT_HEIGHT := 2.0
const CAST_RANGE := 8.0
const WINDUP_TIME := 1.10
const ERUPTION_TIME := 0.26
const EXPOSED_TIME := 1.12
const ERUPTION_RADIUS := 1.35
const ERUPTION_HEIGHT := 0.85
const ERUPTION_DAMAGE := 5.5
const ERUPTION_KNOCKBACK := 4.5
const COVER_RETRY := 0.16
const OUTSIDE_POSE_SETTLE := 0.18
const GROUND_SCAN := 3
const CUE_RADIUS := 20.0

var body := VoxelBody.new()
var duel
var hp := MAX_HP
var phase: StringName = &"idle"
var attack_point := Vector3.INF
var _phase_time := 0.0
var _phase_duration := 0.0
var _retry_left := 0.0
var _settle_left := 0.0
var _active := false
var _world: Node3D
var _target: Node3D
var _visual: Node3D
var _duel_bounds: AABB
var _contacts: RefCounted
@onready var _sfx: Node = self.get_node_or_null("/root/Sfx")


## Chamar após posicionar o ator sobre o chão da arena.
var creative_practice := false


func configure(world: Node3D, duel_bounds: AABB, player: Node3D, visual: Node3D = null) -> void:
    _world = world
    _duel_bounds = duel_bounds
    _target = player
    _contacts = world.get("contacts")
    body.half_w = BODY_RADIUS
    body.height = BODY_HEIGHT
    body.pos = global_position
    if is_instance_valid(visual) and _visual == null:
        _visual = visual
        add_child(_visual)
    set_active(true)


func _ready() -> void:
    set_physics_process(_active)


func _exit_tree() -> void:
    if is_instance_valid(_contacts):
        _contacts.remove(body)
    _clear_telegraph()


## Suspende o duelo e retira o contato, preservando a vida do ator.
func set_active(enabled: bool) -> void:
    _active = enabled and hp > 0.0 and _duel_bounds.has_volume()
    set_physics_process(_active)
    if is_instance_valid(_contacts):
        if _active:
            _contacts.track(body)
        else:
            _contacts.remove(body)
    if not _active:
        _retry_left = 0.0
        _settle_left = 0.0
        _clear_telegraph()
        if hp > 0.0:
            _enter(&"idle")
            _pose(0.0)


func hurt(amount: float, from_pos: Vector3, _impulse: float = 1.0) -> void:
    if not _active or hp <= 0.0 or is_queued_for_deletion() or not is_finite(amount) or amount <= 0.0:
        return
    if not from_pos.is_finite() or not _duel_bounds.has_point(from_pos):
        return
    var applied := minf(hp, amount)
    hp = maxf(0.0, hp - applied)
    if hp <= 0.0:
        _enter(&"dead")
        set_active(false)
        _pose(0.0)
        _play_cue("dona_brota_down", global_position + Vector3.UP, -3.0, 1.13)
        damaged.emit(applied)
        defeated.emit()
    else:
        damaged.emit(applied)


func raycast_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not _active or hp <= 0.0 or not is_finite(max_distance) or max_distance <= 0.0:
        return -1.0
    if not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
        return -1.0
    var corner := global_position - Vector3(HIT_RADIUS, 0.0, HIT_RADIUS)
    var bounds := AABB(corner, Vector3(HIT_RADIUS * 2.0, HIT_HEIGHT, HIT_RADIUS * 2.0))
    if bounds.has_point(origin):
        return 0.0
    var hit: Variant = bounds.intersects_segment(origin, origin + direction.normalized() * max_distance)
    return -1.0 if hit == null else origin.distance_to(hit)


func _physics_process(delta: float) -> void:
    if not _active or not is_instance_valid(_world) or is_queued_for_deletion():
        return
    var step := clampf(delta, 0.0, 0.10)
    if not _target_available():
        _retry_left = 0.0
        if phase != &"idle":
            _clear_telegraph()
            _enter(&"idle")
            _settle_left = OUTSIDE_POSE_SETTLE if is_instance_valid(_visual) else 0.0
        if _settle_left > 0.0 and step > 0.0:
            var settle := minf(_settle_left, step)
            _settle_left -= settle
            _pose(settle)
        return
    _settle_left = 0.0
    _phase_time = maxf(0.0, _phase_time - step)
    match phase:
        &"idle":
            _retry_left = maxf(0.0, _retry_left - step)
            if _retry_left == 0.0 and not _try_warn():
                _retry_left = COVER_RETRY
        &"windup":
            if _phase_time == 0.0:
                _release()
        &"eruption":
            if _phase_time == 0.0:
                _enter(&"exposed", EXPOSED_TIME)
        &"exposed":
            if _phase_time == 0.0:
                _enter(&"idle")
    if _active and not is_queued_for_deletion():
        _pose(step)


func _target_available() -> bool:
    if not is_instance_valid(_target) or _target.is_queued_for_deletion() \
            or _target.get("spectator") == true or (not creative_practice and _target.get("creative") == true) \
            or not _duel_bounds.has_point(_target.global_position):
        return false
    var stats: Variant = _target.get("stats")
    return not stats is Object or stats.get("dead") != true


func _try_warn() -> bool:
    var feet := _target.global_position
    if global_position.distance_squared_to(feet) > CAST_RANGE * CAST_RANGE:
        return false
    var point := _ground_at(feet)
    if not point.is_finite() or not _duel_bounds.has_point(point + Vector3.UP * 0.02):
        return false
    if not _clear_line(global_position + Vector3.UP * 1.15, point + Vector3.UP * 0.42):
        return false
    _enter(&"windup", WINDUP_TIME)
    if not _active or phase != &"windup":
        return false
    attack_point = point
    _play_cue("dona_brota_warn", point + Vector3.UP * 0.14, -5.0, 0.76)
    telegraph.emit(point, ERUPTION_RADIUS, WINDUP_TIME)
    return true


func _ground_at(feet: Vector3) -> Vector3:
    var x := floori(feet.x)
    var z := floori(feet.z)
    var level := floori(feet.y)
    for y in range(level, level - GROUND_SCAN - 1, -1):
        var id: int = _world.get_block(x, y, z)
        if id < 0 or Ids.is_water(id):
            return Vector3.INF
        var height: float = _world.collision_height(x, y, z, feet.z, feet.x, 0.0)
        if height <= 0.0:
            continue
        var surface_y := float(y) + height
        if surface_y > feet.y + 0.06:
            return Vector3.INF
        return Vector3(feet.x, surface_y, feet.z)
    return Vector3.INF


func _release() -> void:
    var point := attack_point
    _clear_telegraph()
    if not _active or phase != &"windup":
        return
    _enter(&"eruption", ERUPTION_TIME)
    if not _active or phase != &"eruption" or not point.is_finite() or not _target_available():
        return
    # Uma edição de bloco ou parede no intervalo pode cancelar o impacto.
    var support := _ground_at(point)
    if not support.is_finite() or absf(support.y - point.y) > 0.06:
        return
    if not _clear_line(global_position + Vector3.UP * 1.15, point + Vector3.UP * 0.42):
        return
    _play_cue("dona_brota_burst", point + Vector3.UP * 0.22, -2.0, 0.73)
    eruption_at.emit(point, ERUPTION_RADIUS)
    if not _active or phase != &"eruption" or not _target_available():
        return
    var feet := _target.global_position
    var offset := feet - point
    var caught := absf(offset.y) <= ERUPTION_HEIGHT and Vector2(offset.x,offset.z).length_squared() <= ERUPTION_RADIUS*ERUPTION_RADIUS
    if duel != null:
        duel.sprout(point,caught)
    if not caught or not _active:
        return
    if not _clear_line(point + Vector3.UP * 0.42, feet + Vector3.UP * 0.42):
        return
    # A fonte do golpe é a guardiã. O caminho nativo aplica armadura,
    # invulnerabilidade, escudo voltado para a fonte e recuo.
    if not creative_practice:
        _target.take_damage(ERUPTION_DAMAGE, global_position, ERUPTION_KNOCKBACK)


func _clear_line(origin: Vector3, destination: Vector3) -> bool:
    var offset := destination - origin
    var distance := offset.length()
    return distance < 0.001 or _world.raycast(origin, offset, distance, true).is_empty()


func _clear_telegraph() -> void:
    if attack_point.is_finite():
        attack_point = Vector3.INF
        telegraph_cleared.emit()


func _enter(next: StringName, duration: float = 0.0) -> void:
    if phase == next:
        return
    phase = next
    _phase_time = duration
    _phase_duration = duration
    phase_changed.emit(next)


func _play_cue(clip: String, at: Vector3, db: float, pitch: float) -> void:
    if is_instance_valid(_sfx):
        _sfx.play_effect_at(clip, at, get_instance_id(), db, pitch, CUE_RADIUS)


func _pose(delta: float) -> void:
    if is_instance_valid(_visual):
        var progress := 1.0 - _phase_time / _phase_duration if _phase_duration > 0.0 else 0.0
        _visual.set_pose(delta, phase, progress)
