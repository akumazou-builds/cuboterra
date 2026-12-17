extends "res://tools/check_silent_lake_water.gd"
## Projeção, oclusão voxel e ordem das placas na arena real. Não renderiza
## quadros nem joga uma luta: as emissões isoladas só exercitam a malha.
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Arena = preload("res://scripts/voxel/ferrum_arena_plan.gd")
const Boss = preload("res://scripts/entities/ferrum_boss.gd")
const Encounter = preload("res://scripts/systems/ferrum_encounter.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")

const ROOM := Vector2i(-2, 4)
const EYE_CELL := Vector3i(-196, 9, 571)
const ARRIVAL := Vector3i(-195, 10, 568)
const GLYPHS := [
    ["010", "110", "010", "010", "111"],
    ["111", "001", "111", "100", "111"],
    ["111", "001", "111", "001", "111"],
]
var _world: Node3D
var _player: Node3D
var _actor: Node3D
var _encounter: Node3D
var _warning: MeshInstance3D
var _ordered := PackedVector3Array()
var _radius := 0.0
var _parts: Array[Dictionary] = []


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis sob /tmp.")
        quit(1)
        return
    root.size = Vector2i(1280, 720)
    root.content_scale_size = Vector2i(1280, 720)
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var gallery := Rust.plan(gen, ROOM)
    if not check(not gallery.is_empty(), "Galeria Ferruginosa natural, seed de referência"):
        quit(1)
        return
    center = gallery.center
    make_chunks(gen, gen)
    _world = world_for_stream()
    for key: Vector2i in all_keys:
        install(_world, key, true)
    check(drain(_world).x >= 0, "área seca estabilizada com chunks e gravidade de produção")
    var a := Arena.resolve(_world, gallery)
    if not check(a.has("boss") and a.has("strikes") and a.strikes.size() == 3, "patamar real aceita as três placas"):
        _world.free()
        quit(1)
        return

    _player = load("res://scripts/player/player_controller.gd").new()
    _player.set("world", _world)
    root.add_child(_player)
    _player.set_physics_process(false)
    _player.set_process_input(false)
    _player.set_process_unhandled_input(false)
    (_player.get("camera") as Camera3D).fov = 75.0
    _player.global_position = _feet(EYE_CELL)
    _encounter = Encounter.new()
    _encounter.position = Vector3(8, 3, 7)
    _encounter.rotation.y = 0.67
    root.add_child(_encounter)
    _actor = Boss.new()
    root.add_child(_actor)
    _actor.global_position = a.boss
    _actor.call("configure", _world, a.bounds, _player, null, a)
    _actor.set_physics_process(false)
    _encounter.set("boss", _actor)
    _encounter.set("_awake", true)
    _wire(_actor)
    _actor.connect("telegraph", _remember_pattern)
    var warned: bool = _actor.call("_warn")
    _warning = _encounter.get("warning")
    if check(warned and is_instance_valid(_warning) and _ordered.size() == 3,
            "aviso real do ator certifica os centros e carrega o controlador correto"):
        _read_mesh()
        _geometry(a.bounds)
        _glyphs()
        _projection()
        _natural_occlusion()
        _walk_safe(a.bounds)
        await _signal_sequence()

    _encounter.set("boss", null)
    _actor.free()
    _encounter.free()
    _player.free()
    _world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Ferrúm câmera/geometria: %d verificações, %d falhas. Nenhum framebuffer medido." % [checks, failures])
    quit(int(failures > 0))


func _wire(actor: Node3D) -> void:
    actor.connect("telegraph", Callable(_encounter, "_on_telegraph").bind(actor))
    actor.connect("impact_at", Callable(_encounter, "_on_impact").bind(actor))
    actor.connect("cleared", Callable(_encounter, "_clear_pattern").bind(actor))


func _remember_pattern(points: PackedVector3Array, radius: float, _lead: float, _spacing: float) -> void:
    _ordered = points.duplicate()
    _radius = radius


func _read_mesh() -> void:
    _parts.clear()
    for _i in 3:
        _parts.append({"base": PackedVector3Array(), "border": PackedVector3Array(),
            "digit": PackedVector3Array(), "radial": PackedVector3Array()})
    var mesh_: ArrayMesh = _warning.mesh
    var data := mesh_.surface_get_arrays(0)
    var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
    var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
    for index in indices:
        var group := int(uv[index].x)
        var mode := int(uv[index].y)
        if group < 0 or group >= _parts.size() or mode < 0 or mode > 3:
            continue
        var key: String = ["base", "border", "digit", "radial"][mode]
        var stream: PackedVector3Array = _parts[group][key]
        stream.append(_warning.global_transform * vertices[index])
        _parts[group][key] = stream


