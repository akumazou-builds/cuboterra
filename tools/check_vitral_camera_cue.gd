extends "res://tools/check_silent_lake_water.gd"
## Projeção e profundidade geométricas na arena real. Não lê framebuffer,
## não mede brilho percebido e não afirma ter observado renderização.
const Cathedral = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Arena = preload("res://scripts/voxel/vitral_arena_plan.gd")
const Boss = preload("res://scripts/entities/vitral_boss.gd")
const Visual = preload("res://scripts/entities/vitral_visual.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const ROOM := Vector2i(-4, 3)
const CAMERA_CELL := Vector3i(-422, 10, 423)
const AXIS_CELL := Vector3i(-422, 10, 425)
const SAFE_CELL := Vector3i(-423, 10, 423)

var _player: Node3D
var _world: Node3D
var _cross: MeshInstance3D
var _center := Vector3.ZERO
var _length := 0.0
var _width := 0.0
var _floor := 0.0
var _triangles := PackedVector2Array()


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis sob /tmp.")
        quit(1)
        return
    # Fixe a proporção da janela do jogo para não medir a projeção
    # quadrada que o backend headless pode entregar por padrão.
    root.size = Vector2i(1280, 720)
    root.content_scale_size = Vector2i(1280, 720)
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var cathedral := Cathedral.plan(gen, ROOM)
    if not check(not cathedral.is_empty(), "Catedral natural da referência seed1557406479"):
        quit(1)
        return
    center = cathedral.center
    make_chunks(gen, gen)
    _world = world_for_stream()
    for key: Vector2i in all_keys:
        install(_world, key, true)
    check(drain(_world).x >= 0, "área seca estabilizada com os chunks e gravidade reais")
    var arena := Arena.resolve(_world, cathedral)
    if not check(not arena.is_empty() and arena.get("boss") == Vector3(-424.5, 10, 425.5),
            "centro real do duelo coincide com o ponto usado no ensaio"):
        _world.free()
        quit(1)
        return

    _player = load("res://scripts/player/player_controller.gd").new()
    _player.set("world", _world)
    root.add_child(_player)
    _player.set_physics_process(false)
    _player.set_process_input(false)
    _player.set_process_unhandled_input(false)
    _player.global_position = _feet(CAMERA_CELL)
    var host := Node3D.new()
    host.position = Vector3(23, 8, -17)
    host.rotation.y = 0.71
    root.add_child(host)
    _cross = Visual.CrossVisual.new()
    host.add_child(_cross)

    var actor := Boss.new()
    root.add_child(actor)
    actor.global_position = arena.boss
    actor.configure(_world, arena.bounds, _player, null, arena.radius)
    actor.set_active(false)
    _center = actor.global_position
    _length = actor.cross_half_length
    _width = Boss.CROSS_HALF_WIDTH
    _cross.set_cross(_center, _length, _width, &"windup", 0.0)
    _floor = _cross.global_position.y
    _triangles = _project_mesh_xz()
    _geometric_cross(arena.bounds)
    _verify_camera_views()
    _verify_camera_boom()
    _verify_opaque_occlusion()
    _verify_dodge(arena.bounds)

    _cross.call("clear_cross")
    check(not _cross.visible, "limpar aviso retira o sinal nas três perspectivas")
    actor.free()
    host.free()
    _player.free()
    _world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Vitral câmera/geometria: %d verificações, %d falhas. Nenhum framebuffer medido." % [checks, failures])
    quit(int(failures > 0))


func _geometric_cross(bounds: AABB) -> void:
    var exact := true
    var marked := 0
    for ix in range(-25, 26):
        for iz in range(-25, 26):
            var uv := Vector2(float(ix) * 0.171 + 0.023, float(iz) * 0.171 + 0.037)
            var world_point := _center + Vector3(uv.x, 0, uv.y)
            var cue := _painted(uv)
            marked += int(cue)
            exact = exact and cue == Boss.cross_contains(world_point, _center, _length, _width)
    check(exact and marked > 300 and _triangles.size() == 30,
        "2.601 amostras e 10 triângulos: contorno coincide com a união de impacto, sem invadir os quadrantes")

    var cue_mesh: ArrayMesh = _cross.mesh
    var limits: AABB = cue_mesh.get_aabb()
    var unchanged := _cross.global_basis.is_equal_approx(Basis.IDENTITY) and absf(_floor - (_center.y + 0.024)) < 0.001
    var phase_ok := true
    for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
        _cross.set_cross(_center, _length, _width, &"windup", t)
        unchanged = unchanged and _cross.mesh == cue_mesh and _cross.mesh.get_aabb() == limits             and _project_mesh_xz() == _triangles and _cross.global_basis.is_equal_approx(Basis.IDENTITY)
        var pigment: ShaderMaterial = _cross.material_override
        phase_ok = phase_ok and is_equal_approx(float(pigment.get_shader_parameter("warning_progress")), t)
        phase_ok = phase_ok and pigment.get_shader_parameter("refraction") == false
    _cross.set_cross(_center, _length, _width, &"refraction", 1.0)
    var impact: ShaderMaterial = _cross.material_override
    var fits := true
    for uv in _triangles:
        fits = fits and bounds.has_point(_center + Vector3(uv.x, 0, uv.y))
    check(unchanged and phase_ok and impact.get_shader_parameter("refraction") == true and fits
        and _cross.mesh == cue_mesh and _project_mesh_xz() == _triangles,
        "progresso e impacto mudam material/padrão, não vértices, eixos mundiais ou alcance")


func _verify_camera_views() -> void:
    var target := _surface(Vector2.ZERO)
    for mode in 3:
        var camera := _aim(CAMERA_CELL, target, mode)
        var viewport := camera.get_viewport().get_visible_rect()
        # Dois eixos da mesma cruz, cruzando em projeção não degenerada.
        var samples := [Vector2(-1.28, 0), Vector2(1.28, 0), Vector2(0, -1.28), Vector2(0, 1.28)]
        var projected: Array[Vector2] = []
        var in_view := true
        for local: Vector2 in samples:
            var p := _surface(local)
            var pixel := camera.unproject_position(p)
            projected.append(pixel)
            var traveled: Variant = Plane(Vector3.UP, _floor).intersects_ray(camera.project_ray_origin(pixel), camera.project_ray_normal(pixel))
            in_view = in_view and _clear_visible(camera, p) and traveled is Vector3
            if traveled is Vector3:
                in_view = in_view and traveled.distance_to(p) < 0.02
        var axis_x := projected[1] - projected[0]
        var axis_z := projected[3] - projected[2]
        var nonparallel := absf(axis_x.normalized().cross(axis_z.normalized()))
        var safe := true
        for quadrants: Vector2 in [Vector2(1.14, 1.14), Vector2(-1.14, 1.14),
                Vector2(-1.14, -1.14), Vector2(1.14, -1.14)]:
            var p := _surface(quadrants)
            safe = safe and _clear_visible(camera, p) and not _painted(quadrants)
        var edge_width := _fringe_width(camera)
        print("VITRAL CÂMERA ", mode, " fov=", camera.fov, " eixo_px=", axis_x.length(), "/", axis_z.length(),
            " friso_mín_px=", edge_width, " sin=", nonparallel, " viewport=", viewport.size)
        var long_enough := minf(axis_x.length(), axis_z.length()) > viewport.size.y * 0.045
        check(in_view and safe and nonparallel > 0.18 and edge_width > 1.25 and long_enough,
            "câmera %d: projeção separa eixos, frisos e quatro quadrantes seguros" % mode)


func _fringe_width(camera: Camera3D) -> float:
    # Largura projetada da banda geométrica de trim, não intensidade
    # perceptiva do smoothstep. Meça perpendicular à borda, não na diagonal.
    var trim := minf(_width * 0.26, 0.11)
    var lower := INF
    for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
        var side := Vector2(-d.y, d.x)
        for sign_: float in [-1.0, 1.0]:
            var outer := d * 1.28 + side * sign_ * (_width - 0.004)
            var inner := outer - side * sign_ * trim
            var a := camera.unproject_position(_surface(outer))
            var b := camera.unproject_position(_surface(inner))
            var c := camera.unproject_position(_surface(outer + d * 0.26))
            var tangent := (c - a).normalized()
            if not _clear_visible(camera, _surface(outer)) or not _clear_visible(camera, _surface(inner)):
                return 0.0
            lower = minf(lower, absf((b - a).cross(tangent)))
    return lower


func _verify_camera_boom() -> void:
    var candidate := _camera_notch()
    if not check(not candidate.is_empty(), "reentrância natural do corredor fornece obstáculo para o braço de câmera"):
        return
    var seat: Vector3i = candidate.cell
    var direction: Vector3 = candidate.direction
    var clipping: float = candidate.distance
    for mode in [1, 2]:
        var intended := _feet(seat) + Vector3.UP * 1.62 - direction * 3.0
        var camera := _aim(seat, intended, mode)
        var eye: Vector3 = _player.call("eye_position")
        var displacement := camera.global_position - eye
        check(displacement.length() < 4.0 and displacement.length() <= clipping - 0.10
            and displacement.normalized().dot(direction) > 0.99
            and _world.raycast(eye, displacement, displacement.length(), true).is_empty(),
            "câmera %d: braço encurta antes da primeira face sólida natural" % mode)


func _verify_opaque_occlusion() -> void:
    var target := _surface(Vector2(1.18, 0.0))
    var found := false
    var blocker: Variant
    for z in range(416, 435):
        if found:
            break
        for x in range(-411, -401):
            if found:
                break
            for y in range(10, 16):
                var cell := Vector3i(x, y, z)
                if not stands(cell, _world.chunks):
                    continue
                var camera := _aim(cell, target, 0)
                var delta := target - camera.global_position
                var hit: Dictionary = _world.raycast(camera.global_position, delta, delta.length() - 0.03, true)
                if not hit.is_empty() and camera.get_viewport().get_visible_rect().has_point(camera.unproject_position(target)):
                    found = true
                    blocker = hit.get("pos")
                    break
    print("VITRAL parede natural de oclusão=", blocker)
    var pigment: ShaderMaterial = _cross.material_override
    var program := pigment.shader.code
    check(found and "depth_test_disabled" not in program and "ALPHA =" not in program,
        "há uma linha projetada obstruída por rocha real, e o material não ignora profundidade")


func _verify_dodge(bounds: AABB) -> void:
    var body := Body.new()
    body.pos = _feet(AXIS_CELL)
    var start_in_cross := Boss.cross_contains(body.pos, _center, _length, _width)
    var within := true
    var reached := false
    var target := _feet(SAFE_CELL)
    for i in 100:
        var direction: Vector3 = target - body.pos
        direction.y = 0.0
        var step := direction.limit_length(0.055)
        step.y = -0.13
        body.move(_world, step)
        within = within and bounds.has_point(body.pos)
        if direction.length() < 0.025 and body.on_floor:
            reached = true
            break
    check(start_in_cross and reached and within and not Boss.cross_contains(body.pos, _center, _length, _width),
        "VoxelBody sai do eixo para a diagonal segura sem ultrapassar o limite do duelo")


func _project_mesh_xz() -> PackedVector2Array:
    var stream := PackedVector2Array()
    var mesh_: ArrayMesh = _cross.mesh
    var arrays := mesh_.surface_get_arrays(0)
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    for index in indices:
        var p := _cross.global_transform * points[index] - _center
        stream.append(Vector2(p.x, p.z))
    return stream


func _painted(p: Vector2) -> bool:
    for i in range(0, _triangles.size(), 3):
        if Geometry2D.point_is_inside_triangle(p, _triangles[i], _triangles[i + 1], _triangles[i + 2]):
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


func _camera_notch() -> Dictionary:
    for z in range(416, 432):
        for x in range(-431, -408):
            for y in range(9, 15):
                var p := Vector3i(x, y, z)
                if not stands(p, _world.chunks):
                    continue
                for i in 8:
                    var direction := Vector3.FORWARD.rotated(Vector3.UP, float(i) * TAU / 8.0)
                    var eye := _feet(p) + Vector3.UP * 1.62
                    var hit: Dictionary = _world.raycast(eye, direction, 4.0)
                    if float(hit.get("dist", 4.0)) > 0.5 and float(hit.get("dist", 4.0)) < 3.65:
                        return {"cell": p, "direction": direction, "distance": hit.dist}
    return {}


func _clear_visible(camera: Camera3D, p: Vector3) -> bool:
    if camera.is_position_behind(p) or not camera.get_viewport().get_visible_rect().has_point(camera.unproject_position(p)):
        return false
    var d := p - camera.global_position
    return _world.raycast(camera.global_position, d, d.length() - 0.012, true).is_empty()


func _surface(local: Vector2) -> Vector3:
    return Vector3(_center.x + local.x, _floor, _center.z + local.y)


func _feet(c: Vector3i) -> Vector3:
    return Vector3(c) + Vector3(0.5, 0.001, 0.5)
