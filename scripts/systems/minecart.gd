extends Node3D
## Carrinho solo em trilhos planos. Dorme sem impulso e sem piloto.
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Look = preload("res://scripts/systems/railway_visual.gd")
enum Kind { BOAT = 10, MINECART = 12 }
const SPEED := 4.8

var kind := Kind.MINECART
var hp := 10.0
var saddle := false
var _drive_sign := 1.0
var body = Body.new()
var rider: Node3D
var railway: Node3D
var cell: Vector3i
var next: Vector3i
var heading := Vector3i.FORWARD
var speed := 0.0
var progress := 0.0
var _going := false


func setup(system: Node3D, at: Vector3i, facing: Vector3i) -> void:
    railway = system
    cell = at
    heading = facing
    body.half_w = 0.44
    body.height = 0.72
    var model := MeshInstance3D.new()
    model.mesh = Look.cart_mesh()
    add_child(model)
    _place(_center(cell))
    _face(heading)
    set_physics_process(false)


func _center(at: Vector3i) -> Vector3:
    return Vector3(at) + Vector3(.5, Look.TRACK_HEIGHT, .5)


func _place(at: Vector3) -> void:
    body.pos = at
    global_position = at


func _face(dir: Vector3i) -> void:
    rotation.y = atan2(-float(dir.x), -float(dir.z))


func visual_seat_height() -> float:
    return .50


func start_ride(player: Node3D) -> bool:
    if is_instance_valid(rider) or is_instance_valid(player.mount) or not railway.usable(cell):
        return false
    if player.body.overlaps(railway.world, body.pos + Vector3.UP * .38):
        return false
    rider = player
    _drive_sign = 1.0
    rider.mount = self
    set_physics_process(false)
    return true


func end_ride() -> void:
    rider = null
    set_physics_process(speed > .05)


func ride_step(player: Node3D, delta: float) -> void:
    var throttle := 0.0
    if player.input_enabled:
        throttle = Input.get_axis("move_back", "move_forward")
    if absf(throttle) > .1 and signf(throttle) != _drive_sign:
        if _going:
            var old_cell := cell
            cell = next
            next = old_cell
            progress = 1.0 - progress
            heading = next - cell
            _face(heading)
        else:
            heading = -heading
        speed = 0.0
        _drive_sign = signf(throttle)
    speed = move_toward(speed, absf(throttle) * SPEED, delta * 5.0)
    _travel(delta)
    player.global_position = global_position + Vector3.UP * .38
    player.body.pos = player.global_position
    player._update_water()


func shove(direction: Vector3) -> void:
    if is_instance_valid(rider) or speed > .15 or not railway.usable(cell):
        return
    var chosen: Vector3i = railway.pick_exit(cell, direction, Vector3i.ZERO)
    if chosen != Vector3i.ZERO:
        heading = chosen
        speed = 2.15
        set_physics_process(true)


func _physics_process(delta: float) -> void:
    if is_instance_valid(rider):
        set_physics_process(false)
        return
    speed = move_toward(speed, 0.0, delta * .85)
    _travel(delta)
    if speed <= .05:
        set_physics_process(false)


func _travel(delta: float) -> void:
    if not railway.usable(cell):
        speed = 0.0
        return
    if speed <= .01:
        return
    if not _going:
        var dir: Vector3i = railway.pick_exit(cell, Vector3(heading), -heading)
        if dir == Vector3i.ZERO:
            speed = 0.0
            return
        next = cell + dir
        progress = 0.0
        _going = true
        _face(dir)
    if not railway.usable(next):
        _place(_center(cell))
        _going = false
        speed = 0.0
        return
    var step := minf(1.0, progress + speed * minf(delta, .05))
    var destination := _center(cell).lerp(_center(next), step)
    var rider_blocked := (is_instance_valid(rider)
        and bool(rider.body.overlaps(railway.world, destination + Vector3.UP * .38)))
    if rider_blocked or body.overlaps(railway.world, destination) or railway.other_cart_at(self, destination):
        speed = 0.0
        return
    _place(destination)
    progress = step
    if progress >= 1.0:
        heading = next - cell
        cell = next
        _going = false
        railway.cart_changed_cell(self)


func stop_if_unloaded() -> void:
    if not railway.usable(cell):
        speed = 0.0
        _going = false
        _place(_center(cell))
        if is_instance_valid(rider):
            rider.dismount()
        set_physics_process(false)
