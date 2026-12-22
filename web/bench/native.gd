extends SceneTree

# Uma única lista de superfícies cobre os dois testes. A seleção é feita
# uma vez no Godot, antes do cronômetro, e é reutilizada no WebGL.
const FRAMES := 144
const WARM := 48
const SEED := 121126
const SWEEP := 0.12
var binary: FileAccess
var surfaces := []
var materials := []
var sources := []
var volumes := []
var camera := Camera3D.new()
var triangles := 0
var samples := []
var base := Transform3D.IDENTITY

func _initialize():
    run.call_deferred()

func fail(reason):
    printerr(reason)
    quit(3)

func save_json(path, data):
    var file := FileAccess.open(path, FileAccess.WRITE)
    file.store_string(JSON.stringify(data, "", false, true))
    file.close()

func values(v):
    return [v.x, v.y, v.z]

func material_index(m: ShaderMaterial):
    var id := sources.find(m)
    if id >= 0:
        return id
    sources.append(m)
    # A água fica na mesma fase em todos os frames dos dois renderizadores.
    var shader := Shader.new()
    shader.code = m.shader.code.replace("TIME * 1.6", "1.0 * 1.6")
    m.shader = shader
    var uniforms := {}
    for u in shader.get_shader_uniform_list():
        var value = m.get_shader_parameter(u.name)
        if value == null:
            value = RenderingServer.shader_get_parameter_default(shader.get_rid(),u.name)
        if value is Vector3:
            value = values(value)
        if value is Vector2:
            value = [value.x,value.y]
        if value is Vector4:
            value = [value.x,value.y,value.z,value.w]
        if value is Color:
            value = [value.r,value.g,value.b]
        if value != null and not value is Object:
            uniforms[u.name] = value
    materials.append({"code":shader.code,"uniforms":uniforms})
    return sources.size()-1

func intersects(box: AABB):
    for planes in volumes:
        var inside := true
        for plane in planes:
            if plane.distance_to(box.get_support(-plane.normal)) > 0.01:
                inside = false
                break
        if inside:
            return true
    return false

func collect(source):
    if not source.is_visible_in_tree():
        return
    if source is MeshInstance3D and source.mesh != null and (source.layers & 1):
        add_mesh(source, source.mesh, null)
    if source is MultiMeshInstance3D and source.multimesh != null:
        add_mesh(source, source.multimesh.mesh, source.multimesh)
    for node in source.get_children():
        if node is Node3D:
            collect(node)

func add_mesh(node, mesh: Mesh, instances):
    var pose: Transform3D = node.global_transform
    if not intersects(pose * node.get_aabb()):
        return
    assert(pose.basis.is_equal_approx(Basis.IDENTITY))
    var copy: GeometryInstance3D
    if instances != null:
        copy = MultiMeshInstance3D.new()
        copy.multimesh = instances
    else:
        copy = MeshInstance3D.new()
        copy.mesh = mesh
    copy.material_override = node.material_override
    copy.layers = 2
    copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    copy.ignore_occlusion_culling = true
    copy.extra_cull_margin = 8192.0
    copy.transform = pose
    root.add_child(copy)
    for s in mesh.get_surface_count():
        var m = node.material_override if node.material_override != null else mesh.surface_get_material(s)
        var arrays := mesh.surface_get_arrays(s)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
        var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        assert(vertices.size()==uv.size() and uv.size()==colors.size() and not indices.is_empty())
        var count: int = 0 if instances == null else instances.instance_count
        surfaces.append([material_index(m),values(pose.origin),vertices.size(),indices.size(),count])
        triangles += int(indices.size()/3)*maxi(1,count)
        binary.store_buffer(vertices.to_byte_array())
        binary.store_buffer(uv.to_byte_array())
        binary.store_buffer(colors.to_byte_array())
        binary.store_buffer(indices.to_byte_array())
        if instances != null:
            binary.store_buffer(instances.buffer.to_byte_array())

