extends Node3D
## Trilhos esparsos de mundos solo, sem reutilizar números do bloco antigo.
const Ids = preload("res://scripts/core/ids.gd")
const Look = preload("res://scripts/systems/railway_visual.gd")
const Cart = preload("res://scripts/systems/minecart.gd")
const DIRS := [Vector3i.FORWARD, Vector3i.RIGHT, Vector3i.BACK, Vector3i.LEFT]
const MAX_RAILS := 1024
const MAX_CARTS := 16

var game: Node3D
var world: Node3D
var _tracks := {}
var _chunks := {}
var _views := {}
var _carts: Array[Node3D] = []


func setup(owner_game: Node3D, data: Dictionary) -> void:
    game = owner_game
    world = owner_game.world
    var rails: Variant = data.get("rails", [])
    var carts: Variant = data.get("carts", [])
    if data.get("v", 0) == 1 and rails is Array:
        for row: Variant in rails.slice(0, MAX_RAILS):
            var at := _decode_cell(row)
            if at.y >= 1 and not _tracks.has(at):
                _remember(at, 1 if int(row[3]) == 1 else 0)
    if data.get("v", 0) == 1 and carts is Array:
        for row: Variant in carts.slice(0, MAX_CARTS):
            var at := _decode_cell(row)
            if _tracks.has(at) and not _cart_at(at):
                _create_cart(at, DIRS[clampi(int(row[3]), 0, 3)])
    world.block_changed.connect(_on_block)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_chunk_off)
    for key: Vector2i in _chunks:
        if world.is_simulation_active(key.x << 4, key.y << 4):
            _on_chunk(key)


static func _decode_cell(row: Variant) -> Vector3i:
    if not row is Array or row.size() != 4:
        return Vector3i.ZERO
    for entry: Variant in row:
        if not (entry is int or entry is float) or not is_finite(float(entry)) or absf(float(entry)) > 1048576.0:
            return Vector3i.ZERO
    var at := Vector3i(int(row[0]), int(row[1]), int(row[2]))
    return at if at.y <= 126 else Vector3i.ZERO


static func _chunk(at: Vector3i) -> Vector2i:
    return Vector2i(at.x >> 4, at.z >> 4)


func _remember(at: Vector3i, axis: int) -> void:
    _tracks[at] = axis
    var key := _chunk(at)
    if not _chunks.has(key):
        _chunks[key] = {}
    _chunks[key][at] = true


func save_state() -> Dictionary:
    var rails: Array = []
    for at: Vector3i in _tracks:
        rails.append([at.x, at.y, at.z, _tracks[at]])
    var carts: Array = []
    for cart: Node3D in _carts:
        if is_instance_valid(cart) and not cart.is_queued_for_deletion():
            var at: Vector3i = cart.cell
            carts.append([at.x, at.y, at.z, maxi(0, DIRS.find(cart.heading))])
    return {"v": 1, "rails": rails, "carts": carts}


func usable(at: Vector3i) -> bool:
    return _tracks.has(at) and world.is_simulation_active(at.x, at.z)


func _supported(at: Vector3i) -> bool:
    return world.get_block(at.x, at.y, at.z) == Ids.AIR and world.collision_height(at.x, at.y - 1, at.z) >= .99


func _neighbor_count(at: Vector3i) -> int:
    var total := 0
    for offset: Vector3i in DIRS:
        total += int(_tracks.has(at + offset))
    return total


func place_rail(at: Vector3i, facing: Vector3) -> bool:
    if (at.y < 1 or at.y > 126 or _tracks.has(at) or _tracks.size() >= MAX_RAILS
            or not world.is_simulation_active(at.x, at.z) or not _supported(at) or _neighbor_count(at) > 2):
        return false
    for dir: Vector3i in DIRS:
        var other := at + dir
        if _tracks.has(other) and _neighbor_count(other) >= 2:
            return false
    _remember(at, int(absf(facing.x) > absf(facing.z)))
    _refresh_around(at)
    return true


func _remove_track(at: Vector3i, drop: bool) -> void:
    if not _tracks.erase(at):
        return
    var key := _chunk(at)
    _chunks[key].erase(at)
    if _chunks[key].is_empty():
        _chunks.erase(key)
    for cart: Node3D in _carts.duplicate():
        if is_instance_valid(cart) and cart.cell == at:
            _remove_cart(cart, drop)
    _refresh_around(at)
    if drop:
        game.drops.spawn(Vector3(at) + Vector3(.5, .25, .5), Ids.MINE_TRACK, 1)


func _refresh_around(at: Vector3i) -> void:
    _refresh_view(at)
    for dir: Vector3i in DIRS:
        if _tracks.has(at + dir):
            _refresh_view(at + dir)


func _refresh_view(at: Vector3i) -> void:
    if not usable(at):
        _hide_view(at)
        return
    var mask := 0
    for i in DIRS.size():
        if _tracks.has(at + DIRS[i]):
            mask |= 1 << i
    if mask == 0:
        mask = 10 if _tracks[at] == 1 else 5
    elif _neighbor_count(at) == 1:
        var bit := floori(log(float(mask)) / log(2.0) + .1)
        mask |= 1 << ((bit + 2) % 4)
    var view: MeshInstance3D = _views.get(at)
    if not is_instance_valid(view):
        view = MeshInstance3D.new()
        add_child(view)
        view.position = Vector3(at)
        _views[at] = view
    view.mesh = Look.track_mesh(mask)


