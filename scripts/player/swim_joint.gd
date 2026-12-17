extends RefCounted
## Uma peça inteira fora do nado. Os dois segmentos compartilham a mesma
## faixa UV na articulação, sem repetir o desenho da manga ou da calça.
static var _cache := {}
var pivot := Node3D.new()
var upper: MeshInstance3D
var lower := MeshInstance3D.new()
var rest: Mesh
var bent: Mesh
var active := false


func _init(piece: MeshInstance3D, length: float, split: float) -> void:
    upper = piece
    rest = piece.mesh
    if not _cache.has(rest):
        _cache[rest] = [_segment(rest,0.0,split+.025),_segment(rest,split-.025,1.0)]
    bent = _cache[rest][0]
    lower.mesh = _cache[rest][1]
    lower.material_override = upper.material_override
    lower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pivot.position.y = -length*split
    piece.get_parent().add_child(pivot)
    pivot.add_child(lower)
    lower.transform = upper.transform
    lower.position.y -= pivot.position.y
    lower.hide()


static func _segment(mesh: Mesh, start: float, end: float) -> ArrayMesh:
    var arrays := mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    for i in vertices.size():
        var v := start if vertices[i].y>0 else end
        vertices[i].y = .5-v
        # Os grupos 2 e 3 são as tampas do cubo.
        if i<8 or i>=16:
            uv[i].y = (.5+31.0*v)/256.0
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uv
    var result := ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return result


func set_bend(angle: float, enabled: bool) -> void:
    if enabled != active:
        active = enabled
        upper.mesh = bent if enabled else rest
        lower.visible = enabled
    pivot.rotation.x = angle if enabled else 0.0
