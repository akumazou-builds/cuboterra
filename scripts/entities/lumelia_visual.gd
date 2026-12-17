extends RefCounted
## Jardins de Lumélia: damasco, jade e orvalho claro em sólidos voxel.
## Cada prop é uma malha estática de uma célula, sem nós ou efeitos associados.

const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const KIND_COUNT := 3
const GRID := 32.0
const APRICOT := Color("#d88967")
const APRICOT_LIT := Color("#edac86")
const APRICOT_SHADE := Color("#9b5a55")
const STEM := Color("#73816e")
const STEM_LIT := Color("#9ca086")
const MOSS := Color("#3f645d")
const JADE := Color("#527e70")
const TEAL := Color("#569f91")
const TEAL_LIT := Color("#81bbac")
const DEW := Color("#c2dfcf")
const IVORY := Color("#eee2c3")
const PINK := Color("#d9b6af")
const BUTTER := Color("#efcb87")
const PETAL_DIR := [
    Vector2i(1, 0), Vector2i(1, 1), Vector2i(-1, 1),
    Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(1, -1),
]
static var _mesh_cache: Array[ArrayMesh] = [null, null, null]
static var _proto_arrays: Array[Array] = [[], [], []]
static var _paint: StandardMaterial3D


## 0 cogumelos damasco, 1 pétalas claras, 2 folha turquesa recortada.
## X/Z relativo ao centro da célula; Y=0 no chão. Outros tipos não existem.
static func mesh(kind: int) -> ArrayMesh:
    if kind < 0 or kind >= KIND_COUNT:
        return null
    if _mesh_cache[kind] != null:
        return _mesh_cache[kind]
    if _paint == null:
        _paint = StandardMaterial3D.new()
        _paint.resource_name = "Jardins de Lumélia | pigmentos foscos"
        _paint.vertex_color_use_as_albedo = true
        _paint.vertex_color_is_srgb = true
        _paint.roughness = 0.96
        _paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(_paint)
    match kind:
        0:
            _mushroom(s, Vector2i(-4, -2), 19, 6)
            _mushroom(s, Vector2i(5, 4), 11, 4)
            _blade(s, Vector3i(-7, 1, 2), Vector3i(-8, 4, 4), Vector3i(-10, 7, 4), 2, MOSS)
            _blade(s, Vector3i(-1, 0, 4), Vector3i(-2, 4, 6), Vector3i(-1, 8, 9), 2, JADE)
        1:
            _flower(s, Vector3i(-3, 0, -1), Vector3i(-1, 13, -1), true)
            _flower(s, Vector3i(6, 0, 3), Vector3i(6, 8, 4), false)
            _blade(s, Vector3i(-3, 2, -1), Vector3i(-5, 6, -4), Vector3i(-8, 8, -7), 2, JADE)
            _blade(s, Vector3i(1, 0, 4), Vector3i(0, 4, 7), Vector3i(-2, 7, 10), 2, MOSS)
        2:
            _blade(s, Vector3i(-1, 0, 1), Vector3i(-5, 10, 0), Vector3i(-11, 15, -4), 3, TEAL)
            _blade(s, Vector3i(0, 0, -1), Vector3i(3, 13, -4), Vector3i(7, 23, -8), 3, JADE)
            _blade(s, Vector3i(1, 0, 0), Vector3i(4, 7, 4), Vector3i(9, 13, 8), 2, TEAL_LIT)
            _blade(s, Vector3i(1, 0, 1), Vector3i(-1, 7, 6), Vector3i(-4, 12, 10), 2, TEAL)
            _blade(s, Vector3i(-1, 0, -1), Vector3i(-3, 7, -4), Vector3i(-4, 9, -10), 2, MOSS)
            _box(s, Vector3i(-5, 11, 0), Vector3i(1, 2, 1), DEW)
            _box(s, Vector3i(3, 14, -4), Vector3i(1, 2, 1), DEW)
    s.index()
    _mesh_cache[kind] = s.commit()
    _proto_arrays[kind] = _mesh_cache[kind].surface_get_arrays(0)
    return _mesh_cache[kind]


