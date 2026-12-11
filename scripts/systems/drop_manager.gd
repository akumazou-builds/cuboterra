extends Node3D
## Cria e agrupa os itens largados no mundo.

signal picked(item_id: int, amount: int)

const Item = preload("res://scripts/systems/dropped_item.gd")

var world: Node3D = null
var player: Node3D = null
var inventory = null
var _activity_timer: float = 0.0


func spawn(pos: Vector3, id: int, n: int, dur: int = -1, vel: Vector3 = Vector3.ZERO, protection: int = 0) -> void:
    if n <= 0 or world == null:
        return
    if get_child_count() > 200:
        get_child(0).queue_free()
    var v: Vector3 = vel
    if v == Vector3.ZERO:
        v = Vector3(randf_range(-1.5, 1.5), randf_range(2.5, 4.0), randf_range(-1.5, 1.5))
    var it = Item.new()
    add_child(it)
    it.setup(self, world, player, inventory, id, n, dur, pos, v, protection)
    _refresh_activity(it)

    

func _process(delta: float) -> void:
    _activity_timer -= delta
    if world == null or _activity_timer > 0.0:
        return
    _activity_timer = 0.2
    for item in get_children():
        _refresh_activity(item)


func _refresh_activity(item: Node3D) -> void:
    var active: bool = world.is_simulation_active(floori(item.position.x), floori(item.position.z))
    item.visible = active
    item.set_physics_process(active)
