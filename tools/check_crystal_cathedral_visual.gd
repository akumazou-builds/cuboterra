extends SceneTree
## Estrutura da malha, não imagem em janela.
const Visual = preload("res://scripts/entities/crystal_cathedral_visual.gd")
const EPS := 0.00001
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    checks += 1
    failures += int(not ok)


func _point_key(vertex: Vector3, cell: Vector3i) -> int:
    var p := Vector3i(((vertex - Vector3(cell)) * 32.0).round())
    return p.x | (p.y << 6) | (p.z << 12)


func _faces_ok(data: Array, cell: Vector3i) -> bool:
    var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
    var color: PackedColorArray = data[Mesh.ARRAY_COLOR]
    var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
    if index.size() != 360 or vertices.size() != normals.size() or normals.size() != color.size():
        return false
    var edges := {}
    var low := {}
    for i in range(0, index.size(), 3):
        var a := index[i]
        var b := index[i + 1]
        var c := index[i + 2]
        if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= vertices.size():
            return false
        var u := vertices[a]
        var v := vertices[b]
        var w := vertices[c]
        var cross := (w - u).cross(v - u)
        if cross.length_squared() < 1e-9 or cross.normalized().dot(normals[a]) < 0.99:
            return false
        var edge_a := _point_key(u, cell)
        var edge_b := _point_key(v, cell)
        var edge_c := _point_key(w, cell)
        for edge: Vector2i in [Vector2i(edge_a, edge_b), Vector2i(edge_b, edge_c), Vector2i(edge_c, edge_a)]:
            var sorted := Vector2i(mini(edge.x, edge.y), maxi(edge.x, edge.y))
            edges[sorted] = int(edges.get(sorted, 0)) + 1
        if w.y < minf(u.y, v.y):
            low[edge_c] = int(low.get(edge_c, 0)) + 1
    var open_at_ceiling := 0
    for edge: Vector2i in edges:
        if edges[edge] == 2:
            continue
        if edges[edge] != 1 or ((edge.x >> 6) & 63) != 32 or ((edge.y >> 6) & 63) != 32:
            return false
        open_at_ceiling += 1
    for c in color:
        if c.a < 0.999:
            return false
    return open_at_ceiling == 24 and low.values().count(8) == 3


func _run() -> void:
    _check(Visual.build([]).get_surface_count() == 0 and Visual.build([
        {"cell": Vector3i.ZERO, "support": Vector3i.RIGHT},
        {"cell": Vector3i(16, 0, 0), "support": Vector3i.UP}, null]).get_surface_count() == 0,
        "sem lote para sites vazios ou fora do contrato")
    var all_in_cell := true
    var all_solid := true
    var material_ok := true
    var material: Material
    var geometry_first: Array
    var tint_first: PackedColorArray
    var geometry_changes := false
    var color_changes := false
    var batch := []
    for variant in range(512):
        var cell := Vector3i(15, 29, 0)
        var site := {"cell": cell, "support": Vector3i.UP, "variant": variant}
        var mesh := Visual.build([site])
        if mesh.get_surface_count() != 1:
            all_solid = false
            break
        var a := mesh.get_aabb()
        var lower := a.position - Vector3(cell)
        var upper := a.end - Vector3(cell)
        all_in_cell = all_in_cell and lower.x >= 0.0 and lower.y >= 5.0 / 32.0 - EPS and lower.z >= 0.0             and upper.x <= 1.0 + EPS and absf(upper.y - 1.0) <= EPS and upper.z <= 1.0 + EPS
        var data := mesh.surface_get_arrays(0)
        all_solid = all_solid and _faces_ok(data, cell)
        if material == null:
            material = mesh.surface_get_material(0)
            geometry_first = data
            tint_first = data[Mesh.ARRAY_COLOR]
        material_ok = material_ok and mesh.surface_get_material(0) == material
        geometry_changes = geometry_changes or geometry_first[Mesh.ARRAY_VERTEX] != data[Mesh.ARRAY_VERTEX]
        color_changes = color_changes or tint_first != data[Mesh.ARRAY_COLOR]
        if variant % 127 == 0:
            batch.append({"cell": Vector3i(2 + batch.size() * 3, 29, 1), "support": Vector3i.UP, "variant": variant})
    _check(all_in_cell and batch.size() == 5, "512 variantes presas ao teto, sem invadir a célula inferior")
    _check(all_solid, "120 triângulos e três pontas por site; a abertura está só rente ao teto")
    _check(geometry_changes and color_changes, "variação determinística de facetas e pigmentos")
    var cluster := Visual.build(batch)
    _check(cluster.get_surface_count() == 1 and cluster.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() == 360 * batch.size(),
        "conjunto numa única superfície indexada")
    _check(material_ok and cluster.surface_get_material(0) == material and material is StandardMaterial3D
        and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not material.emission_enabled
        and material.specular_mode == BaseMaterial3D.SPECULAR_DISABLED,
        "material comum opaco, sem emissão nem brilho dinâmico")
    _check(cluster.surface_get_arrays(0) == Visual.build(batch).surface_get_arrays(0),
        "sites idênticos repetem geometria, cor, normais e índices")
    var sfx := root.get_node_or_null("Sfx")
    if sfx != null:
        sfx.stop_playback()
    await create_timer(0.20, true).timeout
    print("Catedrais visual: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