func _hide_view(at: Vector3i) -> void:
    var view: MeshInstance3D = _views.get(at)
    if is_instance_valid(view):
        view.queue_free()
    _views.erase(at)


func _on_block(at: Vector3i, _old: int, _new: int) -> void:
    for check: Vector3i in [at, at + Vector3i.UP]:
        if _tracks.has(check) and not _supported(check):
            _remove_track(check, true)


func _on_chunk(key: Vector2i) -> void:
    for at: Vector3i in _chunks.get(key, {}).keys():
        if _supported(at):
            _refresh_view(at)
        else:
            _remove_track(at, true)
    for cart: Node3D in _carts:
        if _chunk(cart.cell) == key:
            cart.visible = usable(cart.cell)


func _on_chunk_off(key: Vector2i) -> void:
    for at: Vector3i in _chunks.get(key, {}):
        _hide_view(at)
    for cart: Node3D in _carts:
        if _chunk(cart.cell) == key:
            cart.hide()
            cart.stop_if_unloaded()


func pick_exit(at: Vector3i, preferred: Vector3, exclude: Vector3i) -> Vector3i:
    var best := Vector3i.ZERO
    var score := -INF
    for dir: Vector3i in DIRS:
        if dir != exclude and usable(at + dir):
            var fit := preferred.dot(Vector3(dir))
            if fit > score:
                score = fit
                best = dir
    return best


func _cart_at(at: Vector3i) -> bool:
    for actor: Node3D in _carts:
        if is_instance_valid(actor) and actor.cell == at and not actor.is_queued_for_deletion():
            return true
    return false


func other_cart_at(cart: Node3D, at: Vector3) -> bool:
    for actor: Node3D in _carts:
        if actor != cart and actor.visible and actor.global_position.distance_squared_to(at) < .78:
            return true
    return false


func _create_cart(at: Vector3i, direction: Vector3i) -> Node3D:
    var actor := Cart.new()
    add_child(actor)
    actor.setup(self, at, direction)
    _carts.append(actor)
    actor.visible = usable(at)
    return actor


func place_cart(at: Vector3i, facing: Vector3) -> bool:
    if not usable(at) or _carts.size() >= MAX_CARTS or _cart_at(at):
        return false
    var exit := pick_exit(at, facing, Vector3i.ZERO)
    _create_cart(at, exit if exit != Vector3i.ZERO else DIRS[1 if _tracks[at] == 1 else 0])
    return true


func cart_changed_cell(_actor: Node3D) -> void:
    pass


func _remove_cart(cart: Node3D, drop: bool) -> void:
    if is_instance_valid(cart.rider):
        cart.rider.dismount()
    _carts.erase(cart)
    if drop:
        game.drops.spawn(cart.global_position + Vector3.UP * .25, Ids.MINECART, 1)
    cart.queue_free()


func push(at: Vector3, direction: Vector3) -> void:
    if _carts.is_empty():
        return
    for cart: Node3D in _carts:
        if cart.visible and cart.global_position.distance_squared_to(at) < 1.4:
            var offset := cart.global_position - at
            if direction.dot(Vector3(offset.x, 0, offset.z)) > .015:
                cart.shove(direction)


func _find_track(origin: Vector3, dir: Vector3, reach: float) -> Vector3i:
    for step in range(1, ceili(reach * 16.0) + 1):
        var p := origin + dir * minf(reach, float(step) / 16.0)
        var cell := Vector3i(p.floor())
        if usable(cell) and p.y - float(cell.y) < .17:
            return cell
    return Vector3i.ZERO


## Dados de retorno distintos de sucesso de colocação: também tratamos falhas
## para o kit não executar a ação de outro bloco atrás do trilho.
func use(player: Node3D, id: int, target: Dictionary, crouched: bool) -> Dictionary:
    var origin: Vector3 = player.eye_position()
    var dir: Vector3 = -player.head.global_basis.z
    var reach: float = minf(5.0, float(target.get("dist", 5.0)))
    if id == Ids.MINE_TRACK:
        var ok: bool = not target.is_empty() and target.normal == Vector3i.UP and place_rail(target.pos + Vector3i.UP, dir)
        return {"handled": true, "consume": ok, "message": "" if ok else "Use uma face de piso livre, sem entroncamento."}
    if id == Ids.MINECART:
        var rail := _find_track(origin, dir, reach)
        var ok := rail.y >= 1 and place_cart(rail, dir)
        return {"handled": true, "consume": ok, "message": "" if ok else "Mire num trilho livre."}
    var front: Node3D
    var distance := INF
    for cart: Node3D in _carts:
        if not cart.visible:
            continue
        var center: Vector3 = cart.global_position + Vector3.UP * .34
        var depth := (center - origin).dot(dir)
        if depth > 0.0 and depth <= reach and depth < distance and (origin + dir * depth).distance_squared_to(center) < .30:
            front = cart
            distance = depth
    if is_instance_valid(front):
        if crouched and not is_instance_valid(front.rider):
            _remove_cart(front, true)
        elif not crouched:
            front.start_ride(player)
        return {"handled": true}
    if id == Ids.AIR and crouched:
        var at := _find_track(origin, dir, reach)
        if at.y >= 1:
            _remove_track(at, true)
            return {"handled": true}
    return {}
