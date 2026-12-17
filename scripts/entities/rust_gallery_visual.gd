extends RefCounted
## Crostas das Galerias Ferruginosas. Só decoração em um lote opaco por chunk.
## Não representa bloco de minério, não grava voxels e não cria luz/colisão.

const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const WALLS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const GRID_PX := 32.0
const DEPTHS := [4, 7, 10, 14, 15]
const PATINA := [
    Color("#675044"), Color("#8a5b40"), Color("#a46b47"), Color("#514c48"), Color("#5b5148"),
]
# Placa larga com bordas rendilhadas, faixa sobreposta e duas lascas alongadas.
# As formas são sulcos contínuos e foscos, em vez de pepitas na rocha.
const MOTIF := [
    [Vector2(7, 8), Vector2(13, 8), Vector2(13, 6), Vector2(18, 6),
        Vector2(18, 9), Vector2(23, 9), Vector2(23, 13), Vector2(26, 13), Vector2(26, 20),
        Vector2(22, 20), Vector2(22, 24), Vector2(19, 24), Vector2(19, 26),
        Vector2(11, 26), Vector2(11, 23), Vector2(7, 23), Vector2(7, 18),
        Vector2(5, 18), Vector2(5, 13), Vector2(7, 13)],
    [Vector2(9, 17), Vector2(14, 16), Vector2(14, 19), Vector2(21, 20),
        Vector2(24, 23), Vector2(22, 25), Vector2(17, 24), Vector2(12, 24), Vector2(8, 21)],
    [Vector2(15, 5), Vector2(18, 5), Vector2(18, 10), Vector2(20, 11),
        Vector2(20, 19), Vector2(17, 21), Vector2(15, 18), Vector2(15, 12), Vector2(13, 10)],
    [Vector2(10, 16), Vector2(18, 14), Vector2(21, 15),
        Vector2(20, 16), Vector2(13, 18), Vector2(10, 18)],
    [Vector2(19, 19), Vector2(25, 18), Vector2(27, 20),
        Vector2(23, 21), Vector2(20, 21)],
]

static var _contours: Array[PackedVector2Array] = []
static var _triangles: Array[PackedInt32Array] = []
static var _clockwise := PackedByteArray()
static var _material: StandardMaterial3D


## cell = ar em coordenadas locais (Y absoluto); support aponta à parede.
## O relevo é menor que 0,06 bloco e permanece dentro dessa célula.
static func build(sites: Array) -> ArrayMesh:
    var out := SurfaceTool.new()
    out.begin(Mesh.PRIMITIVE_TRIANGLES)
    var added := false
    for site: Variant in sites:
        if not site is Dictionary or not site.get("cell") is Vector3i or not site.get("support") is Vector3i:
            continue
        var cell: Vector3i = site.cell
        var support: Vector3i = site.support
        if cell.x < 0 or cell.x >= Grid.SIZE or cell.y < 0 or cell.y >= Grid.HEIGHT or cell.z < 0 or cell.z >= Grid.SIZE:
            continue
        if support not in WALLS:
            continue
        var style: Variant = site.get("variant", 0)
        var variation: int = style if style is int else 0
        var face := Transform3D(Basis(Vector3(support.z, 0, -support.x), Vector3.UP, Vector3(support)),
            Vector3(cell) + Vector3(0.5, 0.0, 0.5))
        _stamp(out, face, variation)
        added = true
    if not added:
        return ArrayMesh.new()
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.vertex_color_use_as_albedo = true
        _material.roughness = 1.0
        _material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    out.set_material(_material)
    out.index()
    return out.commit()


static func _stamp(out: SurfaceTool, face: Transform3D, variant: int) -> void:
    if _triangles.is_empty():
        for outline: Array in MOTIF:
            var contour := PackedVector2Array(outline)
            _contours.append(contour)
            _triangles.append(Geometry2D.triangulate_polygon(contour))
            _clockwise.append(int(Geometry2D.is_polygon_clockwise(contour)))
    var flip := (variant & 1) != 0
    var nudge := Vector2(((variant >> 1) & 1) * 2 - 1, ((variant >> 2) & 1) * 2 - 1)
    var cold := float((variant >> 3) & 3) / 24.0
    for p in MOTIF.size():
        # As placas são próximas da parede e escalonadas em profundidade.
        var depth := float(DEPTHS[p]) / 256.0
        var tint: Color = PATINA[p]
        tint = tint.lerp(Color("#423f41"), cold)
        _plate(out, face, _contours[p], _triangles[p], depth, tint, nudge, flip, (_clockwise[p] != 0) != flip)


static func _plate(out: SurfaceTool, face: Transform3D, contour: PackedVector2Array, triangles: PackedInt32Array,
        depth: float, tint: Color, nudge: Vector2, flip: bool, reverse: bool) -> void:
    var at := PackedVector3Array()
    var laid := PackedVector3Array()
    for uv in contour:
        var q := Vector2(GRID_PX - uv.x if flip else uv.x, uv.y) + nudge
        var wall := face * Vector3(q.x / GRID_PX - 0.5, q.y / GRID_PX, 0.5)
        laid.append(wall)
        at.append(wall - face.basis.z * depth)
    var forward := -face.basis.z
    out.set_normal(forward)
    out.set_color(tint)
    for i in range(0, triangles.size(), 3):
        var a: Vector3 = at[triangles[i]]
        var b: Vector3 = at[triangles[i + 1]]
        var c: Vector3 = at[triangles[i + 2]]
        if (c - a).cross(b - a).dot(forward) < 0.0:
            var swap := b
            b = c
            c = swap
        out.add_vertex(a)
        out.add_vertex(b)
        out.add_vertex(c)
    # Só a frente e o relevo lateral. A rocha já fecha o verso da crosta.
    out.set_color(tint.darkened(0.23))
    for i in contour.size():
        var j := (i + contour.size() - 1 if reverse else i + 1) % contour.size()
        var normal := (laid[j] - at[i]).cross(laid[i] - at[i]).normalized()
        out.set_normal(normal)
        for v in [at[i], laid[i], laid[j], at[i], laid[j], at[j]]:
            out.add_vertex(v)
