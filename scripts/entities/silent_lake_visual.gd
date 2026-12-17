extends RefCounted
## Juncos curtos e duas pedras foscas na margem seca. Gera um lote estático por chunk.

const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const PIXELS := 32.0
const ROCK_RING := [
    Vector2i(-2, -1), Vector2i(-1, -2), Vector2i(1, -2), Vector2i(2, -1),
    Vector2i(2, 1), Vector2i(1, 2), Vector2i(-1, 2), Vector2i(-2, 1),
]
const REED_RING := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
const STONE := [Color("#263a3b"), Color("#34494a"), Color("#414e4d"), Color("#4e5e5b")]
const REED := [Color("#2d5955"), Color("#3a6f66"), Color("#487970")]
const SEED := [Color("#5d5945"), Color("#737555"), Color("#555c49")]

static var _material: StandardMaterial3D


## cell = bloco de ar seco local (Y é a altura do piso, em coordenadas do mundo).
## Não ocupa células vizinhas nem requer saber para que lado está a água.
static func build(marks: Array) -> ArrayMesh:
    var out := SurfaceTool.new()
    out.begin(Mesh.PRIMITIVE_TRIANGLES)
    var used := false
    for raw: Variant in marks:
        if not raw is Dictionary or not raw.get("cell") is Vector3i:
            continue
        var at: Vector3i = raw.cell
        if at.y < 0 or at.y >= Grid.HEIGHT or at.x < 0 or at.x >= Grid.SIZE or at.z < 0 or at.z >= Grid.SIZE:
            continue
        var style: Variant = raw.get("variant", 0)
        var variant: int = style if style is int else 0
        _cluster(out, at, variant)
        used = true
    if not used:
        return ArrayMesh.new()
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.resource_name = "Lagos do Silêncio | margem"
        _material.vertex_color_use_as_albedo = true
        _material.vertex_color_is_srgb = true
        _material.roughness = 1.0
        _material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    out.set_material(_material)
    out.index()
    return out.commit()


static func _cluster(out: SurfaceTool, at: Vector3i, variant: int) -> void:
    var yaw := float(variant & 3) * PI * 0.5
    var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(at) + Vector3(0.5, 0.0, 0.5))
    var nudge := (variant >> 4) & 1
    var shade := (variant >> 5) & 3
    var lift := (variant >> 2) & 3

    # Duas pedras baixas sem brilho; a borda do topo irregular não imita minério.
    _rock(out, frame, Vector3i(11, 0, 11 + nudge), 4 + (lift & 1), 2, shade)
    _rock(out, frame, Vector3i(22 + nudge, 0, 13), 3 + (shade & 1), 1, shade + 2)

    # Faixa dispersa, e não um muro vegetal: os caules terminam abaixo de 0,60 bloco.
    _reed(out, frame, Vector3i(9 + nudge, 0, 18), Vector3i(-3, 16 + (lift & 1), 3), shade)
    _reed(out, frame, Vector3i(15, 0, 22 + nudge), Vector3i(1, 19, 2 - nudge), shade + 1)
    _reed(out, frame, Vector3i(23, 0, 20 - nudge), Vector3i(3, 14 + lift, 0), shade + 2)
    _leaf(out, frame, Vector3i(11, 5, 19), Vector3i(6, 10 + nudge, 24), shade)
    _leaf(out, frame, Vector3i(18, 4, 20), Vector3i(21, 9 + nudge, 26), shade + 1)


static func _rock(out: SurfaceTool, frame: Transform3D, base: Vector3i, rise: int, r: int, variant: int) -> void:
    var low := _ring(frame, base, ROCK_RING, r + 1)
    var heel := _ring(frame, base + Vector3i(0, 1, 0), ROCK_RING, r + 1)
    var shoulders := PackedVector3Array()
    for i in ROCK_RING.size():
        var corner: Vector2i = ROCK_RING[i]
        var variance := (variant + i * 3) & 1
        shoulders.append(_voxel(frame, base + Vector3i(corner.x * r + 1, rise - variance, corner.y * r - 1)))
    var cap := _voxel(frame, base + Vector3i(1, rise, -1))
    for i in ROCK_RING.size():
        var j := (i + 1) & 7
        var tint: Color = STONE[(i + variant) & 3]
        _quad(out, low[i], low[j], heel[j], heel[i], tint.darkened(0.18))
        _quad(out, heel[i], heel[j], shoulders[j], shoulders[i], tint)
        _triangle(out, shoulders[i], shoulders[j], cap, tint.lerp(STONE[3], 0.44))


static func _reed(out: SurfaceTool, frame: Transform3D, base: Vector3i, tilt: Vector3i, variant: int) -> void:
    var stem: Color = REED[posmod(variant, REED.size())]
    var head: Color = SEED[posmod(variant, SEED.size())]
    var foot := _ring(frame, base, REED_RING, 1)
    var elbow := _ring(frame, base + Vector3i(tilt.x >> 1, tilt.y >> 1, tilt.z >> 1), REED_RING, 1)
    var neck := _ring(frame, base + tilt - Vector3i(0, 4, 0), REED_RING, 1)
    var top := _ring(frame, base + tilt, REED_RING, 1)
    for i in REED_RING.size():
        var j := (i + 1) & 3
        var side := stem.darkened(0.21) if i < 2 else stem
        _quad(out, foot[i], foot[j], elbow[j], elbow[i], side.darkened(0.14))
        _quad(out, elbow[i], elbow[j], neck[j], neck[i], side)
        _quad(out, neck[i], neck[j], top[j], top[i], head.darkened(0.18) if i < 2 else head)
    _quad(out, top[0], top[1], top[2], top[3], head.lightened(0.17))


static func _leaf(out: SurfaceTool, frame: Transform3D, base: Vector3i, end: Vector3i, hue: int) -> void:
    var a := _voxel(frame, base)
    var b := _voxel(frame, base + Vector3i(1, 0, 2))
    var c := _voxel(frame, end + Vector3i(0, 0, 1))
    var d := _voxel(frame, end)
    var color: Color = REED[posmod(hue, REED.size())]
    _quad(out, a, b, c, d, color.lightened(0.12))
    _quad(out, d, c, b, a, color.darkened(0.14))


static func _ring(frame: Transform3D, at: Vector3i, contour: Array, r: int) -> PackedVector3Array:
    var ring := PackedVector3Array()
    for p: Vector2i in contour:
        ring.append(_voxel(frame, at + Vector3i(p.x * r, 0, p.y * r)))
    return ring


static func _voxel(frame: Transform3D, at: Vector3i) -> Vector3:
    return frame * (Vector3(at) / PIXELS - Vector3(0.5, 0.0, 0.5))


static func _quad(out: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
    _triangle(out, a, b, c, tint)
    _triangle(out, a, c, d, tint)


static func _triangle(out: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
    out.set_color(tint)
    out.set_normal((c - a).cross(b - a).normalized())
    out.add_vertex(a)
    out.add_vertex(b)
    out.add_vertex(c)
