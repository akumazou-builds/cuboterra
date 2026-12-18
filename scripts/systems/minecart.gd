extends Node3D
## Carrinho solo em trilhos planos e rampas retas. Dorme sem impulso e sem piloto.
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Look = preload("res://scripts/systems/railway_visual.gd")
enum Kind { BOAT = 10, MINECART = 12 }
const SPEED := 4.8
const BOOST_SPEED := 8.0
const BOOST_FALLOFF := 3.0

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
var _boost_speed := 0.0
var _power_pressed := false
var _power_paid_here := false
var _model: MeshInstance3D


func setup(system: Node3D, at: Vector3i, facing: Vector3i) -> void:
    railway = system
    cell = at
    heading = facing
    body.half_w = 0.44
    body.height = 0.72
    _model = MeshInstance3D.new()
    _model.mesh = Look.cart_mesh()
    add_child(_model)
    refresh_track()
    set_physics_process(false)


func _center(at: Vector3i) -> Vector3:
    var point := Vector3(at) + Vector3(.5, 0, .5)
    point.y = railway.track_height(at, point)
    return point


func _ramp_at(a: Vector3i, b: Vector3i, point: Vector3) -> Vector3i:
    var first: bool = railway.rise_dir(a) != Vector3i.ZERO
    var second: bool = railway.rise_dir(b) != Vector3i.ZERO
    if first and second:
        var column := Vector2i(floori(point.x), floori(point.z))
        return b if column == Vector2i(b.x, b.z) else a
    if first:
        return a
    return b if second else Vector3i.ZERO


func _surface(point: Vector3, ramp: Vector3i, fallback: float) -> float:
    return fallback if ramp == Vector3i.ZERO else railway.track_height(ramp, point)


func _rider_position(point: Vector3, ramp: Vector3i, player: Node3D) -> Vector3:
    var higher := Vector3(railway.rise_dir(ramp)) * float(player.body.half_w) if ramp != Vector3i.ZERO else Vector3.ZERO
    var seat_y := maxf(point.y + .38, _surface(point + higher, ramp, point.y) + .16)
    return Vector3(point.x, seat_y, point.z)


func _cart_blocked(point: Vector3, ramp: Vector3i) -> bool:
    if ramp == Vector3i.ZERO:
        return body.overlaps(railway.world, point)
    var rise: Vector3i = railway.rise_dir(ramp)
    # O perfil inclinado libera apenas o bloco que apoia o trilho de cima.
    # O resto do casco continua usando a caixa de colisão convencional.
    var far_support := ramp + rise
    var min_x := floori(point.x - body.half_w + 0.001)
    var max_x := ceili(point.x + body.half_w - 0.001) - 1
    var min_z := floori(point.z - body.half_w + 0.001)
    var max_z := ceili(point.z + body.half_w - 0.001) - 1
    var min_y := floori(point.y + 0.001)
    var top := _surface(point + Vector3(rise) * float(body.half_w), ramp, point.y) + float(body.height)
    for x in range(min_x, max_x + 1):
        for z in range(min_z, max_z + 1):
            for y in range(min_y, ceili(top - .001)):
                if Vector3i(x, y, z) == far_support:
                    continue
                var height: float = railway.world.collision_height(x, y, z, point.z - body.half_w, point.x - body.half_w, 2.0 * body.half_w)
                if height > 0.0 and point.y + .001 < float(y) + height:
                    return true
    return false


func _pitch(point: Vector3, ramp: Vector3i, dir: Vector3i) -> void:
    var forward := Vector3(dir.x, 0, dir.z).normalized() * .40
    var climb := _surface(point + forward, ramp, point.y) - _surface(point - forward, ramp, point.y)
    _model.rotation.x = atan2(climb, .8)


func refresh_track() -> void:
    if _going:
        return
    _place(_center(cell))
    var rise := _ramp_at(cell, cell, body.pos)
    var direction := heading
    if rise != Vector3i.ZERO:
        var axis: Vector3i = railway.rise_dir(rise)
        if Vector3(direction).dot(Vector3(axis)) >= 0.0:
            direction = axis
        else:
            direction = -axis
    _face(direction)
    _pitch(body.pos, rise, direction)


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
    if player.body.overlaps(railway.world, _rider_position(body.pos, _ramp_at(cell, next if _going else cell, body.pos), player)):
        return false
    if not _going and speed <= .05:
        var preferred: Vector3 = -player.head.global_basis.z
        var exit: Vector3i = railway.pick_exit(cell, preferred, Vector3i.ZERO)
        if exit != Vector3i.ZERO:
            heading = exit
            refresh_track()
    rider = player
    _drive_sign = 1.0
    _power_pressed = false
    rider.mount = self
    set_physics_process(false)
    return true


func end_ride() -> void:
    rider = null
    set_physics_process(speed > .05)


func _take_power() -> void:
    if not _power_paid_here and railway.take_power_boost(cell):
        _power_paid_here = true
        _boost_speed = BOOST_SPEED
        speed = BOOST_SPEED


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
        _boost_speed = 0.0
        _drive_sign = signf(throttle)
    var power_pressed := absf(throttle) > .1
    if power_pressed and not _power_pressed and not _going:
        _take_power()
    _power_pressed = power_pressed
    _boost_speed = move_toward(_boost_speed, 0.0, delta * BOOST_FALLOFF)
    speed = move_toward(speed, maxf(absf(throttle) * SPEED, _boost_speed), delta * 5.0)
    _travel(delta)
    player.global_position = _rider_position(body.pos, _ramp_at(cell, next if _going else cell, body.pos), player)
    player.body.pos = player.global_position
    player._update_water()


func shove(direction: Vector3) -> void:
    if is_instance_valid(rider) or speed > .15 or not railway.usable(cell):
        return
    var chosen: Vector3i = railway.pick_exit(cell, direction, Vector3i.ZERO)
    if chosen != Vector3i.ZERO:
        heading = chosen
        speed = 2.15
        if not _going:
            _take_power()
        set_physics_process(true)


func _physics_process(delta: float) -> void:
    if is_instance_valid(rider):
        set_physics_process(false)
        return
    _boost_speed = move_toward(_boost_speed, 0.0, delta * BOOST_FALLOFF)
    speed = move_toward(speed, 0.0, delta * .85)
    _travel(delta)
    if speed <= .05:
        _boost_speed = 0.0
        set_physics_process(false)


func _travel(delta: float) -> void:
    if not railway.usable(cell):
        speed = 0.0
        _boost_speed = 0.0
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
        _going = false
        refresh_track()
        speed = 0.0
        return
    var step := minf(1.0, progress + speed * minf(delta, .05))
    var destination := _center(cell).lerp(_center(next), step)
    var ramp := _ramp_at(cell, next, destination)
    destination.y = _surface(destination, ramp, destination.y)
    var rider_blocked := (is_instance_valid(rider)
        and bool(rider.body.overlaps(railway.world, _rider_position(destination, ramp, rider))))
    if rider_blocked or _cart_blocked(destination, ramp) or railway.other_cart_at(self, destination):
        speed = 0.0
        return
    _place(destination)
    _pitch(destination, ramp, next - cell)
    progress = step
    if progress >= 1.0:
        heading = next - cell
        cell = next
        _going = false
        _power_paid_here = false
        _take_power()
        railway.cart_changed_cell(self)


func stop_if_unloaded() -> void:
    if not railway.usable(cell):
        speed = 0.0
        _boost_speed = 0.0
        _going = false
        refresh_track()
        if is_instance_valid(rider):
            rider.dismount()
        set_physics_process(false)
