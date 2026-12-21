extends RefCounted
## Ardelume usa um piso natural das Fornalhas. Nada é escrito nem criado
## na caverna; a frente de calor é uma mecânica visual do encontro.
const Ground = preload("res://scripts/voxel/arena_ground.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const PAD_RADIUS := 3
const PAD_OFFSET := 7
const HEADROOM := Ground.HEADROOM
const FLOOR_DROP := 13
const FAN_RANGE := 5.65
const FAN_HALF_ANGLE := 0.44 # radianos
# Prefira a extremidade da galeria oeste. Os outros flancos são alternativas
# determinísticas quando a área à frente está quebrada, alagada ou irregular.
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


## Só consulta voxels de chunks em simulação. fan_origin usa o mesmo pé
## do chefe, fan_axis é unitário e horizontal; fan_half_angle em radianos.
## O quadrado inteiro tem chão seco e folga, incluindo o setor e seus escapes.
static func resolve(world: Node, furnace_plan: Dictionary) -> Dictionary:
    if world == null or not furnace_plan.get("center") is Vector3i:
        return {}
    var hall: Vector3i = furnace_plan.center
    if int(furnace_plan.get("radius", 0)) < 11 or hall.y < 6 or hall.y > Chunk.HEIGHT - HEADROOM - 2:
        return {}
    var xz := Vector2i(hall.x, hall.z)
    var bottom := maxi(3, hall.y - FLOOR_DROP - 1)
    var extent := Vector2i(PAD_RADIUS, PAD_RADIUS)
    for axis: Vector2i in DIRECTIONS:
        var side := Vector2i(-axis.y, axis.x)
        var pad := xz + axis * PAD_OFFSET
        var low := pad - extent
        var high := pad + extent
        var entrance := pad + axis * (PAD_RADIUS + 1) + side * 2
        var escape := pad + axis * (PAD_RADIUS + 1) - side * 2
        var watch_low := low.min(entrance).min(escape)
        var watch_high := high.max(entrance).max(escape)
        if not Ground.chunks_active(world, watch_low, watch_high):
            return {}
        var y := Ground.floor_y(world, pad, hall.y, bottom)
        if y < 4 or not Ground.flat(world, low, high, y):
            continue
        var approach_y := Ground.step_out(world, entrance, y)
        var escape_y := Ground.step_out(world, escape, y)
        if approach_y < 0 or escape_y < 0:
            continue

        var boss := Ground.feet(pad - axis * PAD_RADIUS, y)
        var attack_positions: Array[Vector3] = [
            Ground.feet(pad - axis * 2 + side * 2, y),
            Ground.feet(pad - axis * 2 - side * 2, y),
        ]
        var approach := Ground.feet(entrance, approach_y)
        var exit_positions: Array[Vector3] = [approach, Ground.feet(escape, escape_y)]
        var size := float(PAD_RADIUS * 2 + 1)
        var watch_top := maxi(hall.y, y + HEADROOM - 1)
        return {
            "pedestal": Ground.feet(pad + axis * PAD_RADIUS + side * 2, y),
            "boss": boss,
            "approach": approach,
            "bounds": AABB(Vector3(low.x, y - 0.25, low.y), Vector3(size, 4, size)),
            "watch": Ground.watch_box(watch_low, watch_high, bottom, watch_top),
            "fan_origin": boss,
            "fan_axis": Vector3(axis.x, 0, axis.y),
            "fan_range": FAN_RANGE,
            "fan_half_angle": FAN_HALF_ANGLE,
            "half_angle": FAN_HALF_ANGLE,
            "attack_positions": attack_positions,
            "exit_positions": exit_positions,
        }
    return {}