func _geometry(bounds: AABB) -> void:
    var proper := _warning.global_basis.is_equal_approx(Basis.IDENTITY) and _radius > 1.0
    var stable_floor := true
    var circles := true
    for i in _parts.size():
        var origin := _ordered[i]
        var group := _parts[i]
        for key: String in group:
            var verts: PackedVector3Array = group[key]
            proper = proper and not verts.is_empty()
            for v: Vector3 in verts:
                var off := v - origin
                proper = proper and Vector2(off.x, off.z).length() <= _radius + 0.0002 and bounds.has_point(v)
                stable_floor = stable_floor and off.y > 0.02 and off.y < 0.07
        # O polígono finito é inscrito no disco: não amostrar os milímetros
        # da borda entre o contorno de 40 lados e o círculo analítico.
        for x in range(-10, 11):
            for z in range(-10, 11):
                var d := Vector2(float(x) * 0.118 + 0.017, float(z) * 0.118 + 0.029)
                if absf(d.length() - _radius) < 0.009:
                    continue
                circles = circles and _painted(group.base, origin, d) == (d.length() < _radius)

    check(proper and stable_floor and circles and _warning.mesh.get_surface_count() == 1,
        "cada disco inscrito, friso, dígito e radial fica acima do piso e dentro do raio físico e AABB")
    var all_clear := true
    for z in range(571, 578):
        var safe := Vector3(-195.5, 9, z + 0.5)
        for i in _parts.size():
            var d := safe - _ordered[i]
            all_clear = all_clear and Vector2(d.x, d.z).length() > _radius + 0.3
            for vertices: PackedVector3Array in _parts[i].values():
                all_clear = all_clear and not _painted(vertices, _ordered[i], Vector2(d.x, d.z))
    check(all_clear, "faixa inteira oeste da esquiva não ganha placa ou detalhe")


func _glyphs() -> void:
    var exact := true
    var pips_ok := true
    for i in _parts.size():
        var pixels: PackedVector3Array = _parts[i].digit
        var rows: Array = GLYPHS[i]
        for y in 5:
            for x in 3:
                var local := (Vector2(x - 1.0, y - 2.45) * 0.21 + Vector2(0.014, 0.0)) * _radius
                exact = exact and _painted(pixels, _ordered[i], local) == (rows[y][x] == "1")
        var visible_pips := 0
        for j in range(-2, 3):
            var local := Vector2(float(j) * 0.11 + 0.008, 0.70) * _radius
            visible_pips += int(_painted(pixels, _ordered[i], local))
        pips_ok = pips_ok and visible_pips == i + 1
    check(exact and pips_ok, "geometria dos glifos 1/2/3 e pontos adicionais identifica cada ordem sem cor")


func _projection() -> void:
    var focus := (_ordered[0] + _ordered[1] + _ordered[2]) / 3.0
    for mode in 3:
        var camera := _aim(EYE_CELL, focus, mode)
        var viewport := camera.get_viewport().get_visible_rect()
        var good := true
        var projected: Array[Vector2] = []
        var minimum_digit := INF
        for i in _parts.size():
            var digit_box := Rect2()
            var first := true
            for p: Vector3 in _parts[i].digit:
                if p.z - _ordered[i].z >= _radius * 0.62:
                    continue # pips são ajuda independente, não contam na altura do dígito
                var pixel := camera.unproject_position(p)
                digit_box = Rect2(pixel, Vector2.ZERO) if first else digit_box.expand(pixel)
                first = false
                good = good and _visible(camera, p)
            minimum_digit = minf(minimum_digit, minf(digit_box.size.x, digit_box.size.y))
            var c := _ordered[i] + Vector3.UP * 0.054
            var px := camera.unproject_position(c)
            var back: Variant = Plane(Vector3.UP, c.y).intersects_ray(camera.project_ray_origin(px), camera.project_ray_normal(px))
            good = good and back is Vector3 and (back as Vector3).distance_to(c) < 0.02
            projected.append(px)
        var apart := true
        for i in projected.size():
            for j in range(i + 1, projected.size()):
                apart = apart and projected[i].distance_to(projected[j]) > viewport.size.y * 0.045
        print("FERRUM CAMERA ", mode, " FOV=", camera.fov, " digito_min_px=", minimum_digit, " viewport=", viewport.size)
        check(good and apart and minimum_digit > 6.0,
            "câmera %d: todos os glifos projetam separados e alcançáveis pela profundidade do piso" % mode)


