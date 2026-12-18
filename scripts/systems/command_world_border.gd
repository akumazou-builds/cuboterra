extends RefCounted
## Persisted square border for the normal solo player's movement only.

const SAVE_KEY := "command_world_border_v1"
const DEFAULT_DIAMETER := 60000000.0
const MAX_CENTER := 29999984.0
const MIN_DIAMETER := 1.0

var active := false
var diameter := DEFAULT_DIAMETER
var center := Vector2.ZERO
var _min_x := 0.0
var _max_x := 0.0
var _min_z := 0.0
var _max_z := 0.0


func set_diameter(value: float) -> bool:
    if not is_finite(value) or value < MIN_DIAMETER or value > DEFAULT_DIAMETER:
        return false
    diameter = value
    _activate()
    return true


func set_center(value: Vector2) -> bool:
    if not value.is_finite() or absf(value.x) > MAX_CENTER or absf(value.y) > MAX_CENTER:
        return false
    center = value
    _activate()
    return true


func _activate() -> void:
    var half := diameter * 0.5
    _min_x = center.x - half
    _max_x = center.x + half
    _min_z = center.y - half
    _max_z = center.y + half
    active = true


func restrict_step(from: Vector3, to: Vector3) -> Vector3:
    # When an edit or a teleport puts the player outside, allow gradual
    # return; never snap their body through terrain or lock them out.
    return Vector3(
        clampf(to.x, minf(from.x, _min_x), maxf(from.x, _max_x)),
        to.y,
        clampf(to.z, minf(from.z, _min_z), maxf(from.z, _max_z)))


func save_state() -> Dictionary:
    return {"diameter": diameter, "center": [center.x, center.y]}


func restore(data: Variant) -> void:
    if not data is Dictionary:
        return
    var size: Variant = data.get("diameter")
    var point: Variant = data.get("center")
    if typeof(size) not in [TYPE_INT, TYPE_FLOAT] or not point is Array or point.size() != 2:
        return
    if typeof(point[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(point[1]) not in [TYPE_INT, TYPE_FLOAT]:
        return
    var x := float(point[0])
    var z := float(point[1])
    var width := float(size)
    if not is_finite(width) or width < MIN_DIAMETER or width > DEFAULT_DIAMETER:
        return
    if not is_finite(x) or not is_finite(z) or absf(x) > MAX_CENTER or absf(z) > MAX_CENTER:
        return
    diameter = width
    center = Vector2(x, z)
    _activate()
