extends Node3D
## Fauna voxel. Animais pastam e fogem; o guardião de neve só reage a inimigos.

signal died(animal)

const Ids = preload("res://scripts/core/ids.gd")
const Navigation = preload("res://scripts/systems/mob_navigation.gd")
const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")

enum Kind { SHEEP, COW, OX, HORSE, SNOW_GUARDIAN, PONY, RABBIT, DEER, BEE, NESS, BOAT }

var body = VoxelBody.new()
var kind: Kind
var hp: float
var world: Node3D
var manager: Node3D
var _velocity := Vector3.ZERO
var _direction := Vector3.ZERO
var _wander_time: float = 1.0
var _flee_time: float = 0.0
var _phase: float = 0.0
var _attack_time: float = 0.0
var _legs: Array[Node3D] = []
var juvenile: bool = false
var dwarf: bool = false
var saddle: bool = false
var persistent: bool = false
var run_speed: float = 7.0
var jump_height: float = 1.6
var growth_at: float = 0.0
var fed_until: float = 0.0
var breed_again: float = 0.0
var rider: Node3D
var _visual: Node3D
var _original_height: float = 1.35
var _original_width: float = 0.36
var _ride_jump: bool = false


func setup(owner_node: Node3D, animal_kind: Kind, data: Dictionary = {}) -> void:
    manager = owner_node
    world = manager.world
    kind = animal_kind
    hp = float(data.get("hp", [8,12,18,16,38,16,5,14,6,90,12][kind]))
    body.pos = global_position
    juvenile = bool(data.get("juvenile", false))
    dwarf = bool(data.get("dwarf", false))
    saddle = bool(data.get("saddle", false))
    persistent = bool(data.get("persistent", false))
    growth_at = float(data.get("growth",0.0))
    breed_again = float(data.get("breed_again",0.0))
    if kind == Kind.HORSE or kind == Kind.PONY:
        run_speed = float(data["speed"]) if data.has("speed") else randf_range(7.0,15.0)
        jump_height = float(data["jump"]) if data.has("jump") else randf_range(1.6,6.0)
    rebuild_model()
    if juvenile and not dwarf:
        var growth := Timer.new()
        growth.one_shot = true
        add_child(growth)
        growth.timeout.connect(_grow_up)
        growth.start(maxf(0.05, growth_at - float(manager.get_parent().play_time)))


func rebuild_model() -> void:
    if _visual != null:
        remove_child(_visual)
        _visual.queue_free()
    _legs.clear()
    _visual = Node3D.new()
    add_child(_visual)
    var ratio: float = [1.0,1.18,1.30,2.0,1.0,1.0,0.37,1.2,0.40,2.8,1.0][kind]
    if juvenile and kind != Kind.PONY:
        ratio *= 0.52
    _visual.scale = Vector3.ONE * ratio
    _original_height = (1.70 if kind in [Kind.HORSE,Kind.PONY,Kind.DEER,Kind.SNOW_GUARDIAN] else 1.2) * ratio
    _original_width = (0.44 if kind == Kind.OX else 0.36) * ratio
    body.height = _original_height
    body.half_w = _original_width
    if kind == Kind.SNOW_GUARDIAN:
        _snow_model()
    elif kind == Kind.BOAT:
        _boat_model()
        body.height = 0.55
        body.half_w = 0.63
    else:
        _animal_model()


func _grow_up() -> void:
    if not juvenile or dwarf:
        return
    juvenile = false
    if kind == Kind.PONY:
        kind = Kind.HORSE
    rebuild_model()


func can_ride() -> bool:
    return kind == Kind.BOAT or (saddle and ((kind == Kind.HORSE and not juvenile) or (kind == Kind.PONY and dwarf)))