func run():
    if not "/web/dist/bench-" in OS.get_user_data_dir().replace("\\","/") or DisplayServer.get_name()=="headless":
        fail("Use native.ps1 com perfil descartável e GPU")
        return
    DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    RenderingServer.render_loop_enabled = false
    var meta := {"version":1,"mode":1,"seed":SEED,"biome_layout":2,"biome_scale":1.0,
        "render_distance":16,"difficulty":1,"time_of_day":0.386,"name":"Benchmark",
        "player":{"pos":[8.5,94.0,8.5],"yaw":0.0,"pitch":-0.19,"flying":true}}
    if not root.get_node("SaveManager").save_meta("Benchmark",meta) or not root.get_node("Game").start_world("Benchmark"):
        fail("Não foi possível iniciar o cenário")
        return
    await scene_changed
    var game = current_scene
    var until := Time.get_ticks_msec()+65000
    while not game.started and Time.get_ticks_msec()<until:
        OS.delay_msec(2)
        await process_frame
    if not game.started:
        fail("Mundo incompleto")
        return
    game.sky.running = false
    var w = game.world
    var d = game.distant_surface
    var ready := false
    var ticks := 0
    while Time.get_ticks_msec()<until:
        OS.delay_msec(2)
        await process_frame
        ticks += 1
        # Malhas atrás da câmera permanecem na RAM por projeto.
        if ticks>150 and d._settled and d._jobs.is_empty() and w._task_ids.is_empty() and w._mesh_queue.is_empty() and w._pending_gen.is_empty() and (not w._uploads_dirty or w._mesh_uploads.is_empty()) and d.draw_count()==d._wanted.size():
            ready = true
            break
    print("Mapa ",w.seed_value," ",d.draw_count(),"/",d._wanted.size()," camera ",d.camera.global_transform," fov ",d.camera.fov," viewport ",root.size," MSAA ",root.msaa_3d)
    if not ready or w.seed_value!=SEED or w.render_distance!=16 or root.size!=Vector2i(1920,1080) or root.msaa_3d!=Viewport.MSAA_4X or Engine.max_fps!=0:
        print("ready ",ready," cap ",Engine.max_fps," ativos ",w.render_distance," filas ",[w._task_ids.size(),w._pending_gen.size(),w._mesh_queue.size(),w._mesh_uploads.size(),w._uploads_dirty])
        fail("Configuração ou carregamento diferente do esperado")
        return
    paused = true
    var original: Camera3D = d.camera
    base = original.get_camera_transform()
    camera.fov = original.fov
    camera.near = original.near
    camera.far = original.far
    camera.keep_aspect = original.keep_aspect
    camera.cull_mask = 2
    camera.environment = Environment.new()
    camera.environment.background_mode = Environment.BG_COLOR
    camera.environment.background_color = Color("acd7f5")
    root.add_child(camera)
    camera.make_current()
    root.canvas_cull_mask = 0
    root.use_occlusion_culling = false
    for step in range(-6,7):
        set_angle(step*SWEEP/6.0)
        volumes.append(camera.get_frustum())
    set_angle(0.0)
    binary = FileAccess.open("user://scene.bin", FileAccess.WRITE)
    var atlas: Image = w.mat_opaque.get_shader_parameter("atlas").get_image()
    var texels := atlas.get_data()
    binary.store_buffer(texels)
    var mask: PackedByteArray = d._mask.get_data()
    binary.store_buffer(mask)
    while binary.get_position()%4:
        binary.store_8(0)
    collect(w)
    collect(d)
    binary.close()
    w.hide()
    d.hide()
    var config := {"seed":SEED,"pages":d.draw_count(),"chunks":w.render_distance,"frames":FRAMES,
        "warm":WARM,"sweep":SWEEP,"width":root.size.x,"height":root.size.y,
        "origin":values(base.origin),"basis":[values(base.basis.x),values(base.basis.y),values(base.basis.z)],
        "fov":camera.fov,"vertical":camera.keep_aspect==Camera3D.KEEP_HEIGHT,
        "near":camera.near,"far":camera.far,"atlas":[atlas.get_width(),atlas.get_height(),texels.size()],
        "mask":mask.size(),"materials":materials,"surfaces":surfaces,"triangles":triangles}
    print("Superfícies ",surfaces.size()," triângulos ",triangles," materiais ",materials.size()," atlas ",config.atlas)
    if surfaces.is_empty():
        fail("Cena vazia")
        return
    save_json("user://scene.json", config)
    RenderingServer.render_loop_enabled = true
    for i in WARM:
        await process_frame
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png("user://native.png")
    for i in 10:
        await RenderingServer.frame_post_draw
    for stage in 2:
        var last := Time.get_ticks_usec()
        var frames := []
        var counts := []
        for i in FRAMES:
            set_angle(0.0 if stage==0 else SWEEP*sin(TAU*i/FRAMES))
            await RenderingServer.frame_post_draw
            var now := Time.get_ticks_usec()
            frames.append((now-last)*0.001)
            last = now
            counts.append([Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
        samples.append({"ms":frames,"counts":counts})
        print("Etapa ",stage," FPS ",1000.0*FRAMES/frames.reduce(func(a,b):return a+b)," contagem ",counts.back())
    RenderingServer.render_loop_enabled = false
    save_json("user://native.json",{"gpu":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,"samples":samples})
    paused = false
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    quit()

func set_angle(yaw: float):
    camera.transform = Transform3D(Basis(Vector3.UP,yaw)*base.basis,base.origin)
