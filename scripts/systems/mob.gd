extends Node3D
const Feedback = preload("res://scripts/systems/mob_feedback.gd")
## Inimigo noturno básico ("Sombra"): persegue o jogador, ataca corpo a corpo, recebe dano e morre.
## Modelo voxel texturizado; movimento e colisão pela mesma física de voxels do jogador.

signal died(mob)

const Ids = preload("res://scripts/core/ids.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Navigation = preload("res://scripts/systems/mob_navigation.gd")
const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")

var skeleton := false
var _bow: MeshInstance3D
var _move_cell := Vector3i(0,-1024,0)
var _move_target := Vector3i.ZERO
var _retreat := false
var _dodge := Vector3.ZERO
var _side := 1.0
const SPEED := 1.75
const CHASE_SPEED := 1.92
const ATTACK_INTERVAL := 1.85
const BOW_INTERVAL := 2.25
const MAX_HP := 10.0
const ATTACK_RANGE := 1.35
const DETECT_RANGE := 22.0
const MAX_AIR := 10.0

const MOB_SHADER := """
shader_type spatial;
render_mode unshaded;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
    vec3 surface = texture(atlas, UV).rgb * COLOR.b;
    ALBEDO = surface * tint.rgb + tint.rgb * (1.0 - tint.g) * 0.20;
}
"""

static var _shared_shader: Shader
static var _mesh_by_tiles: Dictionary = {}

var world: Node3D = null
var player: CharacterBody3D = null
var manager: Node = null
var body = VoxelBody.new()
var _strike_origin := Vector3.ZERO
var _strike_vector := Vector3.ZERO
var _strike_revision := -1
var _strike_clear := false
var _population_cell := Vector2i(1000000,1000000)
var hp: float = MAX_HP
var vel: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var damage_amount: float = 3.0

var _attack_cd: float = 0.0
var _hurt_t: float = 0.0
var _wander_dir: Vector3 = Vector3.ZERO
var _wander_t: float = 0.0
var _walk_phase: float = 0.0
var _groan_t: float = 4.0
var _burn_acc: float = 0.0
var village_dirty := true
var _villager: Node3D
var _guard_target: Node3D
var _target_cell := Vector3i(0,-1024,0)
var _guard_revision := -1
var _last_target_id := 0
var _dead: bool = false
var _parts: Dictionary = {}
var _material: ShaderMaterial
var _path: Array[Vector3i] = []
var _path_goal := Vector3i.ZERO
var _last_stance := Vector3i(0,-1024,0)
var _planned_from := Vector3i(0,-1024,0)
var _dirty_route := true
var _direct_clear: bool = true
var _jump: bool = false
var _sense_from := Vector3i(0,-1024,0)
var _sense_to := Vector3i(0,-1024,0)
var _sensed := false
var _aware_time: float = 0.0
var _last_seen := Vector3.ZERO
var _air: float = MAX_AIR
var _drown_tick: float = 0.0
var _light: float = 1.0


func _sync_position() -> void:
    var before := global_position
    global_position = body.pos
    var cell := Vector2i(floori(body.pos.x)>>4,floori(body.pos.z)>>4)
    if cell != _population_cell:
        _population_cell = cell
        manager.request_population()
    if (Vector2(before.x, before.z) - Vector2(body.pos.x, body.pos.z)).length_squared() > .000001             and manager.has_method("transport_displaced"):
        manager.transport_displaced(self, before)


func setup(p_manager: Node, p_world: Node3D, p_player: CharacterBody3D, p_damage: float) -> void:
    manager = p_manager
    world = p_world
    player = p_player
    damage_amount = p_damage
    world.block_changed.connect(_terrain_changed)
    body.half_w = 0.3
    body.height = 1.8
    body.pos = global_position
    world.contacts.track(body)
    self.tree_exiting.connect(world.contacts.remove.bind(body))
    _population_cell = Vector2i(floori(body.pos.x)>>4,floori(body.pos.z)>>4)
    _groan_t = randf_range(3.0, 9.0)
    _build_model()


func _box(parent: Node3D, dimensions: Vector3, offset: Vector3, tile: int, front: int = -1) -> void:
    var instance := MeshInstance3D.new()
    var key := Vector2i(tile, front)
    if not _mesh_by_tiles.has(key):
        _mesh_by_tiles[key] = Geo.cube_mesh(tile, tile, tile, 1.0, 0.0, front)
    instance.mesh = _mesh_by_tiles[key]
    instance.material_override = _material
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.position = offset
    instance.scale = dimensions
    parent.add_child(instance)


func _limb(at: Vector3) -> Node3D:
    var pivot := Node3D.new()
    pivot.position = at
    add_child(pivot)
    return pivot


func _build_model() -> void:
    if _shared_shader == null:
        _shared_shader = Shader.new()
        _shared_shader.code = MOB_SHADER
    _material = ShaderMaterial.new()
    _material.shader = _shared_shader
    _material.set_shader_parameter("atlas", Atlas.get_texture())
    if skeleton:
        _skeleton_model()
        return
    _box(self, Vector3(0.52, 0.63, 0.30), Vector3(0, 1.09, 0), Atlas.MOB_COAT, Atlas.MOB_COAT_FRONT)
    _box(self, Vector3(0.45, 0.45, 0.42), Vector3(0, 1.65, -0.025), Atlas.MOB_SKIN, Atlas.MOB_FACE)
    for side in [-1.0, 1.0]:
        var suffix: String = "_l" if side < 0.0 else "_r"
        var arm: Node3D = _limb(Vector3(side * 0.36, 1.39, 0))
        _box(arm, Vector3(0.19, 0.44, 0.22), Vector3(0, -0.22, 0), Atlas.MOB_COAT)
        _box(arm, Vector3(0.18, 0.23, 0.20), Vector3(0, -0.55, 0), Atlas.MOB_SKIN)
        _parts["arm" + suffix] = arm
        var leg: Node3D = _limb(Vector3(side * 0.135, 0.78, 0))
        _box(leg, Vector3(0.25, 0.58, 0.25), Vector3(0, -0.29, 0), Atlas.MOB_CLOTH)
        _box(leg, Vector3(0.24, 0.19, 0.32), Vector3(0, -0.68, -0.041), Atlas.MOB_BOOT)
        _parts["leg" + suffix] = leg


func _skeleton_model() -> void:
    _box(self, Vector3(.43,.40,.40), Vector3(0,1.63,0), Atlas.SNOW)
    _box(self, Vector3(.26,.09,.24), Vector3(0,1.41,-.07), Atlas.SAND)
    _box(self, Vector3(.10,.63,.09), Vector3(0,1.09,.05), Atlas.SNOW)
    for y in [.83, 1.04, 1.17, 1.30]:
        _box(self, Vector3(.44,.076,.23),Vector3(0,y,0), Atlas.SNOW)
    for side in [-1,1]:
        var suffix := "_l" if side < 0 else "_r"
        _box(self,Vector3(.103,.104,.025),Vector3(side*.10,1.63,-.203),Atlas.MOB_BOOT)
        var arm := _limb(Vector3(side*.29,1.31,0))
        var leg := _limb(Vector3(side*.13,.79,0))
        _box(arm,Vector3(.10,.62,.11),Vector3(0,-.31,0),Atlas.SNOW)
        _box(leg,Vector3(.11,.77,.12),Vector3(0,-.39,0),Atlas.SNOW)
        _parts["arm"+suffix] = arm
        _parts["leg"+suffix] = leg
    _bow = MeshInstance3D.new()
    _bow.mesh = Geo.item_mesh(Ids.BOW)
    _bow.material_override = _material
    _bow.scale = Vector3.ONE * 1.65
    add_child(_bow)
    _hold_bow(false,0.0)


func _hold_bow(aim: bool, swing: float) -> void:
    var hand: Node3D = _parts.arm_r
    var draw: Node3D = _parts.arm_l
    var kick := maxf(0.0,1.0-(BOW_INTERVAL-_attack_cd)/.24)
    hand.rotation = Vector3(1.53-kick*.13 if aim else .75+swing*.23,.35 if aim else .0,0)
    draw.rotation = Vector3(1.40 if aim else .38-swing*.45,-.92+kick*.27 if aim else .0,0)
    _bow.position = hand.transform * Vector3(0,-.58,0)
    _bow.rotation = Vector3(0,-PI*.5,.08+kick*.11 if aim else -.38)


func _reposition(flat: Vector3, target: Vector3i) -> Vector3:
    var cell := Vector3i(body.pos.floor())
    var retreat := flat.length_squared() < 4.5*4.5
    if _move_cell != cell or _move_target != target or retreat != _retreat:
        _move_cell = cell
        _move_target = target
        _retreat = retreat
        var forward := flat.normalized() if not flat.is_zero_approx() else Vector3.FORWARD
        var side := forward.cross(Vector3.UP) * _side
        _dodge = Vector3.ZERO
        for option: Vector3 in ([-forward,side,-side] if retreat else [side,-side]):
            if Navigation.direct(world,body,body.pos,option,1.25):
                _dodge = option
                break
    return _dodge


func set_light(l: float) -> void:
    if not is_equal_approx(_light,l):
        _light = l
        _apply_tint()


func _apply_tint() -> void:
    var color := Color(_light, _light, _light)
    if _hurt_t > 0.0:
        color = color.lerp(Color(1.0, 0.25, 0.2), 0.57)
    _material.set_shader_parameter("tint", color)


func hurt(amount: float, from_pos: Vector3, impulse: float = 1.0) -> void:
    if _dead or amount <= 0.0:
        return
    hp -= amount
    _dirty_route = true
    _hurt_t = 0.25
    var away: Vector3 = body.pos - from_pos
    away.y = 0.0
    if away.length() > 0.01:
        away = away.normalized()
    vel.x = away.x * 6.0 * impulse
    vel.z = away.z * 6.0 * impulse
    vel.y = 5.0 * impulse
    if hp > 0.0:
        Sfx.play_hostile("mob_hurt", global_position, get_instance_id())
        _groan_t = maxf(_groan_t, 2.0)
    _apply_tint()
    if hp <= 0.0:
        _die(true)


func _die(loot: bool) -> void:
    if _dead:
        return
    _dead = true
    world.contacts.remove(body)
    Sfx.play_hostile("mob_die", global_position, get_instance_id())
    if loot and manager != null:
        if skeleton and manager.drops != null:
            manager.drops.spawn(global_position + Vector3.UP * .5, Ids.ARROW, randi_range(1, 4))
        else:
            manager.drop_loot(global_position + Vector3(0.0, 0.5, 0.0))
    died.emit(self)
    Feedback.fall(self, body.half_w)


func _physics_process(delta: float) -> void:
    if world == null or player == null or _dead:
        return
    _attack_cd = maxf(0.0, _attack_cd - delta)
    if _hurt_t > 0.0:
        _hurt_t = maxf(0.0, _hurt_t - delta)
        if _hurt_t == 0.0:
            _apply_tint()
    body.pos = global_position
    var cell := Vector3i(body.pos.floor())
    if manager.village != null and (village_dirty or _target_cell != cell):
        village_dirty = false
        _villager = manager.village.alert(self)
    if _target_cell != cell or _guard_revision != manager.guardian_revision:
        _target_cell = cell
        for guard in manager.guardians:
            if guard.position.distance_squared_to(body.pos)<144:
                guard._guard_dirty=true
        _guard_revision = manager.guardian_revision
        _guard_target = manager.nearest_guardian(body.pos,DETECT_RANGE+4)
    var prey: Node3D = null
    if not player.creative and not player.spectator and player.stats != null and not player.stats.dead:
        prey = player
    if is_instance_valid(_guard_target) and _guard_target.hp > 0 and (prey==null or body.pos.distance_squared_to(_guard_target.position)<body.pos.distance_squared_to(prey.position)):
        prey = _guard_target
    if is_instance_valid(_villager) and _villager.visible and not _villager.is_queued_for_deletion():
        if prey == null or body.pos.distance_squared_to(_villager.position) < body.pos.distance_squared_to(prey.position):
            prey = _villager
    var can_target := prey != null
    var target_position: Vector3 = prey.global_position if can_target else body.pos
    var target_id := prey.get_instance_id() if can_target else 0
    if target_id != _last_target_id:
        _last_target_id=target_id
        _sense_from.y=-1024
        _aware_time=0.0
        _dirty_route=true
        _path.clear()
    var to_p: Vector3 = target_position-body.pos
    var flat := Vector3(to_p.x,0.0,to_p.z)
    var dist := flat.length()
    var move_dir := Vector3.ZERO
    _jump = false
    var eyes: Vector3 = body.pos + Vector3.UP * 1.10
    var strike: Vector3 = target_position + Vector3.UP - eyes
    _aware_time = maxf(0.0, _aware_time - delta)
    if can_target and dist < DETECT_RANGE:
        var here := Vector3i(eyes.floor())
        var there := Vector3i(target_position.floor())
        if here != _sense_from or there != _sense_to:
            _sense_from = here
            _sense_to = there
            _sensed = (dist < 9.0 and absf(to_p.y)<3.0) or world.raycast(eyes,strike,strike.length(),true).is_empty()
        if _sensed:
            _last_seen = target_position
            _aware_time = 5.0
    var chasing: bool = can_target and _aware_time > 0.0 and dist < DETECT_RANGE + 4.0
    var reach_limit := 14.0 if skeleton else ATTACK_RANGE
    var in_range := chasing and dist <= reach_limit and absf(to_p.y) < (7.0 if skeleton else 1.25)
    if in_range and (eyes != _strike_origin or strike != _strike_vector or world.terrain_revision != _strike_revision):
        _strike_origin = eyes
        _strike_vector = strike
        _strike_revision = world.terrain_revision
        _strike_clear = world.raycast(eyes, strike, strike.length(),true).is_empty()
    var can_strike := in_range and _strike_clear
    if chasing:
        if not can_strike or dist > (9.0 if skeleton else reach_limit * .8):
            move_dir = _pursuit(delta, _last_seen)
        elif skeleton and (dist < 4.5 or _attack_cd > .32):
            move_dir = _reposition(flat,Vector3i(target_position.floor()))
        if can_strike and _attack_cd <= 0.0:
            _attack_cd = BOW_INTERVAL if skeleton else ATTACK_INTERVAL
            if skeleton:
                _side = -_side
                _move_cell.y = -1024
                manager.trace_shot(eyes, eyes + strike)
            if prey == player:
                player.take_damage(damage_amount,body.pos,3.2 if skeleton else 5.0)
            else:
                prey.hurt(damage_amount,body.pos)
    else:
        _path.clear()
        _wander_t -= delta
        if _wander_t <= 0.0:
            _wander_t = randf_range(2.0, 5.0)
            var angle: float = randf_range(0.0, TAU)
            _wander_dir = Vector3(cos(angle), 0.0, sin(angle)) * 0.4 if randf() >= 0.5 else Vector3.ZERO
        if not _wander_dir.is_zero_approx():
            if Navigation.direct(world, body, body.pos, _wander_dir.normalized(), 0.7):
                move_dir = _wander_dir
            else:
                # Decide uma vez ao topar com a borda. Não insiste no mesmo obstáculo.
                var side := _wander_dir.rotated(Vector3.UP, PI * 0.5)
                _wander_dir = Vector3.ZERO
                for option: Vector3 in [side, -side]:
                    if Navigation.direct(world, body, body.pos, option.normalized(), 1.0):
                        _wander_dir = option
                        move_dir = option
                        break
    var accel: float = 20.0 if body.on_floor else 9.0
    var speed: float = (2.9 if skeleton else CHASE_SPEED) if chasing else SPEED
    vel.x = move_toward(vel.x, move_dir.x * speed, accel * delta)
    vel.z = move_toward(vel.z, move_dir.z * speed, accel * delta)
    vel.y = maxf(vel.y - 22.0 * delta, -34.0)
    var sample: Vector3 = body.pos + Vector3.UP * 0.12
    if world.water_contains(sample):
        vel.y = move_toward(vel.y, 2.0, 20.0 * delta)
    if _jump and body.on_floor:
        vel.y = 7.85
    var previous_position: Vector3 = body.pos
    body.move(world, (vel + world.water_current(sample)) * delta,true,true)
    if body.blocked_x or body.blocked_z:
        _direct_clear = false
    if body.blocked_x:
        vel.x = 0.0
    if body.blocked_z:
        vel.z = 0.0
    if body.blocked_y:
        vel.y = 0.0
    _sync_position()
    var facing: Vector3 = flat if can_strike else move_dir
    if facing.length() > 0.05:
        yaw = lerp_angle(yaw, atan2(-facing.x, -facing.z), minf(1.0, 8.0 * delta))
        rotation.y = yaw
    # animação simples dos membros
    var traveled: Vector3 = body.pos - previous_position
    var spd: float = Vector2(traveled.x, traveled.z).length() / maxf(delta, 0.001)
    _walk_phase += spd * delta * 3.2
    var swing: float = sin(_walk_phase) * 0.8 * minf(1.0, spd / SPEED)
    var reach: float = 1.26 if chasing else 0.0
    if _attack_cd > ATTACK_INTERVAL - 0.34:
        reach += 0.31 * sin(clampf((ATTACK_INTERVAL - _attack_cd) / 0.34, 0.0, 1.0) * PI)
    _parts["leg_l"].rotation.x = swing
    _parts["leg_r"].rotation.x = -swing
    _parts["arm_l"].rotation.x = reach - swing * 0.6
    _parts["arm_r"].rotation.x = reach + swing * 0.6
    if skeleton:
        _hold_bow(can_strike,swing)
    _update_air(delta)
    if _dead:
        return
    # Queima durante o dia, sob o céu aberto.
    if not world.water_contains(sample) and manager != null and manager.daylight > 0.7 and world.sky_exposed(floori(body.pos.x), floori(body.pos.y + 1.0), floori(body.pos.z)):
        _burn_acc += delta
        if _burn_acc >= 1.0:
            _burn_acc = 0.0
            hp -= 2.0
            _hurt_t = 0.2
            _apply_tint()
            if hp <= 0.0:
                _die(false)
                return
    if skeleton:
        return
    _groan_t -= delta
    if _groan_t <= 0.0:
        _groan_t = randf_range(6.0, 14.0)
        if body.pos.distance_squared_to(player.global_position) < 576.0:
            Sfx.play_hostile("mob_groan" if randf() < 0.58 else "mob_groan_short", global_position, get_instance_id())

    

func _terrain_changed(p: Vector3i, old: int, new_id: int) -> void:
    if not Navigation.hazard_changed(old,new_id):
        return
    var cell := Vector3i(body.pos.floor())
    if p.distance_squared_to(cell) < DETECT_RANGE*DETECT_RANGE:
        _sense_from.y = -1024
        _move_cell.y = -1024
    if _dirty_route:
        return
    if absi(p.y-cell.y) <= 4 and absi(p.x-cell.x) <= 5 and absi(p.z-cell.z) <= 5:
        _dirty_route = true
    elif p in _path or p + Vector3i.UP in _path:
        _dirty_route = true

func _pursuit(_delta: float, target_position: Vector3) -> Vector3:
    var goal := Vector3i(target_position.floor())
    var cell := Vector3i(body.pos.floor())
    var delta_pos: Vector3 = target_position - body.pos
    var flat := Vector3(delta_pos.x,0,delta_pos.z)
    var direction := flat.normalized()
    var changed := _dirty_route or goal != _path_goal
    if changed or cell != _last_stance:
        _direct_clear = absf(delta_pos.y) < 0.57 and Navigation.direct(world,body,body.pos,direction,minf(flat.length(),5.0))
        _last_stance = cell
    if _direct_clear:
        _path.clear()
        _path_goal = goal
        _dirty_route = false
        _planned_from.y = -1024
        return direction
    if changed or (_path.is_empty() and _planned_from != cell):
        _path_goal = goal
        _planned_from = cell
        _dirty_route = false
        _path = Navigation.route(world,cell,goal,body)
    while not _path.is_empty():
        var step: Vector3i = _path.front()
        var offset: Vector3 = Vector3(step) + Vector3(0.5, 0, 0.5) - body.pos
        var horizontal := Vector3(offset.x, 0, offset.z)
        if horizontal.length_squared() > 0.19 * 0.19 or offset.y > 0.24:
            _jump = offset.y > 0.30 and horizontal.length_squared() < 1.4 * 1.4
            return horizontal.normalized()
        _path.pop_front()
    return Vector3.ZERO


func _update_air(delta: float) -> void:
    if not world.water_contains(body.pos + Vector3.UP * 1.58):
        _air = minf(MAX_AIR, _air + delta * 5.0)
        _drown_tick = 0.0
        return
    _air = maxf(0.0, _air - delta)
    if _air > 0.0:
        return
    _drown_tick += delta
    if _drown_tick >= 1.0:
        _drown_tick -= 1.0
        hp -= 2.0
        _hurt_t = 0.24
        _apply_tint()
        if hp <= 0.0:
            _die(false)
