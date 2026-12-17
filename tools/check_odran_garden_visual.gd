extends SceneTree
## Verifica a malha do Jardim e os seis bits do altar sem abrir janela ou save.
const Garden = preload("res://scripts/entities/petrified_garden_visual.gd")
const Altar = preload("res://scripts/entities/odran_ritual_visual.gd")
const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const TREES := 162
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(value: bool, label: String) -> void:
    print("PASS " if value else "FAIL ", label)
    failures += int(not value)


func _garden() -> void:
    var a := Vector3i(0, 11, 0)
    var b := Vector3i(Grid.SIZE - 1, Grid.HEIGHT - 2, Grid.SIZE - 1)
    var sites := [{cell = a, variant = 117}, {cell = b, variant = 11}]
    var first := Garden.build([sites[0]])
    var both := Garden.build(sites)
    var s: StandardMaterial3D = both.surface_get_material(0)
    var data := both.surface_get_arrays(0)
    var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
    _check(first.get_surface_count() == 1 and both.get_surface_count() == 1 and s == first.surface_get_material(0)
        and indices.size() == sites.size() * TREES * 3, "jardim com um lote, material compartilhado e 162 tris por árvore")
    _check(not s.emission_enabled and s.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
        and s.specular_mode == BaseMaterial3D.SPECULAR_DISABLED and data == Garden.build(sites).surface_get_arrays(0),
        "renda cinza-jade determinística e opaca, sem brilho emitido")
    var safe := true
    var normals_ok := true
    var pad := 1.0
    var top := 0.0
    for i in range(-128, 128):
        var base := a if i & 1 else b
        var arrays := Garden.build([{cell = base, variant = i}]).surface_get_arrays(0)
        var poly: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
        for v in poly:
            var q := v - Vector3(base)
            safe = safe and q.y >= 0.0 and (q * 32.0).distance_to((q * 32.0).round()) < 0.0001
            pad = minf(pad, minf(minf(q.x, 1.0 - q.x), minf(q.z, 1.0 - q.z)))
            top = maxf(top, q.y)
        for j in range(0, order.size(), 3):
            var p0 := poly[order[j]]
            var p1 := poly[order[j + 1]]
            var p2 := poly[order[j + 2]]
            var n := (p2 - p0).cross(p1 - p0)
            normals_ok = normals_ok and n.length_squared() > 0.0000001 and normals[order[j]].dot(n.normalized()) > 0.999
    _check(safe and pad >= 0.10 and top <= 1.55, "256 variantes 1/32: margem %.5f e altura %.5f" % [pad, top])
    _check(normals_ok and Garden.build([null, {cell = Vector3i(0, Grid.HEIGHT - 1, 0)}]).get_surface_count() == 0,
        "faces sem triângulos degenerados; células inválidas não geram lote")


func _occludes(model: Node3D, ray_start: Vector3) -> bool:
    var inv := model.global_transform.affine_inverse()
    for p: MeshInstance3D in model.find_children("*", "MeshInstance3D", false, false):
        if not p.visible:
            continue
        var t := inv * p.global_transform
        var arrays := p.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        for i in range(0, order.size(), 3):
            var a := t * vertices[order[i]]
            var b := t * vertices[order[i + 1]]
            var c := t * vertices[order[i + 2]]
            if Geometry3D.ray_intersects_triangle(ray_start, Vector3.BACK, a, b, c) is Vector3:
                return true
    return false


func _altar() -> void:
    var model := Altar.new()
    var twin := Altar.new()
    model.set_ritual(6, false)
    model.position = Vector3(-42.5, 17.0, 63.5)
    model.rotation.y = 0.64
    root.add_child(model)
    root.add_child(twin)
    _check(model._marks[1].mesh != model._socket and model._marks[2].mesh != model._socket
        and model._marks[0].mesh == model._socket, "estado enviado antes de ready é aplicado por bit")
    var correct := true
    var low: float = model._socket.get_aabb().end.y
    var single_material := true
    var hitbox := AABB()
    var start := true
    var tris := 0
    var inv := model.global_transform.affine_inverse()
    model.set_ritual(63, false)
    var standard: StandardMaterial3D = model._socket.surface_get_material(0)
    for p: MeshInstance3D in model.find_children("*", "MeshInstance3D", false, false):
        var t := inv * p.global_transform
        var a := t * p.mesh.get_aabb()
        hitbox = a if start else hitbox.merge(a)
        start = false
        var order: PackedInt32Array = p.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        if p.visible:
            tris += order.size() / 3
        single_material = single_material and p.mesh.get_surface_count() == 1 and p.mesh.surface_get_material(0) == standard
        single_material = single_material and p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _check(model.get_child_count() == 10 and single_material and not standard.emission_enabled
        and hitbox.size.x <= 0.96 and hitbox.size.z <= 0.96 and hitbox.position.y >= -0.001 and hitbox.end.y <= 2.15,
        "altar %s, %d tris visíveis no pior preenchimento, sem luz/sombra" % [hitbox, tris])
    var complete_closed := _occludes(model, Vector3(0.208, 1.26, -1.0))
    model.set_ritual(63, true)
    var arch_open := not _occludes(model, Vector3(0.208, 1.26, -1.0))
    _check(complete_closed and arch_open, "arco simbólico perde realmente a travessa quando armado, não só muda cor")
    for mask in 64:
        var armed := mask == 63
        model.set_ritual(mask, armed)
        twin.set_ritual(mask, armed)
        correct = correct and model._closed.visible == not armed and model._opened.visible == armed
        for i in 6:
            var on := bool(mask & (1 << i))
            var mesh: Mesh = model._marks[i].mesh
            correct = correct and (mesh != model._socket) == on and mesh == twin._marks[i].mesh
            if on:
                correct = correct and mesh.get_aabb().end.y >= low + 0.035
    _check(correct, "64 máscaras, contraste geométrico do selo preenchido e mesma malha nos dois altares")
    _check(not model.is_processing() and not model.is_physics_processing()
        and model.find_children("*", "CollisionObject3D", true, false).is_empty()
        and model.find_children("*", "Timer", true, false).is_empty()
        and model.find_children("*", "Light3D", true, false).is_empty()
        and model.find_children("*", "GPUParticles3D", true, false).is_empty()
        and model.find_children("*", "CPUParticles3D", true, false).is_empty()
        and get_processed_tweens().is_empty(), "nenhum colisor, luz, partícula, Timer, Tween ou tick")
    twin.free()
    model.free()


func _run() -> void:
    _garden()
    _altar()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