func ride_step(player: Node3D, delta: float) -> void:
    var enabled: bool = player.input_enabled
    var steering: Vector2 = Input.get_vector("move_left","move_right","move_forward","move_back") if enabled else Vector2.ZERO
    var water: bool = world.water_contains(global_position + Vector3.UP * 0.08)
    var speed: float = 16.5 if dwarf else run_speed
    if kind == Kind.BOAT:
        speed = 7.3 if water else 0.9
    rotation.y -= steering.x * 2.0 * delta
    var direction: Vector3 = -global_basis.z * (-steering.y) * speed
    _velocity.x = move_toward(_velocity.x, direction.x, delta * 12.0)
    _velocity.z = move_toward(_velocity.z, direction.z, delta * 12.0)
    var pressed: bool = enabled and Input.is_action_pressed("jump")
    if kind != Kind.BOAT and pressed and not _ride_jump and body.on_floor:
        _velocity.y = sqrt(36.0 * (2.2 if dwarf else jump_height))
    _ride_jump = pressed
    _velocity.y = move_toward(_velocity.y, 0.16, 15.0 * delta) if water else maxf(-12.0, _velocity.y - 18.0 * delta)
    body.move(world, _velocity * delta)
    if body.blocked_y:
        _velocity.y = 0.0
    global_position = body.pos
    _animate_legs(delta)
    player.global_position = global_position + Vector3.UP * (0.32 if kind == Kind.BOAT else body.height * 0.71)


func _boat_model() -> void:
    var wood := Color("#916643")
    _box(self, Vector3(1.25,0.18,1.95), Vector3(0,0.12,0), wood)
    for side in [-1,1]:
        _box(self, Vector3(0.14,0.39,1.86), Vector3(side*0.59,0.32,0), wood.lightened(0.14))
    for end in [-1,1]:
        _box(self, Vector3(1.17,0.38,0.18), Vector3(0,0.32,end*0.88), wood)
    _box(self, Vector3(1.04,0.13,0.32), Vector3(0,0.34,0.05), wood.darkened(0.12))


func _box(parent: Node3D, dimensions: Vector3, offset: Vector3, color: Color, tile: int = -1) -> void:
    var instance := MeshInstance3D.new()
    if tile >= 0:
        instance.mesh = preload("res://scripts/voxel/voxel_geometry.gd").cube_mesh(tile, tile, tile, 1.0, 0.0)
        instance.material_override = world.mat_opaque
        instance.scale = dimensions
    else:
        var mesh := BoxMesh.new()
        mesh.size = dimensions
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mesh.material = material
        instance.mesh = mesh
    instance.position = offset
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    (_visual if parent == self else parent).add_child(instance)


