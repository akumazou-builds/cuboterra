extends RefCounted
## Lotes opacos 2 × 2. A geometria individual volta imediatamente se uma
## coluna mudar. Os oclusores e objetos transparentes seguem independentes.

const Job = preload("res://scripts/voxel/distant_surface_job.gd")
const OFFSETS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]
var dirty := {}
var active := {}


class Part:
    var node: MeshInstance3D
    var origin: Vector3
    var data: Array

    func _init(instance: MeshInstance3D, offset: Vector3, arrays: Array):
        node = instance
        origin = offset
        data = arrays


func invalidate(key: Vector2i) -> void:
    var cell := Vector2i(key.x & ~1, key.y & ~1)
    dirty[cell] = true
    if not active.has(cell):
        return
    var batch: Dictionary = active[cell]
    for original in batch.members:
        original.layers = 1
    batch.node.hide()
    batch.node.queue_free()
    active.erase(cell)


# Não ler superfícies da GPU. O gerador fornece os vetores locais e, nas
# páginas do horizonte, todos os índices seguem a mesma tabela de quadriláteros.
static func combine(parts: Array, origin: Vector3, regular: bool) -> Array:
    var positions := PackedVector3Array()
    var colors := PackedColorArray()
    var uv := PackedVector2Array()
    var indices := PackedInt32Array()
    for part: Part in parts:
        var base := positions.size()
        var data := part.data
        positions.append_array(Transform3D(Basis.IDENTITY,part.origin-origin) * data[0])
        uv.append_array(data[1])
        colors.append_array(data[2])
        if not regular:
            var source: PackedInt32Array = data[3]
            var start := indices.size()
            indices.resize(start+source.size())
            for i in source.size():
                indices[start+i] = source[i]+base
    if regular:
        indices = Job._batch_indices(positions.size()>>2)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = positions
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    return arrays


func flush(parent: Node3D, collect: Callable, material: Material, size: int) -> void:
    if dirty.is_empty():
        return
    var end := Time.get_ticks_usec()+500
    for cell: Vector2i in dirty.keys():
        dirty.erase(cell)
        var parts := []
        for offset: Vector2i in OFFSETS:
            collect.call(cell+offset,parts)
        if parts.size() >= 2:
            var origin := Vector3(cell.x*size,0,cell.y*size)
            var mesh := ArrayMesh.new()
            mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,combine(parts,origin,size==256))
            mesh.surface_set_material(0,material)
            var node := MeshInstance3D.new()
            node.position = origin
            node.mesh = mesh
            node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            parent.add_child(node)
            var members := []
            for part: Part in parts:
                part.node.layers = 0
                members.append(part.node)
            active[cell] = {"node":node,"members":members}
        if Time.get_ticks_usec() >= end:
            break
