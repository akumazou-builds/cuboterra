extends RefCounted
## Agulhas facetadas das Catedrais de Cristal. Malha estática puramente visual,
## presa ao intradorso do teto, sem novos voxels, luz, transparência ou colisão.

const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const GRID_PX := 32.0
const TURN := [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT]
const OCTAGON := [
    Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2), Vector2i(1, 2),
    Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2), Vector2i(-1, -2),
]
const GLACIER := [
    Color("#477094"), Color("#6c9cbc"), Color("#85b4ce"), Color("#4c8aa8"),
    Color("#526790"), Color("#a5d6de"), Color("#6f9ecc"), Color("#4f729e"),
]
const ORCHID := [
    Color("#656692"), Color("#9c83bc"), Color("#bd9cd5"), Color("#867cae"),
    Color("#645c8e"), Color("#d8bbdc"), Color("#a8a8d5"), Color("#706eaa"),
]
const COOL_TIP := Color("#b7d9e7")
const WARM_TIP := Color("#dcc6e5")

static var _material: StandardMaterial3D


## Cada site é {cell: Vector3i local; support: UP; variant: int opcional}.
## Os vértices ficam na célula de ar; o máximo de queda é 27/32 bloco.
static func build(sites: Array) -> ArrayMesh:
    var out := SurfaceTool.new()
    out.begin(Mesh.PRIMITIVE_TRIANGLES)
    var used := false
    for site: Variant in sites:
        if not site is Dictionary or not site.get("cell") is Vector3i or site.get("support") != Vector3i.UP:
            continue
        var cell: Vector3i = site.cell
        if cell.y < 0 or cell.y >= Grid.HEIGHT or cell.x < 0 or cell.x >= Grid.SIZE or cell.z < 0 or cell.z >= Grid.SIZE:
            continue
        var raw: Variant = site.get("variant", 0)
        var variant: int = raw if raw is int else 0
        var facing: Vector3i = TURN[(variant >> 1) & 3]
        var frame := Transform3D(Basis(Vector3(facing.z, 0, -facing.x), Vector3.UP, Vector3(facing)),
            Vector3(cell) + Vector3(0.5, 0.0, 0.5))
        _cluster(out, frame, variant)
        used = true
    if not used:
        return ArrayMesh.new()
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.vertex_color_use_as_albedo = true
        _material.roughness = 0.90
        _material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    out.set_material(_material)
    out.index()
    return out.commit()


static func _cluster(out: SurfaceTool, frame: Transform3D, variant: int) -> void:
    var lilac := (variant & 1) != 0
    var trim := (variant >> 3) & 3
    var sway := 1 if variant & 32 else -1
    var facets := (variant >> 6) & 7
    # As bases emergem da própria rocha. Os prismas ficam afastados no
    # encontro com o teto e abrem em direções diferentes até as pontas.
    _spike(out, frame, Vector3i(15, 32, 14), Vector3i(16 + sway * 2, 5 + trim, 16), 2,
        lilac, facets)
    _spike(out, frame, Vector3i(8, 32, 20), Vector3i(6, 13 + (trim & 1), 23), 1,
        not lilac, facets + 3)
    _spike(out, frame, Vector3i(22, 32, 13), Vector3i(25, 16 + trim, 11 + sway), 1,
        lilac, facets + 5)


static func _spike(out: SurfaceTool, frame: Transform3D, base: Vector3i, tip: Vector3i, width: int,
        lilac: bool, offset: int) -> void:
    var displacement := Vector3(tip - base)
    var shoulder := base + Vector3i((displacement * 0.27).round())
    var lip := tip + Vector3i(0, 8 if width == 2 else 5, 0)
    var a := _ring(frame, base, width + 1)
    var b := _ring(frame, shoulder, width)
    var c := _ring(frame, lip, width)
    var point := _point(frame, tip)
    var palette := ORCHID if lilac else GLACIER
    var pale := WARM_TIP if lilac else COOL_TIP
    for i in OCTAGON.size():
        var j := (i + 1) & 7
        var hue: Color = palette[(i + offset) & 7]
        # Plano longo central e terminação mais clara, sem emitir luz.
        _quad(out, a[i], a[j], b[j], b[i], hue.darkened(0.21))
        _quad(out, b[i], b[j], c[j], c[i], hue)
        _triangle(out, c[i], c[j], point, hue.lerp(pale, 0.33))


static func _ring(frame: Transform3D, point: Vector3i, radius: int) -> PackedVector3Array:
    var out := PackedVector3Array()
    for corner: Vector2i in OCTAGON:
        out.append(_point(frame, point + Vector3i(corner.x * radius, 0, corner.y * radius)))
    return out


static func _point(frame: Transform3D, pixel: Vector3i) -> Vector3:
    return frame * (Vector3(pixel) / GRID_PX - Vector3(0.5, 0.0, 0.5))


static func _quad(out: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
    _triangle(out, a, b, c, color)
    _triangle(out, a, c, d, color)


static func _triangle(out: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
    out.set_normal((c - a).cross(b - a).normalized())
    out.set_color(color)
    out.add_vertex(a)
    out.add_vertex(b)
    out.add_vertex(c)
