extends Node3D
## Encontro local da Mina do Sino Partido. O controlador da mina cria e
## suspende o encontro; este nó não procura jogadores, minas ou chunks.

signal defeated
signal phase_changed(phase: StringName)
signal damaged(amount: float)

const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")
const MAX_HP := 36.0
const BODY_RADIUS := 0.72
const BODY_HEIGHT := 1.90
const WINDUP_TIME := 0.90
const WINDUP_TURN_TIME := 0.22
const OUTSIDE_POSE_SETTLE := 0.18
const CHARGE_TIME := 1.30
const STUN_TIME := 2.40
const RECOVER_TIME := 0.95
const CHARGE_SPEED := 8.50
const CHARGE_DAMAGE := 6.0
const CHARGE_KNOCKBACK := 5.5
const DRILL_REACH := 1.42
const CHARGE_HIT_HALF_WIDTH := 0.78
const DRILL_HITBOX := AABB(Vector3(-0.32, 0.49, -1.63), Vector3(0.64, 0.93, 1.06))
const ARMORED_DAMAGE_SCALE := 0.75
const COVER_RETRY := 0.15
const CUE_RADIUS := 22.0

var body := VoxelBody.new()
var hp := MAX_HP
var phase: StringName = &"idle"
var _phase_time := 0.0
var _phase_duration := 0.0
var _active := false
var _cover_wait := 0.0
var _settle_left := 0.0
var _yaw_from := 0.0
var _yaw_to := 0.0
var _contacts: RefCounted
var _world: Node3D
var _target: Node3D
var _visual: Node3D
var _drill_hit := Callable()
var _arena: AABB
var _target_bounds: AABB
var _charge_dir := Vector3.FORWARD
@onready var _sfx: Node = self.get_node_or_null("/root/Sfx")


## Chamar após posicionar o nó na arena, com o centro dos pés sobre o piso.
## Os limites de movimentação do chefe podem ser mais estreitos que os do
## duelo, preservando o espaço da broca junto às paredes da sala.
var creative_practice := false


func configure(world: Node3D, arena_bounds: AABB, target: Node3D,
        model: Node3D = null, target_bounds: AABB = AABB()) -> void:
    _world = world
    _contacts = world.get("contacts")
    _arena = arena_bounds
    _target_bounds = target_bounds if target_bounds.has_volume() else arena_bounds
    _target = target
    body.half_w = BODY_RADIUS
    body.height = BODY_HEIGHT
    body.pos = global_position
    if is_instance_valid(model) and _visual == null:
        _visual = model
        add_child(_visual)
        if _visual.has_method("drill_hit_distance"):
            _drill_hit = Callable(_visual, "drill_hit_distance")
    set_active(true)


## Suspende animação e lógica sem reiniciar a vida durante a mesma instância.
func set_active(enabled: bool) -> void:
    _active = enabled and hp > 0.0
    set_physics_process(_active)
    if is_instance_valid(_contacts):
        if _active:
            _contacts.track(body)
        else:
            _contacts.remove(body)
    if not _active and hp > 0.0:
        _cover_wait = 0.0
        _settle_left = 0.0
        _enter(&"idle")
        _pose(0.0)


func _ready() -> void:
    set_physics_process(_active)


func _exit_tree() -> void:
    if is_instance_valid(_contacts):
        _contacts.remove(body)


func hurt(amount: float, from_pos: Vector3, _impulse: float = 1.0) -> void:
    if not _active or hp <= 0.0 or not is_finite(amount) or amount <= 0.0:
        return
    if not from_pos.is_finite() or not _target_bounds.has_point(from_pos):
        return
    var applied := minf(hp,amount*(1.0 if phase==&"stunned" else ARMORED_DAMAGE_SCALE))
    hp = maxf(0.0, hp - applied)
    if hp == 0.0:
        _enter(&"dead")
        set_active(false)
        _pose(0.0)
        damaged.emit(applied)
        defeated.emit()
        return
    damaged.emit(applied)


## Compatível com a seleção manual de entidades via raio do MobManager.
func raycast_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not _active or hp <= 0.0 or max_distance <= 0.0 or direction.is_zero_approx():
        return -1.0
    var corner := global_position - Vector3(BODY_RADIUS, 0.0, BODY_RADIUS)
    var bounds := AABB(corner, Vector3(BODY_RADIUS * 2.0, BODY_HEIGHT, BODY_RADIUS * 2.0))
    var end := origin + direction.normalized() * max_distance
    var best := _hit_distance(bounds, origin, end)
    if is_instance_valid(_visual):
        # A mira acompanha a pose no clique. O alcance da carga e sua
        # colisão continuam usando o corpo voxel e a direção fixa.
        var drill: float
        if _drill_hit.is_valid():
            drill = _drill_hit.call(origin, end)
        else:
            drill = _hit_distance(DRILL_HITBOX, self.to_local(origin), self.to_local(end))
        if drill >= 0.0 and (best < 0.0 or drill < best):
            best = drill
    return best


func _hit_distance(bounds: AABB, origin: Vector3, end: Vector3) -> float:
    if bounds.has_point(origin):
        return 0.0
    var point: Variant = bounds.intersects_segment(origin, end)
    return -1.0 if point == null else origin.distance_to(point)


