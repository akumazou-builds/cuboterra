extends RefCounted
## Escudo talhado em carvalho, armação de ferro e rebites de latão.
## O dorso traz uma pequena placa pintável acima da empunhadura.

const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const FRONT_SIZE := Vector2(0.472, 0.472)
const FRONT_CENTER := Vector3(0, 0.054, -0.053)
const BACK_SIZE := Vector2(0.244, 0.244)
const BACK_CENTER := Vector3(0, 0.172, 0.059)
const _IRON := 210
const _BRASS := 216


static func mesh(tile_rect: Callable, face_vertices: Array, face_uvs: Array, face_shade: Array) -> ArrayMesh:
    var parts: Array = [
        # Silhueta em três degraus contínuos, com bordos e reforço na ponta.
        [Vector3(0.57, 0.542, 0.079), Vector3(0, 0.055, 0), Atlas.PLANKS],
        [Vector3(0.466, 0.036, 0.077), Vector3(0, 0.344, 0), Atlas.WOOD_BLOCK],
        [Vector3(0.448, 0.076, 0.073), Vector3(0, -0.253, 0), Atlas.PLANKS],
        [Vector3(0.315, 0.068, 0.070), Vector3(0, -0.325, 0), Atlas.PLANKS],
        [Vector3(0.163, 0.045, 0.086), Vector3(0, -0.381, 0), _IRON],
        [Vector3(0.548, 0.034, 0.105), Vector3(0, 0.323, -0.006), _IRON],
        [Vector3(0.305, 0.024, 0.094), Vector3(0, -0.348, -0.004), _IRON],
        [Vector3(FRONT_SIZE.x, FRONT_SIZE.y, 0.021), FRONT_CENTER + Vector3(0, 0, 0.012), Atlas.PLANKS, 5],
        [Vector3(BACK_SIZE.x, BACK_SIZE.y, 0.020), BACK_CENTER - Vector3(0, 0, 0.011), Atlas.WOOD_BLOCK, 4],
        # Travessa, encaixes e alça vertical aberta: eixo da mão no +Z.
        [Vector3(0.428, 0.041, 0.038), Vector3(0, -0.179, 0.051), Atlas.OAK_LOG_SIDE],
        [Vector3(0.085, 0.052, 0.085), Vector3(0, 0.071, 0.077), _IRON],
        [Vector3(0.085, 0.052, 0.085), Vector3(0, -0.093, 0.077), _IRON],
        [Vector3(0.055, 0.175, 0.045), Vector3(0, -0.011, 0.120), Atlas.OAK_LOG_SIDE],
    ]
    for side: float in [-1.0, 1.0]:
        parts.append([Vector3(0.039, 0.469, 0.104), Vector3(side * 0.278, 0.064, -0.002), _IRON])
        parts.append([Vector3(0.055, 0.053, 0.109), Vector3(side * 0.256, 0.296, -0.003), _IRON])
        parts.append([Vector3(0.057, 0.046, 0.096), Vector3(side * 0.242, -0.208, -0.001), _IRON])
        for y: float in [-0.191, 0.055, 0.298]:
            var x := side * (0.273 if y == 0.055 else 0.256)
            parts.append([Vector3(0.028, 0.028, 0.013), Vector3(x, y, -0.058), _BRASS])

    var vertices := PackedVector3Array()
    var uv := PackedVector2Array()
    var art_uv := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    for part: Array in parts:
        var box: Vector3 = part[0]
        var center: Vector3 = part[1]
        var rect: Rect2 = tile_rect.call(part[2])
        var paint_face: int = part[3] if part.size() > 3 else -1
        for face in range(6):
            var start := vertices.size()
            for i in range(4):
                var corner: Vector3 = face_vertices[face][i]
                var pixel: Vector2 = face_uvs[face][i]
                vertices.append(center + (corner - Vector3.ONE * 0.5) * box)
                uv.append(rect.position + pixel * rect.size)
                art_uv.append(pixel if face == paint_face else Vector2(-1, -1))
                colors.append(Color(1, 0.25, face_shade[face], 0))
            indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_TEX_UV2] = art_uv
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var result := ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return result
