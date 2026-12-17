extends SceneTree
## Prova as três malhas cacheadas e o lote por chunk. Sem render ou mundo.
const Visual = preload("res://scripts/entities/lumelia_visual.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _assert(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _run() -> void:
    var shader: StandardMaterial3D
    var geometry := []
    var triangles := 0
    var cached := true
    var inside := true
    var palette := true
    var count_by_type := PackedInt32Array()
    var highest := 0.0
    var widest := 0.0
    for kind in 3:
        var m := Visual.mesh(kind)
        if shader == null:
            shader = m.surface_get_material(0)
        cached = cached and m == Visual.mesh(kind) and m.get_surface_count() == 1 and m.surface_get_material(0) == shader
        var arrays := m.surface_get_arrays(0)
        geometry.append(arrays)
        var vtx: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
        var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
        var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        triangles += order.size() / 3
        count_by_type.append(int(order.size() / 3))
        for i in vtx.size():
            var p := vtx[i]
            var radius := Vector2(p.x, p.z).length()
            inside = inside and p.y >= 0.0 and p.y <= 0.90 and radius <= 0.43
            inside = inside and (p * 32.0).distance_to((p * 32.0).round()) < 0.0001
            highest = maxf(highest, p.y)
            widest = maxf(widest, radius)
            palette = palette and colors[i].a == 1.0
        for i in range(0, order.size(), 3):
            var a := vtx[order[i]]
            var b := vtx[order[i + 1]]
            var c := vtx[order[i + 2]]
            var n := (c - a).cross(b - a)
            inside = inside and n.length_squared() > 0.000000001 and normals[order[i]].dot(n.normalized()) > 0.999
        palette = palette and Visual.DEW in colors
        match kind:
            0: palette = palette and Visual.APRICOT_LIT in colors
            1: palette = palette and Visual.IVORY in colors and Visual.PINK in colors
            2: palette = palette and Visual.TEAL in colors
    _assert(cached and Visual.mesh(-1) == null and Visual.mesh(3) == null and triangles <= 1200,
        "três protótipos cacheados; %s tris por tipo, %d no total" % [str(count_by_type), triangles])
    _assert(inside, "vértices e normais válidas: 1/32, altura %.5f e raio XZ %.5f" % [highest, widest])
    _assert(palette and shader.vertex_color_use_as_albedo and not shader.emission_enabled and shader.albedo_texture == null
        and shader.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "damasco, marfim e jade só em pigmento opaco, sem textura ou emissão")
    var marks := [
        {cell = Vector3i(0, 23, 0), kind = 2},
        {cell = Vector3i(Chunk.SIZE - 1, 9, Chunk.SIZE - 1), kind = 0},
        {cell = Vector3i(4, 12, 9), kind = 1},
        {cell = Vector3i(7, 11, 3), kind = 0},
    ]
    var batch := Visual.build(marks)
    var combined := batch.surface_get_arrays(0)
    var shifts_ok := true
    var at_v := 0
    var at_i := 0
    for mark: Dictionary in marks:
        var proto: Array = geometry[mark.kind]
        var delta := Vector3(mark.cell) + Vector3(0.5, 0.0, 0.5)
        for i in proto[Mesh.ARRAY_VERTEX].size():
            shifts_ok = shifts_ok and combined[Mesh.ARRAY_VERTEX][at_v + i] == proto[Mesh.ARRAY_VERTEX][i] + delta
            shifts_ok = shifts_ok and combined[Mesh.ARRAY_NORMAL][at_v + i].dot(proto[Mesh.ARRAY_NORMAL][i]) > 0.999
            shifts_ok = shifts_ok and combined[Mesh.ARRAY_COLOR][at_v + i] == proto[Mesh.ARRAY_COLOR][i]
        for i in proto[Mesh.ARRAY_INDEX].size():
            shifts_ok = shifts_ok and combined[Mesh.ARRAY_INDEX][at_i + i] == at_v + proto[Mesh.ARRAY_INDEX][i]
        at_v += proto[Mesh.ARRAY_VERTEX].size()
        at_i += proto[Mesh.ARRAY_INDEX].size()
    _assert(shifts_ok and batch.get_surface_count() == 1 and batch.surface_get_material(0) == shader,
        "lote real conserva cores, índices, normais e pivot XZ até em bordas de chunk")
    _assert(combined == Visual.build(marks).surface_get_arrays(0) and at_i / 3 == triangles + count_by_type[0],
        "lote determinístico e sem geometria extra")
    _assert(Visual.build([]).get_surface_count() == 0 and Visual.build([42, {cell = Vector3i(-1, 4, 3), kind = 0},
        {cell = Vector3i(1, Chunk.HEIGHT, 3), kind = 1}, {cell = Vector3i(1, 4, 3), kind = 99}]).get_surface_count() == 0,
        "entrada vazia ou inválida não cria superfície")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