## Um lote opaco por chunk, não um nó por prop. Cópia direta dos canais de
## três protótipos cacheados, sem weld global ou reconstrução da forma.
static func build(marks: Array) -> ArrayMesh:
    var offsets := PackedVector3Array()
    var kinds := PackedByteArray()
    var n := 0
    var num_indices := 0
    for raw: Variant in marks:
        if not raw is Dictionary or not raw.get("cell") is Vector3i or not raw.get("kind") is int:
            continue
        var cell: Vector3i = raw.cell
        var kind: int = raw.kind
        if kind < 0 or kind >= KIND_COUNT or cell.x < 0 or cell.x >= Chunk.SIZE or cell.z < 0 or cell.z >= Chunk.SIZE \
                or cell.y < 0 or cell.y >= Chunk.HEIGHT:
            continue
        mesh(kind)
        var cache := _proto_arrays[kind]
        n += cache[Mesh.ARRAY_VERTEX].size()
        num_indices += cache[Mesh.ARRAY_INDEX].size()
        offsets.append(Vector3(cell) + Vector3(0.5, 0.0, 0.5))
        kinds.append(kind)
    var result := ArrayMesh.new()
    if n == 0:
        return result
    var points := PackedVector3Array()
    var normals := PackedVector3Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    points.resize(n)
    normals.resize(n)
    colors.resize(n)
    indices.resize(num_indices)
    var at_v := 0
    var at_i := 0
    for i in kinds.size():
        var cache := _proto_arrays[kinds[i]]
        var src: PackedVector3Array = cache[Mesh.ARRAY_VERTEX]
        var src_normals: PackedVector3Array = cache[Mesh.ARRAY_NORMAL]
        var src_colors: PackedColorArray = cache[Mesh.ARRAY_COLOR]
        var src_indices: PackedInt32Array = cache[Mesh.ARRAY_INDEX]
        var offset := offsets[i]
        for j in src.size():
            points[at_v + j] = src[j] + offset
            normals[at_v + j] = src_normals[j]
            colors[at_v + j] = src_colors[j]
        for j in src_indices.size():
            indices[at_i + j] = at_v + src_indices[j]
        at_v += src.size()
        at_i += src_indices.size()
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = points
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    result.surface_set_material(0, _paint)
    return result


static func _mushroom(s: SurfaceTool, center: Vector2i, height: int, radius: int) -> void:
    var a := Vector3i(center.x, 0, center.y)
    var b := a + Vector3i(-1, height - 5, 1)
    var c := a + Vector3i(0, height, 1)
    _stalk(s, a, b, c, 2 if radius > 4 else 1)
    # Leque do chapéu inclina sobre o talo. A borda pêssego curta
    # e a parte inferior canela leem como cogumelo, não um ovo.
    var underside := _ring(c, radius - 2, 1)
    var rim := _ring(c + Vector3i(0, 2, 0), radius, 2)
    var shoulder := _ring(c + Vector3i(0, 5, 0), radius - 1, 2 if radius > 4 else 1)
    var roof := _ring(c + Vector3i(1, 7, -1), 3 if radius > 4 else 2, 1)
    var high := Vector3(c + Vector3i(1, 7, -1)) / GRID
    for i in 8:
        var j := (i + 1) & 7
        var light := APRICOT if i < 4 else APRICOT_LIT
        _quad(s, underside[i], underside[j], rim[j], rim[i], APRICOT_SHADE)
        _quad(s, rim[i], rim[j], shoulder[j], shoulder[i], light)
        _quad(s, shoulder[i], shoulder[j], roof[j], roof[i], light.lerp(APRICOT_LIT, 0.49))
        _tri(s, roof[i], roof[j], high, APRICOT_LIT)
    # Gotículas de cor, unidas ao chapéu. Nenhum emissor/material especial.
    _box(s, c + Vector3i(1, 7, -2), Vector3i(2, 1, 2), DEW)
    if radius > 4:
        _box(s, c + Vector3i(-2, 6, 0), Vector3i(2, 1, 1), IVORY)
        _box(s, c + Vector3i(3, 6, 1), Vector3i(1, 1, 2), TEAL_LIT)


