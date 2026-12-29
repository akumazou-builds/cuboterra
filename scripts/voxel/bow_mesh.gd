extends RefCounted
## Arco de freixo da edição Arco Win64 de 20/12. As 16 poses usam perfis
## distintos na câmera e no mundo, com um encaixe comum para a corda.


const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

const POSE_COUNT := 16
const _TILE := 0.0625
const _INSET := 0.5 / Atlas.ATLAS_SIZE
const _FACES := [[1, 3, 7, 5], [0, 4, 6, 2], [4, 5, 7, 6],
    [0, 2, 3, 1], [2, 6, 7, 3], [0, 1, 5, 4]]
const _SHADE := [0.78, 0.78, 1.0, 0.55, 0.88, 0.88]
const _UV := [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]

const _LIMB := [
    Vector4(0.0, 0.052, 0.056, 0.057),
    Vector4(-0.007, 0.097, 0.071, 0.068),
    Vector4(0.002, 0.155, 0.082, 0.062),
    Vector4(0.046, 0.222, 0.067, 0.049),
    Vector4(0.122, 0.292, 0.049, 0.036),
    Vector4(0.206, 0.332, 0.03, 0.026),
    Vector4(0.246, 0.357, 0.024, 0.021),
    Vector4(0.231, 0.388, 0.021, 0.02),
]

static var _cache: Dictionary[int, ArrayMesh] = {}


static func mesh(pull: float = 0.0, first_person: bool = false) -> ArrayMesh:
    var frame := _frame(pull)

    var use_long_cord := first_person and frame > 0
    var key := frame + (POSE_COUNT if use_long_cord else 0)
    if not _cache.has(key):
        _cache[key] = _build(float(frame) / float(POSE_COUNT - 1), use_long_cord)
    return _cache[key]


static func string_grip_point(pull: float, first_person: bool = false) -> Vector3:
    var pose := float(_frame(pull)) / float(POSE_COUNT - 1)
    return _string_midpoint(_string_anchor(pose), pose, first_person)


static func limb_tip_center(pull: float, first_person: bool = false) -> Vector3:
    var pose := float(_frame(pull)) / float(POSE_COUNT - 1)
    return _center(_LIMB[-1], 1.0, pose, first_person)


static func _frame(pull: float) -> int:
    return roundi(clampf(pull, 0.0, 1.0) * (POSE_COUNT - 1))


static func _string_anchor(pull: float) -> Vector3:
    return _center(_LIMB[-1], 1.0, pull)


static func _string_midpoint(tip: Vector3, pull: float, first_person: bool) -> Vector3:
    var draw_length := 0.27 if first_person else 0.16
    return Vector3(tip.x + 0.005 + draw_length * pull, 0.0, 0.0)


static func rebound(swing_t: float) -> float:
    return 1.0 - smoothstep(0.04, 0.4, swing_t)


static func first_person_pose(side: float, pull: float = 0.0) -> Transform3D:
    var amount := clampf(pull, 0.0, 1.0)
    var center := Vector3(0.015 * side, 0.046 + 0.013 * amount, -0.057)


    var angles := Vector3((-0.06 - 0.04 * amount) * side, -PI * 0.5 - (1.16 - 0.25 * amount) * side, 0.1)
    return Transform3D(Basis.from_euler(angles).scaled(Vector3.ONE * 0.93), center)


static func third_person_pose(side: float, pull: float = 0.0) -> Transform3D:
    var amount := clampf(pull, 0.0, 1.0)
    var center := Vector3(0.0, 0.018, -0.05)
    var angles := Vector3((-0.31 - 0.4 * amount) * side, -PI * 0.5 - (0.97 - 0.27 * amount) * side, 0.13 - 0.04 * amount)
    return Transform3D(Basis.from_euler(angles).scaled(Vector3.ONE * 1.1), center)


