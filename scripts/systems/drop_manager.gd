extends Node3D
## Cria e agrupa os itens largados no mundo.

signal picked(item_id: int, amount: int)

const Item = preload("res://scripts/systems/dropped_item.gd")

var world: Node3D = null
var player: Node3D = null
var inventory = null
var _by_chunk := {}


func connect_world(local_world: Node3D) -> void:
    world = local_world
    world.simulation_activated.connect(_set_active.bind(true))
    world.simulation_deactivated.connect(_set_active.bind(false))


func _set_active(key: Vector2i, active: bool) -> void:
    if _by_chunk.has(key):
        for item in _by_chunk[key]:
            item.visible = active
            item.set_physics_process(active)


func _forget(item) -> void:
    var key: Vector2i = item.chunk
    if _by_chunk.has(key):
        _by_chunk[key].erase(item)
        if _by_chunk[key].is_empty():
            _by_chunk.erase(key)


func track(item, key: Vector2i) -> void:
    _forget(item)
    item.chunk = key
    if not _by_chunk.has(key):
        _by_chunk[key] = {}
    _by_chunk[key][item] = true
    _refresh_activity(item)


func spawn(pos: Vector3, id: int, n: int, dur: int = -1, vel: Vector3 = Vector3.ZERO, protection: int = 0, art := "", sharpness := 0, feather_falling := 0, runes := {}) -> void:
    if n <= 0 or world == null:
        return
    if get_child_count() > 200:
        get_child(0).queue_free()
    var v: Vector3 = vel
    if v == Vector3.ZERO:
        v = Vector3(randf_range(-1.5, 1.5), randf_range(2.5, 4.0), randf_range(-1.5, 1.5))
    var it = Item.new()
    add_child(it)
    it.setup(self, world, player, inventory, id, n, dur, pos, v, protection, art, sharpness, feather_falling, runes)
    it.tree_exiting.connect(_forget.bind(it))
    track(it, Vector2i(floori(pos.x) >> 4, floori(pos.z) >> 4))


func _refresh_activity(item: Node3D) -> void:
    var active: bool = world.is_simulation_active(floori(item.position.x), floori(item.position.z))
    item.visible = active
    item.set_physics_process(active)