func _animal_model() -> void:
    if kind == Kind.BEE:
        _box(self, Vector3(0.8,0.63,1.12), Vector3(0,0.44,0), Color.WHITE, 200)
        for side in [-1,1]:
            _box(self,Vector3(0.16,0.21,0.08),Vector3(side*0.27,0.49,-0.56),Color("#282125"))
            _box(self,Vector3(0.55,0.055,0.48),Vector3(side*0.53,0.81,0.04),Color("#cce7e6"))
            _box(self,Vector3(0.07,0.24,0.08),Vector3(side*0.17,0.81,-0.41),Color("#4c3528"))
        return
    if kind == Kind.RABBIT:
        _box(self,Vector3(0.69,0.69,0.89),Vector3(0,0.42,0.13),Color.WHITE,198)
        _box(self,Vector3(0.47,0.47,0.46),Vector3(0,0.72,-0.35),Color.WHITE,198)
        _box(self,Vector3.ONE*0.23,Vector3(0,0.48,0.63),Color("#ede0cf"))
        for side in [-1,1]:
            _box(self,Vector3(0.13,0.50,0.12),Vector3(side*0.14,1.14,-0.33),Color("#996f68"))
            _box(self,Vector3(0.08,0.08,0.04),Vector3(side*0.17,0.76,-0.59),Color("#211f21"))
            _box(self,Vector3(0.22,0.18,0.49),Vector3(side*0.28,0.11,0.10),Color("#907462"))
        return
    if kind == Kind.NESS:
        _box(self,Vector3(0.89,0.54,1.55),Vector3(0,0.51,0),Color.WHITE,201)
        _box(self,Vector3(0.24,1.05,0.28),Vector3(0,1.06,-0.63),Color.WHITE,201)
        _box(self,Vector3(0.30,0.23,0.54),Vector3(0,1.61,-0.75),Color.WHITE,201)
        _box(self,Vector3(0.26,0.20,0.84),Vector3(0,0.52,1.05),Color.WHITE,201)
        for side in [-1,1]:
            for end in [-1,1]:
                _box(self,Vector3(0.56,0.08,0.24),Vector3(side*0.59,0.39,end*0.43),Color("#446762"))
            _box(self,Vector3(0.04,0.05,0.06),Vector3(side*0.15,1.66,-0.87),Color("#17282a"))
        return
    if kind == Kind.OX:
        _box(self,Vector3(0.89,0.44,0.66),Vector3(0,1.07,-0.27),Color.WHITE,194)
    if kind == Kind.SHEEP:
        _box(self,Vector3(0.77,0.72,0.96),Vector3(0,0.77,0.02),Color.WHITE,192)
    var model_kind: int = Kind.HORSE if kind in [Kind.PONY,Kind.DEER,Kind.NESS] else (Kind.SHEEP if kind in [Kind.RABBIT,Kind.BEE] else kind)
    var palette: Array[Color] = [Color("#ded6b8"), Color("#976447"), Color("#675149"), Color("#935e3d")]
    var coat: Color = palette[model_kind]
    if kind == Kind.NESS:
        coat = Color("#47746d")
    elif kind == Kind.BEE:
        coat = Color("#dca645")
    elif kind == Kind.RABBIT:
        coat = Color("#a5846a")
    var dark: Color = coat.darkened(0.44)
    var length: float = [0.88, 1.16, 1.28, 1.34][model_kind]
    var width: float = [0.62, 0.72, 0.87, 0.64][model_kind]
    if kind == Kind.DEER:
        width *= 0.70
        length *= 0.82
    var knee: float = 0.64 if model_kind == Kind.HORSE else 0.53
    _box(self, Vector3(width, 0.58, length), Vector3(0, knee + 0.23, 0.03), coat, 192+kind)
    var head_y: float = knee + (0.69 if model_kind == Kind.HORSE else 0.43)
    var head_z: float = -length * 0.54
    if model_kind == Kind.HORSE:
        _box(self, Vector3(0.34, 0.67, 0.35), Vector3(0, head_y - 0.26, head_z + 0.18), coat)
        _box(self, Vector3(0.19, 0.55, 0.14), Vector3(0, head_y - 0.20, head_z + 0.39), dark)
    _box(self, Vector3(width * 0.69, 0.38, 0.42), Vector3(0, head_y, head_z), dark if kind == Kind.SHEEP else coat, -1 if kind == Kind.SHEEP else 192+kind)
    _box(self, Vector3(width * 0.58, 0.19, 0.23), Vector3(0, head_y - 0.085, head_z - 0.24), coat.lightened(0.28))
    for side in [-1.0, 1.0]:
        _box(self, Vector3(0.057, 0.058, 0.03), Vector3(side * width * 0.24, head_y + 0.068, head_z - 0.215), Color("#232823"))
        _box(self, Vector3(0.15, 0.105, 0.155), Vector3(side * width * 0.39, head_y + 0.12, head_z + 0.03), dark)
        if kind == Kind.OX:
            _box(self, Vector3(0.19, 0.075, 0.10), Vector3(side * 0.37, head_y + 0.22, head_z), Color("#e0d2af"))
            _box(self, Vector3(0.072, 0.16, 0.095), Vector3(side * 0.441, head_y + 0.28, head_z), Color("#e0d2af"))
        if model_kind == Kind.HORSE:
            _box(self, Vector3(0.092, 0.21, 0.107), Vector3(side * 0.14, head_y + 0.24, head_z + 0.04), coat)
        if kind == Kind.COW:
            _box(self,Vector3(0.10,0.16,0.11),Vector3(side*0.20,head_y+0.24,head_z),Color("#dbcead"))
            _box(self,Vector3(0.38,0.15,0.15),Vector3(0,head_y-0.08,head_z-0.30),Color("#c59483"))
            _box(self, Vector3(0.015, 0.30, 0.43), Vector3(side * (width * 0.5 + 0.002), knee + 0.19, side * 0.16), Color("#e5d7b8"))
        for end in [-1.0, 1.0]:
            var leg := Node3D.new()
            leg.position = Vector3(side * width * 0.34, knee, end * length * 0.35)
            _visual.add_child(leg)
            _legs.append(leg)
            _box(leg, Vector3(0.155, knee - 0.08, 0.17), Vector3(0, -knee * 0.44, 0), dark)
            _box(leg, Vector3(0.175, 0.12, 0.185), Vector3(0, -knee + 0.055, 0), Color("#483a34"))
    _box(self, Vector3(0.11, 0.30 if model_kind == Kind.HORSE else 0.18, 0.14), Vector3(0, knee + 0.10, length * 0.61), dark)

    if kind == Kind.BEE:
        for side in [-1,1]:
            _box(self,Vector3(0.35,0.07,0.48),Vector3(side*0.3,1.1,0),Color("#ede5ba"))
        _box(self,Vector3(width+0.02,0.59,0.16),Vector3(0,knee+0.23,0.12),Color("#594125"))
    if kind == Kind.RABBIT:
        for side in [-1,1]:
            _box(self,Vector3(0.11,0.38,0.11),Vector3(side*0.13,head_y+0.29,head_z),coat.lightened(0.12))
    if kind == Kind.DEER:
        for side in [-1,1]:
            _box(self,Vector3(0.08,0.31,0.08),Vector3(side*0.18,head_y+0.34,head_z),dark)
            _box(self,Vector3(0.26,0.065,0.09),Vector3(side*0.25,head_y+0.44,head_z),dark)
    if kind == Kind.NESS:
        _box(self,Vector3(0.22,0.35,0.72),Vector3(0,knee+0.12,length*0.8),coat)
        _box(self,Vector3(0.72,0.07,0.25),Vector3(0,knee,length*0.98),coat.darkened(0.2))


