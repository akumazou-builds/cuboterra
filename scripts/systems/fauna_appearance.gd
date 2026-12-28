extends RefCounted
## Composição por articulação, feita somente na construção/troca do modelo.
## As dimensões, posições, UV e cores formam a chave. Nada depende do mundo.
const Geometry = preload("res://scripts/voxel/voxel_geometry.gd")
const CACHE_LIMIT := 384
static var _meshes := {}
static var _solid: StandardMaterial3D
var groups := {}


func add(pivot: Node3D, size: Vector3, pos: Vector3, color: Color, tile: int, web_tint := false) -> void:
    if not groups.has(pivot):
        groups[pivot] = [[], []]
    groups[pivot][int(tile >= 0)].append([size, pos, color if tile < 0 else Color.WHITE, tile, web_tint])


func assemble(atlas: Material, pivot_offset: Node3D = null, solid: Material = null) -> void:
    if not _solid:
        _solid = StandardMaterial3D.new()
        _solid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _solid.vertex_color_use_as_albedo = true
        _solid.vertex_color_is_srgb = true
    for pivot: Node3D in groups:
        for mode in range(2):
            var boxes: Array = groups[pivot][mode]
            if boxes.is_empty():
                continue
            if not _meshes.has(boxes):
                if _meshes.size() >= CACHE_LIMIT:
                    _meshes.erase(_meshes.keys().front())
                _meshes[boxes] = _build(boxes, mode == 1)
            var part := MeshInstance3D.new()
            part.mesh = _meshes[boxes]
            part.material_override = atlas if mode == 1 else (solid if solid else _solid)
            part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            if pivot == pivot_offset:
                part.position = -pivot.position
            pivot.add_child(part)
    groups.clear()


static func _build(boxes: Array, textured: bool) -> ArrayMesh:
    var verts := PackedVector3Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    for box: Array in boxes:
        var size: Vector3 = box[0]
        var pos: Vector3 = box[1]
        var color: Color = box[2]
        var rect: Rect2 = Geometry.tile_rect(box[3]) if textured else Rect2()
        for f in range(6):
            var base := verts.size()
            var shade: float = Geometry.FACE_SHADE[f]
            var tint := Color(1, 0, shade, 0) if textured else color.darkened((1.0 - shade) * 0.46)
            if box[4]:
                # Mesma iluminação por face de actors.js, girada 180° em Y.
                var tone: float = .8+.15*Geometry.FACE_DY[f]-.09*Geometry.FACE_DX[f]
                tint = (color.srgb_to_linear()*tone).linear_to_srgb()
                tint.a = 1.
            for k in range(4):
                var corner: Vector3 = Geometry.FACE_VERTS[f][k]
                verts.append(pos + (corner - Vector3.ONE * 0.5) * size)
                uvs.append(rect.position + Geometry.FACE_UVS[f][k] * rect.size)
                colors.append(tint)
            indices.append_array(PackedInt32Array([base,base+1,base+2,base,base+2,base+3]))
    return Geometry._finish(verts, uvs, colors, indices)


## 45% de cada pai, 10% de outra pelagem quando houver alternativa.
static func inherit_coat(first: int, second: int, count: int, roll: int, pick: int) -> int:
    if count <= 1:
        return 0
    if roll < 45:
        return first
    if roll < 90:
        return second
    var choices := count - (1 if first == second else 2)
    if choices < 1:
        return first
    var result := posmod(pick, choices)
    if result >= mini(first, second):
        result += 1
    if first != second and result >= maxi(first, second):
        result += 1
    return result
