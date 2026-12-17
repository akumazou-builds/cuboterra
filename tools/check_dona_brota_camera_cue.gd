extends "res://tools/check_silent_lake_water.gd"
## Sonda um único aviso e erupção real, sem uma luta ou leitura de framebuffer.

const Arena = preload("res://scripts/voxel/dona_brota_arena.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Boss = preload("res://scripts/entities/dona_brota.gd")
const Encounter = preload("res://scripts/systems/dona_brota_encounter.gd")
const Stats = preload("res://scripts/player/player_stats.gd")
const GROTTO := Vector2i(-2, 3)
const LOCK := Vector3i(-210, 15, 442)
const SAFE := Vector3i(-210, 15, 439)
const SOUTH := Vector3i(-210, 15, 445)
const DELTA := 1.0 / 60.0
const EPS := 0.00010
var _world: Node3D
var _target: Node3D
var _observer: Node3D
var _actor: Node3D
var _encounter: Node3D
var _cue: MeshInstance3D
var _locked := Vector3.INF
var _radius := 0.0
var _duration := 0.0
var _notice_count := 0
var _erupted := Vector3.INF
var _eruption_count := 0


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis sob /tmp.")
        quit(1)
        return
    root.size = Vector2i(1280, 720)
    root.content_scale_size = Vector2i(1280, 720)
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var cavern := Roots.plan(gen, GROTTO)
    if not check(not cavern.is_empty(), "Gruta natural (-2,3), seed de referência"):
        quit(1)
        return
    center = cavern.center
    make_chunks(gen, gen)
    _world = world_for_stream()
    for key: Vector2i in all_keys:
        install(_world, key, true)
    check(drain(_world).x >= 0, "patamar seco no mundo de produção após os ticks")
    var arena := Arena.plan(cavern, _world.get_block, _world.is_simulation_active)
    if not check(arena.get("boss") == Vector3i(-214, 15, 442) and stands(LOCK, _world.chunks)
            and stands(SAFE, _world.chunks) and stands(SOUTH, _world.chunks),
            "guardiã, jogador e dois observadores têm apoio natural e altura livres"):
        _world.free()
        quit(1)
        return
    var original := _chunk_hash()
    _target = _player_at(LOCK)
    _target.set("stats", Stats.new())
    _observer = _player_at(SAFE)
    _encounter = Encounter.new()
    _encounter.position = Vector3(7, 1, -6)
    _encounter.rotation.y = 0.28
    root.add_child(_encounter)
    _actor = Boss.new()
    root.add_child(_actor)
    _actor.global_position = Vector3(arena.boss) + Vector3(0.5, 0.0, 0.5)
    _actor.call("configure", _world, arena.bounds, _target)
    _actor.set_physics_process(false)
    _encounter.set("boss", _actor)
    _encounter.set("_boss_awake", true)
    _actor.telegraph.connect(Callable(_encounter, "_show_warning").bind(_actor))
    _actor.telegraph.connect(_record_notice)
    _actor.telegraph_cleared.connect(Callable(_encounter, "_hide_warning").bind(_actor))
    _actor.eruption_at.connect(Callable(_encounter, "_show_eruption").bind(_actor))
    _actor.eruption_at.connect(_record_eruption)

    _actor.call("_physics_process", DELTA)
    _cue = _encounter.get("warning")
    var expected := Vector3(LOCK) + Vector3(0.5, 0.0, 0.5)
    if check(is_instance_valid(_cue) and _cue.visible and _notice_count == 1 and _locked == expected
            and is_equal_approx(_radius, 1.35) and is_equal_approx(_duration, 1.10),
            "sinal real: centro no jogador, disco de 1,35m, 1,10s de aviso"):
        await _check_timeline(arena.bounds)
    check(original == _chunk_hash(), "nenhum voxel da gruta foi alterado")
    _encounter.set("boss", null)
    _actor.free()
    _encounter.free()
    _target.free()
    _observer.free()
    _world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.12).timeout
    print("Dona Brota câmera/geometria: %d verificações, %d falhas. Nenhum framebuffer medido." % [checks, failures])
    quit(int(failures > 0))


