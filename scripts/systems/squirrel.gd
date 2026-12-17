extends "res://scripts/systems/animal.gd"
## A toca ocupa a face do tronco. A única noz usa o byte da célula sob a copa.
var oak := Vector3i.ZERO
var door := Vector3i.ZERO
var nut := Vector3i.ZERO
var homeless := false
var inside := false
var _held_nut: Node3D
var carrying := false:
    set(value):
        carrying = value
        if _held_nut:
            _held_nut.visible = value
var _seeking := false
var _timer := Timer.new()
var _hole := Node3D.new()


func setup(owner_node: Node3D, animal_kind: Kind, data: Dictionary = {}) -> void:
    super.setup(owner_node, animal_kind, data)
    homeless = data.get("homeless", false)
    if homeless:
        _hole.free()
        _timer.free()
        return
    oak = data.get("root", Vector3i(position.floor()) - Vector3i.RIGHT)
    door = oak + Vector3i.RIGHT
    nut = door + Vector3i.RIGHT
    _hole.top_level = true
    add_child(_hole)
    _hole.global_position = Vector3(door) + Vector3(.015,.29,.5)
    _box(_hole, Vector3(.04,.56,.46), Vector3.ZERO, Color("#63371e"))
    _box(_hole, Vector3(.05,.40,.34), Vector3(.025,-.01,0), Color("#231815"))
    add_child(_timer)
    _timer.one_shot = true
    _timer.timeout.connect(_visit)
    _timer.start(1.0 if _block(nut) == Ids.FALLEN_NUT else randf_range(4.0,12.0))


func _animal_model() -> void:
    var coat: Color = [Color("#b6592a"), Color("#8c5336"), Color("#918c82"), Color("#503b32")][coat_variant]
    var cream := Color("#ffdb99")
    _box(self,Vector3(.64,.69,1.03),Vector3(0,.52,0),coat)
    _box(self,Vector3(.48,.46,.39),Vector3(0,.45,-.37),cream)
    _head = Node3D.new()
    _visual.add_child(_head)
    _head.position = Vector3(0,.89,-.51)
    _held_nut = Node3D.new()
    _held_nut.visible = carrying
    _head.add_child(_held_nut)
    _box(_held_nut,Vector3(.24,.24,.24),Vector3(0,-.28,-.47),Color("#ad6230"))
    _box(_held_nut,Vector3(.26,.08,.26),Vector3(0,-.20,-.47),Color("#6d4128"))
    _box(_head,Vector3(.68,.59,.61),Vector3.ZERO,coat)
    _box(_head,Vector3(.42,.22,.19),Vector3(0,-.12,-.34),cream)
    _box(_head,Vector3(.14,.12,.08),Vector3(0,-.03,-.46),Color("#2a1713"))
    for side in [-1,1]:
        _box(_head,Vector3(.044,.045,.022),Vector3(side*.22,.09,-.363),Color("#fff4dc"))
        _box(_head,Vector3(.16,.24,.14),Vector3(side*.23,.36,0),coat.darkened(.18))
        _box(_head,Vector3(.12,.16,.08),Vector3(side*.22,.055,-.32),Color("#231820"))
        for z in [-.31,.31]:
            var leg := Node3D.new()
            _visual.add_child(leg)
            leg.position = Vector3(side*.22,.32,z)
            _legs.append(leg)
            _box(leg,Vector3(.19,.30,.26),Vector3(0,-.15,0),coat.darkened(.25))
    _tail = Node3D.new()
    _visual.add_child(_tail)
    _tail.position = Vector3(0,.36,.44)
    _box(_tail,Vector3(.52,.64,.45),Vector3(0,.31,.31),coat)
    _box(_tail,Vector3(.65,.68,.61),Vector3(0,.85,.38),coat.lightened(.15))
    _box(_tail,Vector3(.55,.34,.54),Vector3(0,1.25,.17),cream)


func _block(p: Vector3i) -> int:
    return world.get_block(p.x,p.y,p.z)