func _natural_occlusion() -> void:
    var spot := _corner()
    if check(not spot.is_empty(), "corredor real tem face que obstrui o braço da câmera"):
        var c: Vector3i = spot.cell
        var aim: Vector3 = spot.direction
        for mode in [1, 2]:
            var camera := _aim(c, _feet(c) + Vector3.UP * 1.62 - aim * 3.0, mode)
            var eye: Vector3 = _player.call("eye_position")
            var arm := camera.global_position - eye
            check(arm.length() <= float(spot.dist) - 0.1 and arm.normalized().dot(aim) > 0.99,
                "câmera %d encurta antes da rocha e não passa pelo bloco" % mode)
    var blocked := false
    var target := _ordered[0] + Vector3.UP * 0.031
    for z in range(558, 592):
        if blocked:
            break
        for x in range(-204, -183):
            if blocked:
                break
            for y in range(8, 16):
                var p := Vector3i(x, y, z)
                if not stands(p, _world.chunks):
                    continue
                var camera := _aim(p, target, 0)
                var delta := target - camera.global_position
                if not camera.get_viewport().get_visible_rect().has_point(camera.unproject_position(target)):
                    continue
                if not _world.raycast(camera.global_position, delta, delta.length() - 0.03, true).is_empty():
                    blocked = true
                    break
    var pigment: ShaderMaterial = _warning.material_override
    check(blocked and "depth_test_disabled" not in pigment.shader.code,
        "rocha natural corta linha projetada de placa; material usa teste de profundidade")


func _signal_sequence() -> void:
    var mesh_ := _warning.mesh
    var transform_ := _warning.global_transform
    var stable_geometry := true
    var pigment: ShaderMaterial = _warning.material_override
    var initial := _next() == 0 and int(pigment.get_shader_parameter("spent_mask")) == 0
    await create_timer(0.22).timeout
    var still := _next() == 0 and int(pigment.get_shader_parameter("spent_mask")) == 0
    # Volte à faixa seca; a prova de oclusão moveu só o observador.
    _player.global_position = _feet(EYE_CELL)
    var outsider := Boss.new()
    root.add_child(outsider)
    _wire(outsider)
    # Sinais sintéticos fora da fase, de outro ator ou com dados errados.
    _actor.emit_signal("impact_at", 0, _ordered[0], _radius)
    var wrong_phase_ignored := _next() == 0
    _actor.call("_enter", &"pulse", Boss.PULSE_SPACING)
    outsider.call("_enter", &"pulse", Boss.PULSE_SPACING)
    outsider.emit_signal("impact_at", 0, _ordered[0], _radius)
    _actor.emit_signal("impact_at", 0, _ordered[1], _radius)
    _actor.emit_signal("impact_at", 0, _ordered[0], _radius + 0.14)
    check(initial and still and wrong_phase_ignored and _next() == 0 and int(pigment.get_shader_parameter("spent_mask")) == 0,
        "tempo, fase alheia, outro ator, centro divergente e raio errado não avançam o primeiro número")
    var sequence := true
    for i in _ordered.size():
        _actor.call("_pulse") # emissor original, isolado do relógio e da luta
        var next := i + 1 if i < 2 else -1
        sequence = sequence and _next() == next and int(pigment.get_shader_parameter("spent_mask")) == (1 << (i + 1)) - 1
        stable_geometry = stable_geometry and _warning.mesh == mesh_ and _warning.global_transform == transform_
        _actor.emit_signal("impact_at", maxi(0, i - 1), _ordered[maxi(0, i - 1)], _radius)
        sequence = sequence and _next() == next and int(pigment.get_shader_parameter("impact_index")) == i
    check(sequence and stable_geometry, "impact_at real avança 1→2→3→fim, sem recuar por duplicata nem mover os discos")

    # A primeira batida pode deixar de emitir após edição. Uma batida
    # posterior legítima continua válida, sem fingir consumir a perdida.
    _actor.call("_clear_pattern")
    var announced_again: bool = _actor.call("_warn")
    _actor.call("_enter", &"pulse", Boss.PULSE_SPACING)
    var blocked := Vector3i(_ordered[0].floor())
    var chunk = _world.chunks[key_of(blocked.x, blocked.z)]
    var slot := (blocked.x & 15) + ((blocked.z & 15) << 4) + (blocked.y << 8)
    var before: int = chunk.blocks[slot]
    chunk.blocks[slot] = Ids.STONE
    _actor.call("_pulse")
    chunk.blocks[slot] = before
    var skipped := _next() == 0 and int(pigment.get_shader_parameter("spent_mask")) == 0
    _actor.call("_pulse")
    check(announced_again and skipped and _next() == 2 and int(pigment.get_shader_parameter("spent_mask")) == 2
        and _warning.mesh == mesh_ and _warning.global_transform == transform_,
        "batida cancelada pelo piso não gasta a placa; a seguinte ainda obedece ao sinal")
    _actor.call("_clear_pattern")
    _actor.emit_signal("impact_at", 2, _ordered[2], _radius)
    check(not _warning.visible and int(pigment.get_shader_parameter("spent_mask")) == 0,
        "limpar silencia a marca e ignora impactos tardios")
    outsider.free()


