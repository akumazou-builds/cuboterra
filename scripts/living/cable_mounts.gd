extends RefCounted
## O módulo pertence à rede. A camada de desenho conserva a alvenaria
## por baixo dos fios. Nunca alteramos os blocos da simulação no worker.
const Ids = preload("res://scripts/core/ids.gd")
const REGION := Vector2i(4,2)
static var PLAN: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/lighthouse.json"))
static var walls := _walls()


static func _walls() -> Dictionary:
    var result := {}
    for row: Array in PLAN.wires:
        result[Vector3i(row[0],row[1],row[2])] = int(row[3])
    return result


static func apply_surface(padded: PackedByteArray) -> void:
    for p: Vector3i in walls:
        var i := (p.y+1)*324+((p.z&15)+1)*18+(p.x&15)+1
        if padded[i]==Ids.ENERGY_MODULE:
            padded[i] = walls[p]