static func _flower(s: SurfaceTool, base: Vector3i, crown: Vector3i, tall: bool) -> void:
    var knee := Vector3i(base.x, crown.y - 3, base.z)
    _stalk(s, base, knee, crown, 2 if tall else 1)
    for i in PETAL_DIR.size():
        var axis: Vector2i = PETAL_DIR[i]
        var tangent := Vector3i(axis.y, 0, -axis.x)
        var heading := Vector3i(axis.x, 0, axis.y)
        var reach := 4 if tall and i % 3 == 0 else (3 if tall else 2)
        # Pétalas pétreas recortadas em leque, sem transparência no verso.
        var center := crown + heading + Vector3i.UP
        var tip := crown + heading * reach + Vector3i.UP * (2 + (i & 1))
        _facet(s, center - tangent, center + tangent, tip + tangent, tip - tangent,
            IVORY if (i & 1) == 0 else PINK)
    _box(s, crown, Vector3i(3, 2, 3) if tall else Vector3i(2, 2, 2), BUTTER)
    _box(s, crown + Vector3i(-1, 2, -1), Vector3i(1, 1, 1), DEW)


static func _stalk(s: SurfaceTool, a: Vector3i, b: Vector3i, c: Vector3i, radius: int) -> void:
    for i in 4:
        var j := (i + 1) & 3
        var local := [Vector3i(-radius, 0, -radius), Vector3i(radius, 0, -radius),
            Vector3i(radius, 0, radius), Vector3i(-radius, 0, radius)]
        var v: Vector3i = local[i]
        var w: Vector3i = local[j]
        var tint := STEM if i < 2 else STEM_LIT
        _facet_face(s, a + v, a + w, b + w, b + v, tint.darkened(0.13))
        _facet_face(s, b + v, b + w, c + w, c + v, tint)


static func _blade(s: SurfaceTool, base: Vector3i, elbow: Vector3i, tip: Vector3i, width: int, tint: Color) -> void:
    var slope := tip - base
    var side := Vector3i(1 if slope.z >= 0 else -1, 0, -1 if slope.x >= 0 else 1)
    var wide := side * width
    var ridge := elbow + Vector3i.UP
    var a := base - side
    var b := base + side
    var l := elbow - wide
    var r := elbow + wide
    var nose_l := tip - side
    var nose_r := tip + side
    _facet(s, a, base, ridge, l, tint.darkened(0.12))
    _facet(s, base, b, r, ridge, tint)
    _facet(s, l, ridge, tip, nose_l, tint.darkened(0.13))
    _facet(s, ridge, r, nose_r, tip, tint.lightened(0.16))


static func _ring(at: Vector3i, radius: int, cut: int) -> PackedVector3Array:
    var r := PackedVector3Array()
    for point: Vector2i in [
        Vector2i(-radius + cut, -radius), Vector2i(radius - cut, -radius),
        Vector2i(radius, -radius + cut), Vector2i(radius, radius - cut),
        Vector2i(radius - cut, radius), Vector2i(-radius + cut, radius),
        Vector2i(-radius, radius - cut), Vector2i(-radius, -radius + cut),
    ]:
        r.append(Vector3(at + Vector3i(point.x, 0, point.y)) / GRID)
    return r


static func _box(s: SurfaceTool, at: Vector3i, size: Vector3i, tint: Color) -> void:
    var b := BoxMesh.new()
    b.size = Vector3(size) / GRID
    var arrays := b.get_mesh_arrays()
    var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    # at aponta para o canto inferior. Os máximos coincidem com o grid 32px.
    var mid := (Vector3(at) + Vector3(size) * 0.5) / GRID
    s.set_color(tint)
    for i in order:
        s.set_normal(n[i])
        s.add_vertex(mid + v[i])


static func _facet(s: SurfaceTool, a: Vector3i, b: Vector3i, c: Vector3i, d: Vector3i, tint: Color) -> void:
    _facet_face(s, a, b, c, d, tint)
    _facet_face(s, d, c, b, a, tint.darkened(0.19))


static func _facet_face(s: SurfaceTool, a: Vector3i, b: Vector3i, c: Vector3i, d: Vector3i, tint: Color) -> void:
    _quad(s, Vector3(a) / GRID, Vector3(b) / GRID, Vector3(c) / GRID, Vector3(d) / GRID, tint)


static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
    _tri(s, a, b, c, tint)
    _tri(s, a, c, d, tint)


static func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
    var n := (c - a).cross(b - a)
    if n.length_squared() <= 0.000000001:
        return
    s.set_color(tint)
    s.set_normal(n.normalized())
    s.add_vertex(a)
    s.add_vertex(b)
    s.add_vertex(c)
