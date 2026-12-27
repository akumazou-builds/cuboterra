extends RefCounted
## Forma de freixo em uma superfície: perfil facetado, punho revestido e
## corda contínua. As poses são cosméticas e compartilham malhas entre as mãos.

const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const POSE_COUNT := 6
const _TILE := 0.0625
const _INSET := 0.5 / Atlas.ATLAS_SIZE
const _FACES := [[1, 3, 7, 5], [0, 4, 6, 2], [4, 5, 7, 6],
    [0, 2, 3, 1], [2, 6, 7, 3], [0, 1, 5, 4]]
const _SHADE := [0.78, 0.78, 1.0, 0.55, 0.88, 0.88]
const _UV := [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
const _BRASS := 212
const _LEATHER := 216
# Centro X/Y e espessuras X/Z no espaço da malha. +X aponta para a corda.
const _LIMB := [
    Vector4(0.000, 0.055, 0.058, 0.064),
    Vector4(0.010, 0.118, 0.054, 0.057),
    Vector4(0.027, 0.188, 0.048, 0.050),
    Vector4(0.057, 0.253, 0.040, 0.043),
    Vector4(0.106, 0.315, 0.034, 0.036),
    Vector4(0.158, 0.355, 0.028, 0.030),
    Vector4(0.172, 0.383, 0.020, 0.023),
]

static var _cache: Dictionary[int, ArrayMesh] = {}


static func mesh(pull: float = 0.0) -> ArrayMesh:
    var frame := roundi(clampf(pull, 0.0, 1.0) * (POSE_COUNT - 1))
    if not _cache.has(frame):
        _cache[frame] = _build(float(frame) / float(POSE_COUNT - 1))
    return _cache[frame]


## Retorno rápido após a ação de arco; não altera a janela de disparo.
static func rebound(swing_t: float) -> float:
    return 1.0 - smoothstep(0.04, 0.40, swing_t)


static func first_person_pose(side: float, pull: float = 0.0) -> Transform3D:
    var amount := clampf(pull, 0.0, 1.0)
    var center := Vector3(-0.009 * side, 0.046 + 0.013 * amount, -0.057)
    # Reflete X no avatar e Z na peça (ela é simétrica nesse eixo), mantendo
    # as duas faces e o arco em posições espelhadas sem escala negativa.
    var angles := Vector3((-0.07 - 0.07 * amount) * side, -PI * 0.5 - (0.66 - 0.09 * amount) * side, 0.17)
    return Transform3D(Basis.from_euler(angles).scaled(Vector3.ONE * 0.88), center)


static func third_person_pose(side: float, pull: float = 0.0) -> Transform3D:
    var amount := clampf(pull, 0.0, 1.0)
    var center := Vector3(0.0, 0.018, -0.055)
    var angles := Vector3((-0.38 - 0.49 * amount) * side, -PI * 0.5 - 0.29 * side, 0.13 - 0.06 * amount)
    return Transform3D(Basis.from_euler(angles), center)


static func _build(pull: float) -> ArrayMesh:
    var shape := Surface.new()
    var tip := Vector3.ZERO
    for side in [-1.0, 1.0]:
        for i in range(1, _LIMB.size()):
            var a: Vector4 = _LIMB[i - 1]
            var b: Vector4 = _LIMB[i]
            var from := _center(a, side, pull)
            var to := _center(b, side, pull)
            var at_tip := i == _LIMB.size() - 1
            var width_a := Vector2(a.z, a.w)
            var width_b := Vector2(b.z, b.w)
            shape.segment(from, to, width_a, width_b, Atlas.OAK_LOG_SIDE, false, at_tip)
            # As virolas acompanham a inclinação do freixo em cada uma das seis
            # poses. A largura interpolada evita cantos soltos no arco tensionado.
            if i == 1 or at_tip:
                var lo := .42 if at_tip else .56
                var hi := .95 if at_tip else .87
                var thickness := Vector2(.011, .010)
                shape.segment(from.lerp(to, lo), from.lerp(to, hi),
                    width_a.lerp(width_b, lo) + thickness, width_a.lerp(width_b, hi) + thickness,
                    _BRASS, true, true)
            if at_tip:
                tip = to
    shape.segment(Vector3.DOWN * 0.080, Vector3.UP * 0.080,
        Vector2(0.065, 0.068), Vector2(0.065, 0.068), _LEATHER, true, true)
    for y in [-0.066, -0.029, 0.029, 0.066]:
        var center := Vector3(0, y, 0)
        shape.segment(center - Vector3.UP * 0.007, center + Vector3.UP * 0.007,
            Vector2(0.072, 0.074), Vector2(0.072, 0.074), Atlas.WOOD_BLOCK, true, true)
    var string_low := Vector3(tip.x, -tip.y, tip.z)
    var string_high := tip
    var string_mid := Vector3(tip.x + 0.129 * pull, 0.0, 0.0)
    var cord := Vector2(0.010, 0.014)
    shape.segment(string_low, string_mid, cord, cord, Atlas.SANDSTONE_TOP, true, false)
    shape.segment(string_mid, string_high, cord, cord, Atlas.SANDSTONE_TOP, false, true)
    return shape.finish()


static func _center(ring: Vector4, side: float, pull: float) -> Vector3:
    var flex := smoothstep(0.08, 0.39, ring.y)
    return Vector3(ring.x + pull * flex * 0.032, (ring.y - pull * flex * 0.022) * side, 0.0)


class Surface:
    var vertices := PackedVector3Array()
    var uv := PackedVector2Array()
    var color := PackedColorArray()
    var indices := PackedInt32Array()

    func segment(from: Vector3, to: Vector3, width_from: Vector2, width_to: Vector2,
            tile: int, cap_from: bool, cap_to: bool) -> void:
        var a := from
        var b := to
        var wa := width_from
        var wb := width_to
        if a.y > b.y:
            a = to
            b = from
            wa = width_to
            wb = width_from
            var start_cap := cap_from
            cap_from = cap_to
            cap_to = start_cap
        var ax := wa.x * 0.5
        var az := wa.y * 0.5
        var bx := wb.x * 0.5
        var bz := wb.y * 0.5
        var corners := [
            a + Vector3(-ax, 0, -az), a + Vector3(ax, 0, -az),
            a + Vector3(-ax, 0, az), a + Vector3(ax, 0, az),
            b + Vector3(-bx, 0, -bz), b + Vector3(bx, 0, -bz),
            b + Vector3(-bx, 0, bz), b + Vector3(bx, 0, bz),
        ]
        var base_uv := Vector2(float(tile & 15) * _TILE + _INSET, (float(tile >> 4) * _TILE + _INSET) * 0.5)
        var size_uv := Vector2(1, 0.5) * (_TILE - 2.0 * _INSET)
        for face in range(6):
            if (face == 2 and not cap_to) or (face == 3 and not cap_from):
                continue
            var start := vertices.size()
            for i in range(4):
                vertices.append(corners[_FACES[face][i]])
                uv.append(base_uv + _UV[i] * size_uv)
                color.append(Color(1.0, 0.25, _SHADE[face], 0.0))
            indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))

    func finish() -> ArrayMesh:
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = vertices
        arrays[Mesh.ARRAY_TEX_UV] = uv
        arrays[Mesh.ARRAY_COLOR] = color
        arrays[Mesh.ARRAY_INDEX] = indices
        var result := ArrayMesh.new()
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
        return result