func _check_timeline(bounds: AABB) -> void:
    if not check(_cue.material_override is ShaderMaterial, "o anúncio usa o material de contorno fixo"):
        return
    var ink: ShaderMaterial = _cue.material_override
    var code := ink.shader.code
    check("soil = VERTEX.xz" in code and code.count("VERTEX") == 1
        and "float bud = mix(0.64, 0.25, travel)" in code
        and "if (radius >= rim_start)" in code and "step(0.88, radius)" in code and "step(0.96, radius)" in code
        and "discard" in code and "depth_test_disabled" not in code and "depth_draw_never" not in code,
        "contorno depende da posição local, detalhe interno só no fragmento, profundidade normal")
    var rim_start := float(ink.get_shader_parameter("rim_start"))
    check(is_equal_approx(rim_start, 0.835), "raiz interna e friso não mudam o raio do ataque")
    var mesh_a: ArrayMesh = _cue.mesh
    var pose_a := _cue.global_transform
    var tris_a := _surface(_cue)
    var start_travel := float(ink.get_shader_parameter("travel"))
    check(_disk(tris_a), "triângulos, bordo e amostras radiais dentro do disco físico de 1,35m")
    _project_views(tris_a)
    _occlusion(_locked + Vector3(0.0, 0.035, -_radius * 0.94), "aviso")

    var body: RefCounted = _target.get("body")
    var safe_position := _feet(SAFE)
    var stayed_in_arena := true
    var had_motion := false
    var finished := false
    var lock_kept := true
    var mid := -1.0
    var late := -1.0
    var elapsed_ticks := 0
    var saved_hp: float = (_target.get("stats") as Stats).health
    for tick in range(1, ceili(_duration / DELTA) + 3):
        await physics_frame
        var d: Vector3 = safe_position - body.pos
        d.y = 0.0
        var step := d.limit_length(3.9 * DELTA)
        step.y = -0.19
        body.move(_world, step)
        _target.global_position = body.pos
        had_motion = had_motion or _radius_xz(body.pos) > _radius + body.half_w
        stayed_in_arena = stayed_in_arena and bounds.has_point(body.pos) and not body.overlaps(_world, body.pos)
        _actor.call("_physics_process", DELTA)
        elapsed_ticks = tick
        if _actor.get("phase") != &"windup":
            finished = true
            break
        lock_kept = lock_kept and _actor.get("attack_point") == _locked and _cue.visible
        if tick == 33 or tick == 64:
            var progress := float(ink.get_shader_parameter("travel"))
            var exact_pose := _cue.mesh == mesh_a and _cue.global_transform == pose_a and _surface(_cue) == tris_a
            check(exact_pose and _disk(_surface(_cue)) and _notice_count == 1,
                "malha, centro travado e raio iguais %s do aviso mesmo com jogador em movimento" % (
                    "no meio" if tick == 33 else "no fim"))
            if tick == 33:
                mid = progress
            else:
                late = progress
    print("BROTA duração ", _duration, " ticks=", elapsed_ticks, " travel=", Vector3(start_travel, mid, late))
    check(is_zero_approx(start_travel) and mid > 0.37 and mid < 0.67 and late > 0.83 and late > mid and lock_kept,
        "broto visual percorre início/meio/fim sem acompanhar o jogador")
    check(stayed_in_arena and had_motion and body.on_floor and body.pos.distance_to(safe_position) < 0.04,
        "VoxelBody caminha até a faixa de escape em chão real, sem salto nem sair do AABB")
    check(finished and absf(float(elapsed_ticks) * DELTA - _duration) <= DELTA + EPS
        and _eruption_count == 1 and _erupted == _locked and not _cue.visible
        and (_target.get("stats") as Stats).health == saved_hp,
        "um único impacto no ponto original após 1,10s, aviso retirado e jogador fora sem dano")
    var eruption: MeshInstance3D = _encounter.get("eruption")
    if is_instance_valid(eruption):
        await _inspect_eruption(eruption)
    else:
        check(false, "raiz 3D foi disparada pelo sinal real")


