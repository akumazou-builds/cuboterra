extends SceneTree
## Exercita lotes das Fornalhas e a cavidade de basalto sem abrir mundo/janela.
const Visual = preload("res://scripts/entities/earth_furnace_visual.gd")
const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const TRIANGLES := 136
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _assert(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _run() -> void:
    var low := Vector3i(0, 14, 0)
    var high := Vector3i(Grid.SIZE - 1, Grid.HEIGHT - 2, Grid.SIZE - 1)
    var batch := [{cell = low, variant = 63}, {cell = high, variant = 3}]
    var single := Visual.build([batch[0]])
    var both := Visual.build(batch)
    var mat: StandardMaterial3D = both.surface_get_material(0)
    var arrays := both.surface_get_arrays(0)
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    _assert(single.get_surface_count() == 1 and both.get_surface_count() == 1 and single.surface_get_material(0) == mat
        and indices.size() == 3 * TRIANGLES * batch.size(), "uma malha indexada, material compartilhado e %d tris por marca" % TRIANGLES)
    _assert(mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not mat.emission_enabled
        and mat.specular_mode == BaseMaterial3D.SPECULAR_DISABLED and mat.vertex_color_use_as_albedo,
        "basalto/âmbar foscos e opacos, sem emissão ou shader próprio")
    var styles := Visual.build([{cell = low, variant = 42}]).surface_get_arrays(0)
    _assert(arrays == Visual.build(batch).surface_get_arrays(0)
        and single.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] != styles[Mesh.ARRAY_VERTEX],
        "geometria determinística, com variantes distintas")
    var valid := true
    var top := 0.0
    var margin := 1.0
    var non_degenerate := true
    var hollow := true
    for i in range(-128, 128):
        var mark := low if i & 1 else high
        var surface := Visual.build([{cell = mark, variant = i}]).surface_get_arrays(0)
        var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
        var order: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
        var colors: PackedColorArray = surface[Mesh.ARRAY_COLOR]
        for p in points:
            var local := p - Vector3(mark)
            margin = minf(margin, minf(minf(local.x, 1.0 - local.x), minf(local.z, 1.0 - local.z)))
            top = maxf(top, local.y)
            valid = valid and local.y >= 0.0 and (local * 32.0).distance_to((local * 32.0).round()) < 0.0001
        var lean := 1 if i & 4 else -1
        var yaw := Basis(Vector3.UP, float(i & 3) * PI * 0.5)
        var center := Vector3(mark) + Vector3(0.5, 2.0, 0.5) + yaw * Vector3(float(lean - 1) / 32.0, 0.0, -1.0 / 32.0)
        var hits := -INF
        for j in range(0, order.size(), 3):
            var a := points[order[j]]
            var b := points[order[j + 1]]
            var c := points[order[j + 2]]
            var n := (c - a).cross(b - a)
            non_degenerate = non_degenerate and n.length_squared() > 0.0000001
            non_degenerate = non_degenerate and n.normalized().dot(normals[order[j]]) > 0.999 and colors[order[j]].a == 1.0
            var hit: Variant = Geometry3D.ray_intersects_triangle(center, Vector3.DOWN, a, b, c)
            if hit is Vector3:
                hits = maxf(hits, hit.y)
        var floor_y := float(mark.y) + (30 + ((i >> 3) & 3)) / 32.0
        hollow = hollow and absf(hits - floor_y) < 0.0002
    _assert(valid and top <= 1.55 and margin >= 0.10, "256 variantes grade 1/32: altura máxima %.5f, margem XZ %.5f" % [top, margin])
    _assert(non_degenerate, "faces não degeneradas com normais orientadas e alfa totalmente opaco")
    _assert(hollow, "poço da chaminé é realmente rebaixado, sem tampa ou disco incandescente")
    _assert(Visual.build([]).get_surface_count() == 0
        and Visual.build([null, {cell = Vector3i(-1, 7, 0)}, {cell = Vector3i(0, Grid.HEIGHT - 1, 0)}]).get_surface_count() == 0,
        "célula inválida ou sem espaço vertical no chunk não cria lote")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
