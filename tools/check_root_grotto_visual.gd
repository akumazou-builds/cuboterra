extends SceneTree
## Atributos e limites da malha estática, não validação de pixels na janela.
const Visual = preload("res://scripts/entities/root_grotto_visual.gd")
const SUPPORTS := [Vector3i.UP, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const TOL := 0.0001
var failures := 0
var count := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    count += 1
    failures += int(not ok)


func _fits(mesh: ArrayMesh, cell: Vector3i, support: Vector3i) -> bool:
    if mesh.get_surface_count() != 1:
        return false
    var world := mesh.get_aabb()
    var local := AABB(world.position - Vector3(cell), world.size)
    for axis in 3:
        if local.position[axis] < -TOL or local.end[axis] > 1.0 + TOL:
            return false
    if support == Vector3i.UP:
        return absf(local.end.y - 1.0) <= TOL and local.position.y >= 0.15
    for axis in [0, 2]:
        if support[axis] != 0:
            var attached := local.end[axis] if support[axis] > 0 else local.position[axis]
            return absf(attached - (1.0 if support[axis] > 0 else 0.0)) <= TOL and local.size[axis] <= 0.22
    return false


func _real_faces(arrays: Array) -> bool:
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    if indices.is_empty() or indices.size() % 3 or vertices.size() != normals.size() or normals.size() != colors.size():
        return false
    for i in range(0, indices.size(), 3):
        var a := indices[i]
        var b := indices[i + 1]
        var c := indices[i + 2]
        if mini(mini(a, b), c) < 0 or maxi(maxi(a, b), c) >= vertices.size():
            return false
        var area := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
        if area.length_squared() < 0.00000001 or area.normalized().dot(normals[a]) < 0.99:
            return false
    return true


func _run() -> void:
    _check(Visual.build([]).get_surface_count() == 0, "lote vazio não produz superfície")
    _check(Visual.build([null, 11, {"cell": Vector3i(-1, 0, 0), "support": Vector3i.UP},
        {"cell": Vector3i.ZERO, "support": Vector3i.DOWN}]).get_surface_count() == 0, "sites inválidos não produzem geometria")

    var batch := []
    var bounds_ok := true
    var resources_ok := true
    var face_ok := true
    var source_budget := 0
    var max_triangles := 0
    var material: Material
    for i in SUPPORTS.size():
        var support: Vector3i = SUPPORTS[i]
        var cell := Vector3i(i * 3, 12 + i, 15 if i & 1 else 0)
        for variant in range(64):
            var site := {"cell": cell, "support": support, "variant": variant}
            var single := Visual.build([site])
            bounds_ok = bounds_ok and _fits(single, cell, support)
            if single.get_surface_count() != 1:
                break
            var buffer := single.surface_get_arrays(0)
            var triangles: int = buffer[Mesh.ARRAY_INDEX].size() / 3
            max_triangles = maxi(max_triangles, triangles)
            face_ok = face_ok and _real_faces(buffer)
            if material == null:
                material = single.surface_get_material(0)
            resources_ok = resources_ok and single.surface_get_material(0) == material
            if variant == i + 4:
                batch.append(site)
                source_budget += triangles
    var combined := Visual.build(batch)
    var full := combined.surface_get_arrays(0) if combined.get_surface_count() == 1 else []
    _check(bounds_ok and batch.size() == 5, "320 variantes dentro de uma célula e presas à face correta")
    _check(face_ok and max_triangles > 0 and max_triangles <= 144,
        "triângulos indexados íntegros, sem degeneração, pico %d por âncora" % max_triangles)
    _check(not full.is_empty() and full[Mesh.ARRAY_INDEX].size() / 3 == source_budget,
        "lote multiâncora conserva a geometria numa única superfície")
    _check(resources_ok and material != null and combined.surface_get_material(0) == material,
        "um material compartilhado entre lotes e orientações")
    _check(not full.is_empty() and full == Visual.build(batch).surface_get_arrays(0),
        "a mesma lista gera os mesmos atributos e índices")
    var sfx := root.get_node_or_null("Sfx")
    if sfx != null:
        sfx.stop_playback()
    await create_timer(0.20, true).timeout
    print("Grutas visual: %d verificações, %d falhas" % [count, failures])
    quit(int(failures != 0))
