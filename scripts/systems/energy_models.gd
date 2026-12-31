extends Node3D
## Um lote fixo por carcaça e outro apenas para o eixo em movimento.
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Model = preload("res://scripts/living/voxel_model.gd")
const Mounts = preload("res://scripts/living/cable_mounts.gd")
static var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/energy_models.json"))
var views := {}
var moving := {}


func _ready() -> void:
    set_process(false)


func remove(cell: Vector3i) -> void:
    if not views.has(cell):
        return
    var holder: Node3D = views[cell].holder
    holder.hide()
    holder.queue_free()
    views.erase(cell)
    moving.erase(cell)
    set_process(not moving.is_empty())


func update(cell: Vector3i, role: int, value: int, mask: int, output: int, hydro_intake: int = -1) -> void:
    var signature := Vector4i(role, value, mask, hydro_intake)
    var view: Dictionary = views.get(cell, {})
    if view.get("signature") != signature:
        remove(cell)
        var holder := Node3D.new()
        add_child(holder)
        holder.position = Vector3(cell) + Vector3.ONE*.5
        view = {"holder":holder, "signature":signature, "rotor":null}
        views[cell] = view
        var parts := []
        var front := -1
        for i in 4:
            if mask & (1 << i):
                continue
            if front < 0:
                front = i
            var face: Array = art.panels[role].duplicate()
            if role == Grid.WIRE:
                if value==2:
                    face.append_array(art.breaker)
                else:
                    face.append(art.wire[value])
                for side in [-1,1]:
                    if mask & (1 << posmod(i+side,4)):
                        _mirror(face, art.horizontal, 0, side)
                    if mask & (16 if side==1 else 32):
                        _mirror(face, art.vertical, 1, side)
            elif role == Grid.BATTERY:
                face.append_array(art.gauges[value])
            elif role == Grid.LAMP:
                face.append_array(art.light[value])
            for bit: Array in face:
                var p := bit.duplicate()
                for turn in i:
                    var old: float = p[0]
                    p[0] = p[2]
                    p[2] = -old
                    var width: float = p[3]
                    p[3] = p[5]
                    p[5] = width
                parts.append(p)
        if role != Grid.WIRE and not mask & 16:
            parts.append_array(art.cap)
            if role == Grid.BATTERY:
                parts.append_array(art.terminals)
            elif role == Grid.GENERATOR:
                view.rotor = Model.create(holder, Mounts.PLAN.turbine)
                view.rotor.position.y = .5
        if role == Grid.HYDRO and front >= 0:
            # A roda acompanha a face alimentada, não a primeira face livre
            # arbitrária (quando a queda é vertical, mantém a face livre).
            if hydro_intake >= 0 and hydro_intake < 4 and not mask & (1 << hydro_intake):
                front = hydro_intake
            view.rotor = Model.create(holder, art.wheel)
            view.rotor.position = Vector3.BACK.rotated(Vector3.UP, front*PI*.5)*.67
            view.rotor.rotation.y = (front-1)*PI*.5
        if view.rotor:
            view.rotor.show()
        if not parts.is_empty():
            Model.create(holder, parts, role==Grid.LAMP and value==1).show()
    if view.rotor and output>0:
        moving[cell] = [view.rotor, role==Grid.HYDRO, output*.64]
    else:
        moving.erase(cell)
    set_process(not moving.is_empty())


static func _mirror(face: Array, pieces: Array, axis: int, sign_value: int) -> void:
    for piece: Array in pieces:
        var bit := piece.duplicate()
        bit[axis] *= sign_value
        face.append(bit)


func _process(delta: float) -> void:
    for cell: Vector3i in moving:
        var entry: Array = moving[cell]
        var rotor: Node3D = entry[0]
        rotor.rotate_object_local(Vector3.RIGHT if entry[1] else Vector3.UP, delta*entry[2])