func _inspect_eruption(root_mesh: MeshInstance3D) -> void:
    var saw := 0
    var inside := true
    var max2d := 0.0
    var highest := 0.0
    for frame in 26:
        if not root_mesh.visible:
            break
        var verts := _surface(root_mesh)
        saw += 1
        var mat := root_mesh.mesh.surface_get_material(0) as BaseMaterial3D
        inside = inside and verts.size() == 108 and root_mesh.global_position.distance_to(_locked) < EPS
        inside = inside and mat != null and not mat.no_depth_test
        for p in verts:
            max2d = maxf(max2d, _radius_xz(p))
            highest = maxf(highest, p.y - _locked.y)
            inside = inside and _radius_xz(p) < _radius and p.y >= _locked.y - EPS
        if frame == 5:
            _occlusion(verts[2], "erupção")
        await physics_frame
    print("BROTA raiz XZ máximo=", max2d, " m, altura=", highest, " m, frames ativos=", saw)
    check(saw >= 10 and inside and max2d > 0.85 and max2d <= 1.20
        and highest > 0.72 and highest < 0.82 and not root_mesh.visible,
        "raiz verdadeira emerge, permanece dentro do raio e some no fim do tween")


func _record_notice(at: Vector3, radius: float, duration: float) -> void:
    _notice_count += 1
    _locked = at
    _radius = radius
    _duration = duration


func _record_eruption(at: Vector3, radius: float) -> void:
    if is_equal_approx(radius, _radius):
        _eruption_count += 1
        _erupted = at


func _surface(instance: MeshInstance3D) -> PackedVector3Array:
    var res := PackedVector3Array()
    if instance.mesh == null or instance.mesh.get_surface_count() != 1:
        return res
    var arrays: Array = instance.mesh.surface_get_arrays(0)
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var ids: Variant = arrays[Mesh.ARRAY_INDEX]
    if ids is PackedInt32Array:
        for i: int in ids:
            res.append(instance.global_transform * verts[i])
    else:
        for p in verts:
            res.append(instance.global_transform * p)
    return res


func _disk(tris: PackedVector3Array) -> bool:
    if tris.size() != 24 * 3 or _cue.global_position.distance_to(_locked + Vector3.UP * 0.035) > EPS:
        return false
    var radial := 0.0
    for p in tris:
        if _radius_xz(p) > _radius + EPS or absf(p.y - _locked.y - 0.035) > EPS:
            return false
        radial = maxf(radial, _radius_xz(p))
    var signs := absf(radial - _radius) < EPS
    # Disco de 24 segmentos é inscrito: não exigir área entre o círculo
    # perfeito e as cordas. As amostras externas e da esquiva ficam livres.
    for i in 48:
        var a := TAU * float(i) / 48.0
        var u := Vector3(cos(a), 0.0, sin(a))
        for r: float in [0.14, 0.52, 0.84, 0.88, 0.96, 0.982, 1.018]:
            var p := _locked + u * r * _radius
            signs = signs and _painted(tris, p) == (r < 1.0)
    for x: float in [-0.30, 0.0, 0.30]:
        for z: float in [-0.30, 0.0, 0.30]:
            var p := _feet(SAFE) + Vector3(x, 0.0, z)
            signs = signs and not _painted(tris, p)
    return signs


func _radius_xz(p: Vector3) -> float:
    return Vector2(p.x - _locked.x, p.z - _locked.z).length()


func _painted(tris: PackedVector3Array, p: Vector3) -> bool:
    var q := Vector2(p.x, p.z)
    for i in range(0, tris.size(), 3):
        var a := Vector2(tris[i].x, tris[i].z)
        var b := Vector2(tris[i + 1].x, tris[i + 1].z)
        var c := Vector2(tris[i + 2].x, tris[i + 2].z)
        var ab := b - a
        var ac := c - a
        var det := ab.cross(ac)
        if absf(det) < 0.0000001:
            continue
        var aq := q - a
        var u := aq.cross(ac) / det
        var v := ab.cross(aq) / det
        if u >= -EPS and v >= -EPS and u + v <= 1.0 + EPS:
            return true
    return false


