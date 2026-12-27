extends "res://scripts/systems/animal.gd"
## Busca local por evento. O chão guarda a noz até o animal chegar até ela.
const FORAGE_RADIUS := 7
const TREES := [Ids.LOG_OAK, Ids.WALNUT]
const BRANCHES := [Vector3i(2,0,0), Vector3i(0,0,-2), Vector3i(-2,0,0), Vector3i(0,0,2),
    Vector3i(1,0,1), Vector3i(-1,0,1), Vector3i(-1,0,-1), Vector3i(1,0,-1)]
var oak := Vector3i.ZERO
var door := Vector3i.ZERO
var nut := Vector3i.ZERO
var homeless := true
var inside := false
var stored_nuts := 0
var _round := 0
var _falling := false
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
    carrying = bool(data.get("carrying", false))
    stored_nuts = maxi(0, int(data.get("stored_nuts", 0)))
    _round = maxi(0, int(data.get("harvest_round", 0)))
    _hole.top_level = true
    _hole.hide()
    add_child(_hole)
    add_child(_timer)
    _timer.one_shot = true
    _timer.timeout.connect(_visit)
    var root: Variant = data.get("root")
    if root is Array and root.size() == 3:
        root = Vector3i(int(root[0]), int(root[1]), int(root[2]))
    if not data.get("homeless", false) and root is Vector3i:
        _adopt(root)
    _timer.start(randf_range(1.0, 2.0) if homeless or carrying or _block(nut) == Ids.FALLEN_NUT else randf_range(4.0, 12.0))


func _adopt(root: Vector3i) -> bool:
    var entry := root + Vector3i.RIGHT
    if manager.dens.has(root) or not world.is_simulation_active(root.x, root.z) or not world.is_simulation_active(entry.x, entry.z):
        return false
    if _block(root) not in TREES or _block(entry) != Ids.AIR or not world.is_solid(entry.x, entry.y-1, entry.z):
        return false
    if manager.cell_blocked(entry, self):
        return false
    oak = root
    door = entry
    nut = door + Vector3i.RIGHT
    homeless = false
    manager.dens[oak] = self
    if not _hole.get_child_count():
        _box(_hole, Vector3(.04,.56,.46), Vector3.ZERO, Color("#63371e"))
        _box(_hole, Vector3(.05,.40,.34), Vector3(.025,-.01,0), Color("#231815"))
    _hole.global_position = Vector3(door) + Vector3(.015,.29,.5)
    _hole.show()
    return true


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
    _timer.start(12.0)


# No máximo quatro recortes de cinco planos, somente em chunks simulados.
# Inclui árvores plantadas pelo jogador depois do índice de população inicial.
func _forage(center: Vector3i, trees: Array[Vector3i], fallen: Array[Vector3i]) -> void:
    var low := maxi(center.y - 2, 1)
    var high := mini(center.y + 2, 126)
    if low > high:
        return
    for cx in range((center.x - FORAGE_RADIUS) >> 4, ((center.x + FORAGE_RADIUS) >> 4) + 1):
        for cz in range((center.z - FORAGE_RADIUS) >> 4, ((center.z + FORAGE_RADIUS) >> 4) + 1):
            if not world.is_simulation_active(cx * 16, cz * 16):
                continue
            var chunk = world.chunks[Vector2i(cx, cz)]
            var band: PackedByteArray = chunk.blocks.slice(low << 8, (high + 1) << 8)
            for id in [Ids.FALLEN_NUT, Ids.LOG_OAK, Ids.WALNUT]:
                var index := band.find(id)
                while index >= 0:
                    var p: Vector3i = chunk.world_cell(index + (low << 8))
                    index = band.find(id, index + 1)
                    if center.distance_squared_to(p) > FORAGE_RADIUS * FORAGE_RADIUS:
                        continue
                    if id == Ids.FALLEN_NUT:
                        if world.supports(id, p):
                            fallen.append(p)
                    elif _block(p + Vector3i.DOWN) not in TREES and _block(p + Vector3i.UP) == id:
                        trees.append(p)