func _snow_model() -> void:
    _box(self, Vector3(0.84, 0.60, 0.80), Vector3(0, 0.30, 0), Color("#d9e8e9"))
    _box(self, Vector3(0.68, 0.53, 0.65), Vector3(0, 0.85, 0), Color("#e7f0ed"))
    _box(self, Vector3(0.51, 0.48, 0.51), Vector3(0, 1.34, 0), Color("#f0f4ed"))
    _box(self, Vector3(0.53, 0.10, 0.55), Vector3(0, 1.61, 0), Color("#5a455e"))
    _box(self, Vector3(0.37, 0.18, 0.38), Vector3(0, 1.71, 0), Color("#5a455e"))
    for side in [-1.0, 1.0]:
        _box(self, Vector3(0.06, 0.065, 0.018), Vector3(side * 0.11, 1.39, -0.26), Color("#32343c"))
        _box(self, Vector3(0.31, 0.075, 0.078), Vector3(side * 0.44, 0.92, -0.025), Color("#775741"))
    _box(self, Vector3(0.086, 0.10, 0.22), Vector3(0, 1.31, -0.35), Color("#d68a4d"))


func hurt(amount: float, from_position: Vector3) -> void:
    if hp <= 0.0:
        return
    hp -= amount
    if hp <= 0.0:
        if kind != Kind.SNOW_GUARDIAN:
            manager.drops.spawn(global_position + Vector3.UP * 0.4, Ids.RAW_MEAT, 1 + int(kind == Kind.COW or kind == Kind.OX))
            if kind == Kind.SHEEP:
                manager.drops.spawn(global_position + Vector3.UP * 0.5, Ids.WOOL, 1)
        died.emit(self)
        queue_free()
        return
    if kind != Kind.SNOW_GUARDIAN:
        var away: Vector3 = global_position - from_position
        _direction = Vector3(away.x, 0, away.z).normalized()
        _flee_time = 2.4