func _next() -> int:
    return int((_warning.material_override as ShaderMaterial).get_shader_parameter("next_index"))


func _walk_safe(bounds: AABB) -> void:
    var body := Body.new()
    body.pos = _feet(ARRIVAL)
    var trace := true
    for point: Vector3i in [Vector3i(-195, 9, 569), Vector3i(-195, 9, 570), Vector3i(-195, 9, 571),
            Vector3i(-196, 9, 571), Vector3i(-196, 9, 575), Vector3i(-196, 9, 577), Vector3i(-194, 9, 577)]:
        var target := _feet(point)
        var reached := false
        for _tick in 150:
            var delta := target - body.pos
            delta.y = 0.0
            var step := delta.limit_length(0.052)
            step.y = -0.13
            body.move(_world, step)
            for marked: Vector3 in _ordered:
                var off := body.pos - marked
                trace = trace and Vector2(off.x, off.z).length() > _radius + 0.3
            if delta.length() < 0.024 and absf(body.pos.y - target.y) < 0.06 and body.on_floor:
                reached = true
                break
        trace = trace and reached and not body.overlaps(_world, body.pos)
    check(trace and bounds.has_point(body.pos), "VoxelBody entra pela galeria e percorre toda a faixa sem tocar os discos")


func _painted(vertices: PackedVector3Array, origin: Vector3, local: Vector2) -> bool:
    for i in range(0, vertices.size(), 3):
        var a := vertices[i] - origin
        var b := vertices[i + 1] - origin
        var c := vertices[i + 2] - origin
        if Geometry2D.point_is_inside_triangle(local, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
            return true
    return false


func _aim(cell: Vector3i, target: Vector3, mode: int) -> Camera3D:
    _player.global_position = _feet(cell)
    var aim: Vector3 = target - Vector3(_player.call("eye_position"))
    if mode == 2:
        aim = -aim
    _player.rotation.y = atan2(-aim.x, -aim.z)
    var head: Node3D = _player.get("head")
    head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
    _player.set("camera_view", mode)
    _player.call("_update_camera")
    return _player.get("camera")


func _corner() -> Dictionary:
    for z in range(559, 582):
        for x in range(-203, -186):
            for y in range(9, 15):
                var p := Vector3i(x, y, z)
                if not stands(p, _world.chunks):
                    continue
                for i in 8:
                    var direction := Vector3.FORWARD.rotated(Vector3.UP, float(i) * TAU / 8.0)
                    var eye := _feet(p) + Vector3.UP * 1.62
                    var hit: Dictionary = _world.raycast(eye, direction, 4.0)
                    if float(hit.get("dist", 4.0)) > 0.5 and float(hit.get("dist", 4.0)) < 3.65:
                        return {"cell": p, "direction": direction, "dist": hit.dist}
    return {}


func _visible(camera: Camera3D, p: Vector3) -> bool:
    if camera.is_position_behind(p) or not camera.get_viewport().get_visible_rect().has_point(camera.unproject_position(p)):
        return false
    var d := p - camera.global_position
    return _world.raycast(camera.global_position, d, d.length() - 0.012, true).is_empty()


func _feet(p: Vector3i) -> Vector3:
    return Vector3(p) + Vector3(0.5, 0.001, 0.5)
