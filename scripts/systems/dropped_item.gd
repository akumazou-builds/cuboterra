extends Node3D
## Item largado no mundo: cai, gira e é atraído/coletado automaticamente pelo jogador.

const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const VoxelBody = preload("res://scripts/voxel/voxel_body.gd")

var _rest_revision := -1
var chunk := Vector2i.ZERO
var item_id: int = 0
var count: int = 1
var durability: int = -1
var protection: int = 0
var sharpness: int = 0
var feather_falling: int = 0
var runes := {}
var art := ""
var body = VoxelBody.new()
var vel: Vector3 = Vector3.ZERO
var age: float = 0.0
var pickup_delay: float = 0.7
var world: Node3D = null
var player: Node3D = null
var inventory = null
var manager: Node = null
var _mesh: MeshInstance3D = null
@onready var _settings: Node = self.get_node("/root/Settings")
var _static_pose := false


func setup(p_manager: Node, p_world: Node3D, p_player: Node3D, p_inv, id: int, n: int, dur: int, pos: Vector3, v: Vector3, protection_level: int, painting := "", blade_sharpness := 0, boot_feather := 0, tool_levels := {}) -> void:
    art = painting
    manager = p_manager
    world = p_world
    player = p_player
    inventory = p_inv
    item_id = id
    count = n
    durability = dur
    protection = protection_level
    sharpness = blade_sharpness
    feather_falling = boot_feather
    runes = tool_levels.duplicate()
    vel = v
    body.half_w = 0.14
    body.height = 0.28
    body.pos = pos - Vector3(0.0, 0.14, 0.0)
    global_position = pos
    _mesh = MeshInstance3D.new()
    _mesh.mesh = Geo.item_mesh(id)
    _mesh.material_override = world.mat_opaque
    _mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_mesh)
    if not art.is_empty():
        preload("res://scripts/player/shield_art.gd").apply(_mesh,art)


func _physics_process(delta: float) -> void:
    if world == null:
        return
    age += delta
    if age > 300.0:
        queue_free()
        return
    var attracted: bool = false
    if age >= pickup_delay and is_instance_valid(player) and not player.command_spectator_view and inventory != null:
        var to_p: Vector3 = (player.global_position + Vector3(0.0, 0.9, 0.0)) - global_position
        var dist_squared: float = to_p.length_squared()
        if dist_squared < 0.75 * 0.75:
            _collect()
            return
        if dist_squared < 2.6 * 2.6:
            attracted = true
            vel = vel.lerp(to_p.normalized() * 9.0, minf(1.0, 12.0 * delta))
    if _settings.animate_drops:
        _static_pose = false
        _mesh.rotation.y += delta * 1.6
        _mesh.position.y = 0.06 * sin(age * 3.0) + 0.06
    elif not _static_pose:
        _static_pose = true
        _mesh.rotation.y = PI * 0.25
        _mesh.position.y = 0.06
    if not attracted and _rest_revision == world.terrain_revision:
        return
    if not attracted:
        vel.y = maxf(vel.y - 24.0 * delta, -30.0)
    var sample: Vector3 = body.pos + Vector3.UP * body.height * 0.5
    var current: Vector3 = world.water_current(sample)
    body.move(world, (vel + current) * delta)
    if body.blocked_y:
        vel.y = 0.0
        vel.x = move_toward(vel.x, 0.0, 12.0 * delta)
        vel.z = move_toward(vel.z, 0.0, 12.0 * delta)
    if body.blocked_x:
        vel.x = 0.0
    if body.blocked_z:
        vel.z = 0.0
    global_position = body.pos + Vector3(0.0, 0.14, 0.0)
    var key := Vector2i(floori(global_position.x) >> 4, floori(global_position.z) >> 4)
    if key != chunk:
        manager.track(self, key)
    var resting: bool = body.on_floor and vel == Vector3.ZERO and current == Vector3.ZERO
    _rest_revision = world.terrain_revision if resting else -1


func _collect() -> void:
    var left: int = inventory.add_item(item_id, count, durability, protection, art, sharpness, feather_falling, runes)
    if left < count:
        Sfx.play("pickup", -6.0, randf_range(0.9, 1.25))
        if manager != null:
            manager.picked.emit(item_id, count - left)
    if left <= 0:
        queue_free()
    else:
        count = left
        pickup_delay = age + 1.0