static func _build(pull: float, first_person: bool) -> ArrayMesh:
    var shape := Surface.new()
    for side in [-1.0, 1.0]:
        for i in range(1, _LIMB.size()):
            var a: Vector4 = _LIMB[i - 1]
            var b: Vector4 = _LIMB[i]
            var from := _center(a, side, pull, first_person)
            var to := _center(b, side, pull, first_person)
            var at_tip := i == _LIMB.size() - 1

            var grain := Vector2(0.12, 0.12) + Vector2(a.y, b.y) * 1.93
            if side < 0.0:
                grain = Vector2(grain.y, grain.x)
            shape.segment(from, to, Vector2(a.z, a.w), Vector2(b.z, b.w),
                Atlas.PLANKS, false, at_tip, -1.0, grain)
            if at_tip:

                for t in [0.45, 0.76]:
                    var band := from.lerp(to, t)
                    shape.segment(band - Vector3.UP * 0.0045, band + Vector3.UP * 0.0045,
                        Vector2(0.028, 0.027), Vector2(0.028, 0.027), Atlas.PINE_LOG_SIDE, true, true)
    shape.segment(Vector3.DOWN * 0.08, Vector3.UP * 0.08,
        Vector2(0.067, 0.07), Vector2(0.067, 0.07), Atlas.PINE_LOG_SIDE, true, true)
    for y in [-0.067, 0.067]:
        var center := Vector3(0, y, 0)
        shape.segment(center - Vector3.UP * 0.009, center + Vector3.UP * 0.009,
            Vector2(0.074, 0.078), Vector2(0.074, 0.078), Atlas.WOOD_BLOCK, true, true)

    var tip := _center(_LIMB[-1], 1.0, pull, first_person)
    var anchor_x := tip.x + 0.005
    var anchor_y := tip.y - 0.007
    var string_low := Vector3(anchor_x, -anchor_y, 0.0)
    var string_high := Vector3(anchor_x, anchor_y, 0.0)
    var string_mid := _string_midpoint(_string_anchor(pull), pull, first_person)
    var cord := Vector2(0.0075, 0.008)
    var binding_low := string_mid.lerp(string_low, 0.026)
    var binding_high := string_mid.lerp(string_high, 0.026)
    var serving := Vector2(0.012, 0.013)
    shape.segment(string_low, binding_low, cord, cord, Atlas.WOOL, true, false, 0.69)
    shape.segment(binding_low, string_mid, serving, serving, Atlas.PINE_LOG_SIDE, true, false)
    shape.segment(string_mid, binding_high, serving, serving, Atlas.PINE_LOG_SIDE, false, true)
    shape.segment(binding_high, string_high, cord, cord, Atlas.WOOL, false, true, 0.69)
    return shape.finish()


static func _center(ring: Vector4, side: float, pull: float, first_person: bool = false) -> Vector3:
    var flex := smoothstep(0.08, 0.39, ring.y)
    var profile := lerpf(1.0, 0.49, pull) if first_person else 1.0
    return Vector3((ring.x + pull * flex * 0.032) * profile, (ring.y - pull * flex * 0.022) * side, 0.0)


class Surface:
    var vertices := PackedVector3Array()
    var uv := PackedVector2Array()
    var color := PackedColorArray()
    var indices := PackedInt32Array()

    func segment(from: Vector3, to: Vector3, width_from: Vector2, width_to: Vector2,
            tile: int, cap_from: bool, cap_to: bool, fiber_shade: float = -1.0,
            grain: Vector2 = Vector2(0.0, 1.0)) -> void:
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

                var pick: Vector2 = _UV[i]
                if fiber_shade >= 0.0:
                    pick = Vector2(0.53, 0.53)
                elif grain != Vector2(0.0, 1.0) and face != 2 and face != 3:

                    var corner: int = _FACES[face][i]
                    var cross_axis := 2 if face < 2 else 1
                    pick = Vector2(grain.x if corner < 4 else grain.y,
                        0.63 if (corner & cross_axis) != 0 else 0.37)
                uv.append(base_uv + pick * size_uv)
                var shade: float = fiber_shade if fiber_shade >= 0.0 else _SHADE[face]
                color.append(Color(1.0, 0.25, shade, 0.0))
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