func _goal(p: Vector3i) -> void:
    _land_goal = p
    _trail.clear()
    _reroute = true
    _seeking = true
    _timer.start(9.0)


func _visit() -> void:
    if homeless or hp <= 0 or is_queued_for_deletion():
        return
    if not world.is_simulation_active(oak.x, oak.z):
        _timer.start(6.0)
        return
    if _block(oak) != Ids.LOG_OAK:
        _leave_den()
        return
    if inside:
        if _block(door) != Ids.AIR or not world.is_solid(door.x,door.y-1,door.z) or manager.cell_blocked(door):
            _timer.start(6.0)
            return
        inside = false
        body.pos = Vector3(door) + Vector3(.5,.002,.5)
        _sync_position()
        _visual.show()
        set_physics_process(true)
        _timer.start(35.0)
        return
    if _flee_time > 0.0:
        _timer.start(4.0)
    elif carrying:
        _goal(door)
    elif _block(nut) == Ids.FALLEN_NUT:
        _goal(nut)
    else:
        _seeking = false
        _timer.start(30.0)
        if _block(nut) != Ids.AIR or not world.is_solid(nut.x,nut.y-1,nut.z):
            return
        for h in range(1,8):
            var tile := _block(nut + Vector3i.UP*h)
            if tile == Ids.LEAVES:
                var falling := Node3D.new()
                falling.top_level = true
                add_child(falling)
                var finish := Vector3(nut) + Vector3(.5,.09,.5)
                falling.global_position = finish + Vector3.UP * (h-.2)
                _box(falling,Vector3(.18,.18,.18),Vector3.ZERO,Color("#af7136"))
                var tween := falling.create_tween()
                tween.tween_property(falling,"global_position",finish,.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
                tween.tween_callback(_land)
                tween.tween_callback(falling.queue_free)
                break
            if tile != Ids.AIR:
                break


func _land() -> void:
    if not homeless and hp > 0 and world.is_simulation_active(oak.x, oak.z) and _block(oak) == Ids.LOG_OAK and _block(nut) == Ids.AIR and world.is_solid(nut.x,nut.y-1,nut.z):
        world.set_block(nut.x,nut.y,nut.z,Ids.FALLEN_NUT)
        _timer.start(3.0)


func _graze(delta: float) -> void:
    if _seeking and _land_goal != (door if carrying else nut):
        _seeking = false
    if _seeking and _flee_time <= 0.0:
        _wander_time = 2.0
        if body.pos.distance_squared_to(Vector3(_land_goal)+Vector3(.5,0,.5)) < .14:
            _seeking = false
            _trail.clear()
            _direction = Vector3.ZERO
            if carrying and _land_goal == door and _block(door) == Ids.AIR:
                carrying = false
                inside = true
                _visual.hide()
                _velocity = Vector3.ZERO
                set_physics_process(false)
                _timer.start(12.0)
            elif _land_goal == nut and _block(nut) == Ids.FALLEN_NUT:
                carrying = world.set_block(nut.x,nut.y,nut.z,Ids.AIR)
                _goal(door)
            return
    elif _flee_time > 0.0:
        _seeking = false
    super._graze(delta)


func _leave_den() -> void:
    homeless = true
    persistent = true
    _timer.stop()
    _hole.hide()
    manager.dens.erase(oak)
    _seeking = false
    _trail.clear()
    _wander_time = 0.0
    if inside:
        inside = false
        body.pos = Vector3(oak) + Vector3(.5,.002,.5)
        _sync_position()
        _visual.show()
        set_physics_process(true)


func _terrain_changed(p: Vector3i, old: int, new_id: int) -> void:
    if not homeless:
        if p == nut and new_id == Ids.FALLEN_NUT and not inside and not carrying:
            _timer.start(1.0)
        if p == oak and new_id != Ids.LOG_OAK:
            _leave_den()
    super._terrain_changed(p,old,new_id)
