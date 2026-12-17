extends SceneTree
## Validação estrutural dos relevos; não captura os pixels da cena.
const Visual = preload("res://scripts/entities/rust_gallery_visual.gd")
const WALLS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const EPS := 0.00001
var failures := 0
var checks := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    checks += 1
    failures += int(not ok)


func _fits(mesh: ArrayMesh, cell: Vector3i, support: Vector3i) -> bool:
    var a := mesh.get_aabb()
    var minimum := a.position - Vector3(cell)
    var end := a.end - Vector3(cell)
    var along := 0 if support.x != 0 else 2
    for axis in 3:
        if axis != along and (minimum[axis] < 0.125 - EPS or end[axis] > 0.875 + EPS):
            return false
    if minimum[along] < -EPS or end[along] > 1.0 + EPS or a.size[along] >= 0.060:
        return false
    return absf(end[along] - 1.0) < EPS if support[along] > 0 else absf(minimum[along]) < EPS


func _faces(buffers: Array, support: Vector3i) -> bool:
    var vs: PackedVector3Array = buffers[Mesh.ARRAY_VERTEX]
    var ns: PackedVector3Array = buffers[Mesh.ARRAY_NORMAL]
    var colors: PackedColorArray = buffers[Mesh.ARRAY_COLOR]
    var index: PackedInt32Array = buffers[Mesh.ARRAY_INDEX]
    if index.size() % 3 != 0 or vs.is_empty() or ns.size() != vs.size() or colors.size() != vs.size():
        return false
    var fronts := 0
    for i in range(0, index.size(), 3):
        var a := index[i]
        var b := index[i + 1]
        var c := index[i + 2]
        if mini(mini(a, b), c) < 0 or maxi(maxi(a, b), c) >= vs.size():
            return false
        var area := (vs[c] - vs[a]).cross(vs[b] - vs[a])
        if area.length_squared() <= 1e-9 or area.normalized().dot(ns[a]) < 0.99:
            return false
        if ns[a].dot(-Vector3(support)) > 0.999:
            fronts += 1
    for color in colors:
        if color.a < 0.999:
            return false
    return fronts >= 35


func _run() -> void:
    _check(Visual.build([]).get_surface_count() == 0 and Visual.build(
        [null, {"cell": Vector3i(8, 12, 7), "support": Vector3i.UP},
        {"cell": Vector3i(16, 15, 4), "support": Vector3i.RIGHT}]).get_surface_count() == 0,
        "lotes vazios e suportes inválidos não adicionam desenho")
    var geometry_ok := true
    var bounds_ok := true
    var material_ok := true
    var material: StandardMaterial3D
    var peak := 0
    var batch := []
    var total := 0
    for i in WALLS.size():
        var support: Vector3i = WALLS[i]
        var cell := Vector3i(3 * i, 17 + i, 15 if i & 1 else 0)
        for variant in range(-16, 16):
            var site := {"cell": cell, "support": support, "variant": variant}
            var mesh := Visual.build([site])
            if mesh.get_surface_count() != 1:
                geometry_ok = false
                break
            bounds_ok = bounds_ok and _fits(mesh, cell, support)
            var data := mesh.surface_get_arrays(0)
            geometry_ok = geometry_ok and _faces(data, support)
            var triangles: int = data[Mesh.ARRAY_INDEX].size() / 3
            peak = maxi(peak, triangles)
            if material == null:
                material = mesh.surface_get_material(0)
            material_ok = material_ok and material == mesh.surface_get_material(0)
            if variant == i:
                batch.append(site)
                total += triangles
    _check(bounds_ok and batch.size() == WALLS.size(), "128 variantes ancoradas às quatro faces, relevo abaixo de 0,06 bloco")
    _check(geometry_ok and peak >= 100 and peak <= 144, "malha indexada orientada para a galeria, pico %d triângulos" % peak)
    var aggregate := Visual.build(batch)
    _check(aggregate.get_surface_count() == 1 and aggregate.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3 == total,
        "quatro âncoras em um único lote")
    _check(material_ok and material != null and material == aggregate.surface_get_material(0)
        and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
        and material.specular_mode == BaseMaterial3D.SPECULAR_DISABLED and material.vertex_color_use_as_albedo,
        "material opaco, fosco e compartilhado, com cor nos vértices")
    _check(aggregate.surface_get_arrays(0) == Visual.build(batch).surface_get_arrays(0),
        "geração determinística de vértices, normais, cores e índices")
    var sfx := root.get_node_or_null("Sfx")
    if sfx != null:
        sfx.stop_playback()
    await create_timer(0.20, true).timeout
    print("Ferruginosas visual: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