func _physics_process(delta: float) -> void:
    if not _active or not is_instance_valid(_world) or is_queued_for_deletion():
        return
    var step := clampf(delta, 0.0, 0.10)
    if not _target_available():
        _cover_wait = 0.0
        if phase != &"idle":
            _enter(&"idle")
            _settle_left = OUTSIDE_POSE_SETTLE if is_instance_valid(_visual) else 0.0
        if _settle_left > 0.0 and step > 0.0:
            # Termine a mescla do visual quando o jogador sai. Não continue
            # animando (ou tocando sons) em repouso fora do duelo.
            var settle_step := minf(step, _settle_left)
            _settle_left -= settle_step
            _pose(settle_step)
        return
    _settle_left = 0.0
    var time_before_step := _phase_time
    _phase_time = maxf(0.0, time_before_step - step)
    match phase:
        &"idle":
            _cover_wait = maxf(0.0, _cover_wait - step)
            if _cover_wait == 0.0:
                if _clear_strike(_target.global_position):
                    _aim()
                    _enter(&"windup", WINDUP_TIME)
                else:
                    _cover_wait = COVER_RETRY
        &"windup":
            var elapsed := _phase_duration - _phase_time
            if elapsed <= WINDUP_TURN_TIME + step:
                var blend := smoothstep(0.0, WINDUP_TURN_TIME, elapsed)
                self.global_rotation.y = lerp_angle(_yaw_from, _yaw_to, blend)
            if _phase_time == 0.0:
                _enter(&"charge", CHARGE_TIME)
        &"charge":
            # No último quadro só percorre a fração restante da investida.
            _advance_charge(minf(step, time_before_step))
        &"stunned", &"recover":
            if _phase_time == 0.0:
                _enter(&"idle")
    _pose(step)


func _target_available() -> bool:
    return is_instance_valid(_target) and not _target.is_queued_for_deletion() \
        and _target.get("spectator") != true and (creative_practice or _target.get("creative") != true) \
        and _target_bounds.has_point(_target.global_position)


func _aim() -> void:
    var offset := _target.global_position - global_position
    offset.y = 0.0
    if offset.length_squared() > 0.001:
        _charge_dir = offset.normalized()
    # A direção é definida uma vez, mesmo enquanto a frente da broca gira.
    _yaw_from = self.global_rotation.y
    _yaw_to = atan2(-_charge_dir.x, -_charge_dir.z)


func _enter(next_phase: StringName, duration := 0.0) -> void:
    if phase == next_phase:
        return
    phase = next_phase
    _phase_time = duration
    _phase_duration = duration
    # Uma indicação por transição, sem som em loops de preparação/recuperação.
    match phase:
        &"windup":
            _play_cue("brocaco_windup", -5.0, 0.65)
        &"stunned":
            _play_cue("brocaco_stun", -3.0, 0.72)
        &"dead":
            _play_cue("brocaco_down", -2.0, 0.94)
    phase_changed.emit(phase)


func _play_cue(clip: String, db: float, pitch: float) -> void:
    if is_instance_valid(_sfx):
        _sfx.play_effect_at(clip, global_position + Vector3.UP * 0.95, get_instance_id(), db, pitch, CUE_RADIUS)


func _advance_charge(delta: float) -> void:
    var before := body.pos
    var motion := _charge_dir * CHARGE_SPEED * delta
    var next := before + motion
    var inset := Vector3(BODY_RADIUS, 0.0, BODY_RADIUS)
    var low := _arena.position + inset
    var high := _arena.end - inset
    next.x = clampf(next.x, low.x, high.x)
    next.z = clampf(next.z, low.z, high.z)
    # A carga só percorre o piso da arena. Um buraco escavado interrompe
    # a corrida em vez de arrastar o chefe para outra seção da caverna.
    if _world.collision_height(floori(next.x), floori(next.y - 0.08), floori(next.z), next.z - BODY_RADIUS, next.x - BODY_RADIUS, BODY_RADIUS * 2.0) <= 0.0:
        _enter(&"stunned", STUN_TIME)
        return
    body.move(_world, next - before)
    global_position = body.pos
    if is_instance_valid(_contacts):
        _contacts.track(body)
    # O segmento protege contra atravessar o alvo num quadro lento.
    var target_pos := _target.global_position
    var nearest := Geometry3D.get_closest_point_to_segment(
        Vector3(target_pos.x, before.y, target_pos.z), before, body.pos + _charge_dir * DRILL_REACH)
    if absf(target_pos.y - body.pos.y) < 1.35 and \
            Vector2(nearest.x - target_pos.x, nearest.z - target_pos.z).length_squared() <= CHARGE_HIT_HALF_WIDTH * CHARGE_HIT_HALF_WIDTH \
            and _clear_strike(target_pos):
        _enter(&"recover", RECOVER_TIME)
        _play_cue("brocaco_impact", -4.0, 0.57)
        if not creative_practice:
            var previous := float(_target.stats.health) if _target.has_method("stun") else -1.
            _target.take_damage(CHARGE_DAMAGE, before - _charge_dir * 0.1, CHARGE_KNOCKBACK)
            if previous>0. and is_instance_valid(_target) and _target.stats.health<previous and _target.stats.health>0.:
                _target.stun(.72)
    elif body.blocked_x or body.blocked_z or not next.is_equal_approx(before + motion):
        _enter(&"stunned", STUN_TIME)
    elif _phase_time == 0.0:
        _enter(&"recover", RECOVER_TIME)


func _clear_strike(target_pos: Vector3) -> bool:
    var origin := global_position + Vector3.UP * 0.95
    var offset := target_pos + Vector3.UP * 0.85 - origin
    if offset.length_squared() < 0.001:
        return true
    return _world.raycast(origin, offset, offset.length(), true).is_empty()


func _pose(delta: float) -> void:
    if is_instance_valid(_visual):
        var progress := 1.0 - _phase_time / _phase_duration if _phase_duration > 0.0 else 0.0
        _visual.set_pose(delta, 1.0 if phase == &"charge" else 0.0, phase, progress)
