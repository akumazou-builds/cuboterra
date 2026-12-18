extends RefCounted
## A mesma forquilha de cobre e os mesmos frascos na mão e no vaso já salvo.
## A coordenada y=0 é a base. A peça do mundo não duplica a cerâmica do terreno.

const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const FACTOR := 0.53
const HAND_Y := 0.353
const POT_TILE := 252

# Amostras opacas do ícone original da bancada em sua grade de 16 × 16.
const BLACKENED := Vector2i(7, 11)
const COPPER := Vector2i(8, 6)
const WOOD := Vector2i(7, 6)
const GLASS := Vector2i(4, 6)
const SHINE := Vector2i(5, 6)

static var _fixture_meshes: Dictionary[bool, ArrayMesh] = {}


static func item_mesh() -> ArrayMesh:
    return _build(true, 1.0)


static func fixture_mesh(sky_exposed: bool) -> ArrayMesh:
    if not _fixture_meshes.has(sky_exposed):
        _fixture_meshes[sky_exposed] = _build(false, 1.0 if sky_exposed else 0.0)
    return _fixture_meshes[sky_exposed]


static func _build(mini: bool, sky: float) -> ArrayMesh:
    var boxes: Array = [
        [Vector3(.492,.086,.490), Vector3(0,.060,0), BLACKENED],
        [Vector3(.472,.044,.467), Vector3(0,.119,0), COPPER],
        [Vector3(.117,.515,.108), Vector3(0,.391,.186), WOOD],
        [Vector3(.086,.515,.064), Vector3(0,.392,.122), COPPER],
        [Vector3(.486,.059,.092), Vector3(0,.622,.158), WOOD],
    ]
    for side in [-1, 1]:
        # Vasos e travessa ficam dentro da caixa escolhida pela mira do POT.
        var x: float = side * .173
        boxes.append([Vector3(.062,.067,.259), Vector3(x,.624,.059), COPPER])
        boxes.append([Vector3(.103,.058,.096), Vector3(x,.574,-.050), WOOD])
        boxes.append([Vector3(.139,.163,.134), Vector3(x,.475,-.065), GLASS])
        boxes.append([Vector3(.047,.090,.015), Vector3(x-.017,.487,-.137), SHINE])
    if mini:
        boxes.append([Vector3(.40,.37,.40), Vector3(0,.185,0), null])
        boxes.append([Vector3(.50,.12,.50), Vector3(0,.4295,0), null])
    var verts := PackedVector3Array()
    var uvs := PackedVector2Array()
    var colors := PackedColorArray()
    var idx := PackedInt32Array()
    var palette := _tile_rect(Atlas.BREWING_STAND)
    var ceramic := _tile_rect(POT_TILE)
    var cube := BoxMesh.new()
    cube.size = Vector3.ONE
    var cube_arrays := cube.get_mesh_arrays()
    var points: PackedVector3Array = cube_arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = cube_arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = cube_arrays[Mesh.ARRAY_INDEX]
    for part: Array in boxes:
        var size: Vector3 = part[0]
        var center: Vector3 = part[1]
        var base := verts.size()
        var swatch := Vector2.ZERO
        if part[2] != null:
            swatch = palette.position + (Vector2(part[2]) + Vector2(.5,.5)) * palette.size / 16.0
        for i in points.size():
            var point := points[i] * size + center
            var normal := normals[i]
            verts.append((point - Vector3.UP * HAND_Y) * FACTOR if mini else point)
            uvs.append(swatch if part[2] != null else ceramic.position + _ceramic_uv(points[i] + Vector3.ONE * .5, normal) * ceramic.size)
            var shade := .78 if absf(normal.x) > .5 else (.88 if absf(normal.z) > .5 else (1.0 if normal.y > .5 else .55))
            colors.append(Color(sky, .35 if mini else 0.0, shade, 0))
        for i in order:
            idx.append(base + i)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = idx
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh


static func _tile_rect(tile: int) -> Rect2:
    var x := float((tile & 15) * Atlas.TILE_SIZE) + .5
    var y := float((tile >> 4) * Atlas.TILE_SIZE) + .5
    return Rect2(x / Atlas.ATLAS_SIZE, y / (Atlas.ATLAS_SIZE * 2.0),
        (Atlas.TILE_SIZE - 1.0) / Atlas.ATLAS_SIZE, (Atlas.TILE_SIZE - 1.0) / (Atlas.ATLAS_SIZE * 2.0))


static func _ceramic_uv(unit: Vector3, normal: Vector3) -> Vector2:
    if absf(normal.x) > .5:
        return Vector2(1.0 - unit.z if normal.x > 0.0 else unit.z, 1.0 - unit.y)
    if absf(normal.y) > .5:
        return Vector2(unit.x, unit.z if normal.y > 0.0 else 1.0 - unit.z)
    return Vector2(unit.x if normal.z > 0.0 else 1.0 - unit.x, 1.0 - unit.y)