func _project_views(tris: PackedVector3Array) -> void:
    var aim := _locked + Vector3.UP * 0.035
    for eye: Vector3i in [SAFE, SOUTH]:
        for mode in 3:
            var camera := _aim(eye, aim, mode)
            var band := INF
            var clear := true
            var screen := PackedVector2Array()
            for p in tris:
                clear = clear and not camera.is_position_behind(p)
                screen.append(camera.unproject_position(p))
            for i in 24:
                var theta := float(i) * TAU / 24.0
                var d := Vector3(cos(theta), 0.0, sin(theta)) * _radius
                var inner := aim + d * 0.88
                var outer := aim + d * 0.96
                band = minf(band, camera.unproject_position(inner).distance_to(camera.unproject_position(outer)))
                clear = clear and _visible(camera, inner) and _visible(camera, outer)
            var safe_samples := 0
            for x: float in [-0.30, 0.0, 0.30]:
                var off := _foot_north_or_south(eye) + Vector3(x, 0.034, 0.0)
                if not _visible(camera, off):
                    continue
                safe_samples += 1
                var px := camera.unproject_position(off)
                for i in range(0, screen.size(), 3):
                    clear = clear and not Geometry2D.point_is_inside_triangle(px, screen[i], screen[i + 1], screen[i + 2])
            print("BROTA CAMERA ", eye, " ", mode, " friso_min_px=", band, " faixa=", safe_samples)
            check(clear and safe_samples == 3 and band > 2.0
                and camera.get_viewport().get_visible_rect().size == Vector2(1280, 720),
                "%s câmera %d 1280×720: friso e faixa segura separados na projeção" % [eye, mode])


func _foot_north_or_south(eye: Vector3i) -> Vector3:
    return _feet(Vector3i(-210, 15, 440 if eye == SAFE else 444))


func _occlusion(point: Vector3, stage: String) -> void:
    var occluded := false
    for x in range(-226, -202):
        if occluded:
            break
        for z in range(429, 456):
            if occluded:
                break
            for y in range(13, 20):
                var cell := Vector3i(x, y, z)
                if not stands(cell, _world.chunks):
                    continue
                var camera := _aim(cell, point, 0)
                if _on_screen(camera, point):
                    var ray := point - camera.global_position
                    var hit: Dictionary = _world.raycast(camera.global_position, ray, ray.length() - 0.04, true)
                    if not hit.is_empty() and firm(hit.id):
                        occluded = true
                        break
    check(occluded, "parede real bloqueia a linha de visão (%s) sem depender do recorte da tela" % stage)


func _player_at(cell: Vector3i) -> Node3D:
    var player: Node3D = load("res://scripts/player/player_controller.gd").new()
    player.set("world", _world)
    root.add_child(player)
    player.set_physics_process(false)
    player.set_process_input(false)
    player.set_process_unhandled_input(false)
    (player.get("body") as RefCounted).pos = _feet(cell)
    player.global_position = _feet(cell)
    (player.get("camera") as Camera3D).fov = 75.0
    return player


func _feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.001, 0.5)


func _aim(cell: Vector3i, aim_at: Vector3, mode: int) -> Camera3D:
    _observer.global_position = _feet(cell)
    var aim: Vector3 = aim_at - Vector3(_observer.call("eye_position"))
    if mode == 2:
        aim = -aim
    _observer.rotation.y = atan2(-aim.x, -aim.z)
    var head: Node3D = _observer.get("head")
    head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
    _observer.set("camera_view", mode)
    _observer.call("_update_camera")
    return _observer.get("camera")


func _on_screen(camera: Camera3D, p: Vector3) -> bool:
    return not camera.is_position_behind(p) and camera.get_viewport().get_visible_rect().has_point(camera.unproject_position(p))


func _visible(camera: Camera3D, p: Vector3) -> bool:
    if not _on_screen(camera, p):
        return false
    var d := p - camera.global_position
    return _world.raycast(camera.global_position, d, d.length() - 0.018, true).is_empty()


func _chunk_hash() -> PackedByteArray:
    var hash_ := HashingContext.new()
    hash_.start(HashingContext.HASH_SHA256)
    for chunk in _world.chunks.values():
        hash_.update(chunk.blocks)
    return hash_.finish()
