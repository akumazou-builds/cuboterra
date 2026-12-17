extends SceneTree
## Valida o lote estático e suas margens no Godot sem abrir mundo ou janela.
const Visual = preload("res://scripts/entities/silent_lake_visual.gd")
const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const TRIS_PER_SITE := 166
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _test(pass_test: bool, label: String) -> void:
    print("PASS " if pass_test else "FAIL ", label)
    failures += int(not pass_test)


func _run() -> void:
    var low := Vector3i(0, 12, 0)
    var high := Vector3i(Grid.SIZE - 1, 23, Grid.SIZE - 1)
    var a := Visual.build([{cell = low, variant = 17}])
    var b := Visual.build([{cell = high, variant = 198}])
    var together := Visual.build([{cell = low, variant = 17}, {cell = high, variant = 198}])
    var indices: PackedInt32Array = together.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
    var material: StandardMaterial3D = a.surface_get_material(0)
    _test(a.get_surface_count() == 1 and b.get_surface_count() == 1 and together.get_surface_count() == 1
        and material == b.surface_get_material(0) and material == together.surface_get_material(0)
        and indices.size() == TRIS_PER_SITE * 3 * 2, "um lote indexado com material compartilhado; %d tris por célula" % TRIS_PER_SITE)
    _test(material.vertex_color_use_as_albedo and not material.emission_enabled
        and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
        and material.specular_mode == BaseMaterial3D.SPECULAR_DISABLED, "pedra/junco opacos, foscos, sem emissão")
    var repeated := Visual.build([{cell = low, variant = 17}, {cell = high, variant = 198}])
    _test(together.surface_get_arrays(0) == repeated.surface_get_arrays(0), "a mesma entrada reproduz vértices e índices")
    var array_a := a.surface_get_arrays(0)
    var vers := Visual.build([{cell = low, variant = 20}]).surface_get_arrays(0)
    _test(array_a[Mesh.ARRAY_VERTEX] != vers[Mesh.ARRAY_VERTEX], "o estilo varia geometria sem alterar o orçamento")

    var max_height := 0.0
    var pad := 1.0
    var in_place := true
    var facets := true
    var stem_caps := true
    for i in range(-128, 128):
        var p := low if i & 1 else high
        var m := Visual.build([{cell = p, variant = i}])
        var vertices: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var colors: PackedColorArray = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
        var normals: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
        var order: PackedInt32Array = m.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        var upward := 0
        for idx in range(0, order.size(), 3):
            var v0 := vertices[order[idx]]
            var v1 := vertices[order[idx + 1]]
            var v2 := vertices[order[idx + 2]]
            var face := (v2 - v0).cross(v1 - v0)
            var normal := normals[order[idx]]
            facets = facets and face.length_squared() > 0.00000001 and face.normalized().dot(normal) > 0.999 and colors[order[idx]].a == 1.0
            if normal.y > 0.999 and v0.y >= p.y + 0.42:
                upward += 1
        for v in vertices:
            var local := v - Vector3(p)
            pad = minf(pad, minf(minf(local.x, 1.0 - local.x), minf(local.z, 1.0 - local.z)))
            max_height = maxf(max_height, local.y)
            in_place = in_place and local.y >= 0 and (local * 32.0).distance_to((local * 32.0).round()) < 0.0001
        stem_caps = stem_caps and upward == 6
    _test(in_place and max_height <= 0.60 and pad >= 0.08,
        "256 estilos na borda do chunk: grade 1/32, altura %.4f e margem %.4f sem tocar água vizinha" % [max_height, pad])
    _test(facets and stem_caps, "faces sem área zero, normais corretas e os três topos voltados para cima")
    _test(Visual.build([]).get_surface_count() == 0
        and Visual.build([null, {cell = Vector3i(-1, 10, 0)}, {cell = Vector3i(0, Grid.HEIGHT, 0)}]).get_surface_count() == 0,
        "entrada vazia ou inválida não cria superfície")
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