func _physics_process(delta: float) -> void:
    if world == null or hp <= 0.0 or is_instance_valid(rider):
        return
    if kind == Kind.SNOW_GUARDIAN:
        _guard(delta)
    elif kind == Kind.NESS:
        var direction: Vector3 = manager.player.global_position - global_position
        _direction = Vector3(direction.x,0,direction.z).normalized()
        _attack_time -= delta
        if direction.length() < 4.0 and _attack_time <= 0.0:
            _attack_time = 1.8
            manager.player.take_damage(7.0,global_position,3.0)
    elif kind != Kind.BOAT:
        _graze(delta)
    var speed: float = 2.55 if _flee_time > 0.0 else (1.45 if kind == Kind.HORSE else 1.04)
    _velocity.x = move_toward(_velocity.x, _direction.x * speed, delta * 9.0)
    _velocity.z = move_toward(_velocity.z, _direction.z * speed, delta * 9.0)
    _velocity.y = maxf(_velocity.y - 19.0 * delta, -25.0)
    var sample: Vector3 = body.pos + Vector3.UP * 0.15
    if world.water_contains(sample):
        _velocity.y = move_toward(_velocity.y, 0.35 if kind in [Kind.BOAT,Kind.NESS] else 1.2, delta * 8.0)
    elif kind == Kind.BEE:
        var floor_y: int = world.column_top(floori(body.pos.x),floori(body.pos.z))
        var height: float = floor_y + 2.35 + 0.26 * sin(_wander_time * 2.0)
        _velocity.y = clampf((height - body.pos.y) * 2.0, -1.7, 2.1)
    body.move(world, (_velocity + world.water_current(sample)) * delta)
    if body.blocked_y:
        _velocity.y = 0.0
    global_position = body.pos
    if _direction.length_squared() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(-_direction.x, -_direction.z), minf(1.0, delta * 5.0))
    _animate_legs(delta)


func _animate_legs(delta: float) -> void:
    var moving: float = Vector2(_velocity.x, _velocity.z).length()
    _phase = fposmod(_phase + moving * delta * 4.0, TAU)
    for i in range(_legs.size()):
        var sign_value: float = 1.0 if i == 0 or i == 3 else -1.0
        _legs[i].rotation.x = sin(_phase) * sign_value * minf(moving * 0.52, 0.8)


func _graze(delta: float) -> void:
    _flee_time = maxf(0, _flee_time - delta)
    _wander_time -= delta
    if _flee_time <= 0.0 and _wander_time <= 0.0:
        _wander_time = randf_range(2.7, 6.0)
        var angle: float = randf_range(0, TAU)
        _direction = Vector3(cos(angle), 0, sin(angle)) if randf() > 0.4 else Vector3.ZERO
    if not _direction.is_zero_approx() and not Navigation.direct(world, body, body.pos, _direction, 0.9):
        var above: Vector3 = body.pos + Vector3.UP * 1.03
        if body.on_floor and not body.overlaps(world, above) and Navigation.direct(world, body, above, _direction, 0.9):
            _velocity.y = 7.2
        else:
            _direction = Vector3.ZERO
            _wander_time = 0.5


func _guard(delta: float) -> void:
    _attack_time -= delta
    if _attack_time > 0.0:
        return
    _attack_time = 0.45
    var target: Node3D
    var best: float = 11.0
    var origin: Vector3 = global_position + Vector3.UP * 1.28
    for hostile in manager.mobs:
        if not is_instance_valid(hostile) or hostile.hp <= 0.0:
            continue
        var p: Vector3 = hostile.global_position + Vector3.UP
        var ray: Vector3 = p - origin
        if ray.length() < best and world.raycast(origin, ray, ray.length()).is_empty():
            best = ray.length()
            target = hostile
    if target == null:
        _direction = Vector3.ZERO
        return
    var aim: Vector3 = target.global_position - global_position
    rotation.y = atan2(-aim.x, -aim.z)
    _attack_time = 1.55
    _throw_snowball(origin, target)


func _throw_snowball(origin: Vector3, target: Node3D) -> void:
    var ball := Node3D.new()
    manager.add_child(ball)
    ball.global_position = origin
    _box(ball, Vector3.ONE * 0.15, Vector3.ZERO, Color("#edf9ff"))
    var end: Vector3 = target.global_position + Vector3.UP
    var flight: float = origin.distance_to(end) / 15.0
    var tween := ball.create_tween()
    tween.tween_property(ball, "global_position", end, flight)
    tween.tween_callback(func() -> void:
        if is_instance_valid(target) and target.global_position.distance_to(end - Vector3.UP) < 1.9:
            target.hurt(1.0, origin)
        ball.queue_free())