func _drop_from(tree: Vector3i) -> bool:
    for n in BRANCHES.size():
        var spot: Vector3i = tree + BRANCHES[(_round + n) % BRANCHES.size()]
        if not world.is_simulation_active(spot.x, spot.z) or _block(spot) != Ids.AIR or not world.supports(Ids.FALLEN_NUT, spot):
            continue
        for h in range(1, 9):
            var leaf := spot + Vector3i.UP * h
            var tile := _block(leaf)
            if tile == Ids.AIR:
                continue
            if tile != Ids.LEAVES:
                break
            nut = spot
            _falling = true
            var falling := Node3D.new()
            falling.top_level = true
            add_child(falling)
            var finish := Vector3(spot) + Vector3(.5,.09,.5)
            falling.global_position = finish + Vector3.UP * (h-.2)
            _box(falling,Vector3(.18,.18,.18),Vector3.ZERO,Color("#af7136"))
            var tween := falling.create_tween()
            tween.tween_property(falling,"global_position",finish,.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
            tween.tween_callback(_land.bind(leaf))
            tween.tween_callback(falling.queue_free)
            return true
    return false


func _visit() -> void:
    if hp <= 0 or is_queued_for_deletion() or _falling:
        return
    if not homeless and not world.is_simulation_active(oak.x, oak.z):
        _timer.start(6.0)
        return
    if not homeless and _block(oak) not in TREES:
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
        _timer.start(randf_range(5.0, 9.0))
        return
    if _flee_time > 0.0:
        _timer.start(4.0)
        return
    var trees: Array[Vector3i] = []
    var fallen: Array[Vector3i] = []
    if homeless or not carrying:
        _forage(Vector3i(body.pos.floor()) if homeless else door, trees, fallen)
    if homeless:
        for tree in trees:
            if _adopt(tree):
                break
    _seeking = false
    _timer.start(randf_range(5.0, 9.0))
    if carrying:
        if not homeless and _block(door) == Ids.AIR:
            _goal(door)
        return
    if not fallen.is_empty():
        nut = fallen[_round % fallen.size()]
        _goal(nut)
        return
    if not homeless:
        trees.erase(oak)
        trees.push_front(oak)
    for i in trees.size():
        if _drop_from(trees[(_round + i) % trees.size()]):
            break


func _land(leaf := Vector3i.ZERO) -> void:
    if not _falling:
        return
    _falling = false
    if hp <= 0 or carrying or is_queued_for_deletion() or not world.is_simulation_active(nut.x,nut.z):
        return
    if _block(leaf) == Ids.LEAVES and _block(nut) == Ids.AIR and world.supports(Ids.FALLEN_NUT, nut):
        if world.set_block(nut.x, nut.y, nut.z, Ids.FALLEN_NUT):
            _timer.start(1.0)


func _graze(delta: float) -> void:
    if _seeking and _land_goal != (door if carrying else nut):
        _seeking = false
    if _seeking and _flee_time <= 0.0:
        _wander_time = 2.0
        if body.pos.distance_squared_to(Vector3(_land_goal)+Vector3(.5,0,.5)) < .14:
            _seeking = false
            _trail.clear()
            _direction = Vector3.ZERO
            if carrying and not homeless and _land_goal == door and _block(door) == Ids.AIR and _block(oak) in TREES:
                carrying = false
                stored_nuts += 1
                inside = true
                _visual.hide()
                _velocity = Vector3.ZERO
                set_physics_process(false)
                _timer.start(12.0)
            elif not carrying and _land_goal == nut and _block(nut) == Ids.FALLEN_NUT:
                carrying = world.set_block(nut.x,nut.y,nut.z,Ids.AIR)
                if carrying:
                    _round += 1
                    Sfx.ambient("squirrel",body.pos,get_instance_id(),-6.0,3000)
                if carrying and not homeless:
                    _goal(door)
                else:
                    _timer.start(2.0)
            return
    elif _flee_time > 0.0:
        _seeking = false
    super._graze(delta)


func _leave_den() -> void:
    homeless = true
    persistent = true
    _timer.start(2.0)
    _hole.hide()
    if manager.dens.get(oak) == self:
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
    if not homeless and p == oak and new_id not in TREES:
        _leave_den()
    if new_id == Ids.FALLEN_NUT and not inside and not carrying and not _seeking:
        if Vector3i(body.pos.floor()).distance_squared_to(p) <= FORAGE_RADIUS * FORAGE_RADIUS:
            _timer.start(1.0)
    elif p == nut and old == Ids.FALLEN_NUT and _seeking and not carrying:
        _seeking = false
        _trail.clear()
        _timer.start(1.0)
    super._terrain_changed(p,old,new_id)
