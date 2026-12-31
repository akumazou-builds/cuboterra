extends Node3D
## Mundo voxel: gerenciamento de chunks (dados + malhas), edição de blocos, raycast e persistência.
## A geração e a montagem dos arrays de malha rodam em threads de trabalho; a criação de recursos
## gráficos e a SceneTree são tocadas apenas na thread principal.

var main_thread_probe: Node
var contacts = preload("res://scripts/voxel/actor_contacts.gd").new()
const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Results = preload("res://scripts/voxel/chunk_results.gd")
const ChunkPriority = preload("res://scripts/voxel/chunk_priority.gd")
const GenJob = preload("res://scripts/voxel/gen_job.gd")
const MeshJob = preload("res://scripts/voxel/mesh_job.gd")
const Gen = preload("res://scripts/voxel/terrain_generator.gd")
const Shaders = preload("res://scripts/voxel/world_shaders.gd")
const Batches = preload("res://scripts/voxel/terrain_batches.gd")
var _batches := Batches.new()
var _batch_bytes := 0
var geometry_revision := 0
const Volume = preload("res://scripts/living/volume.gd")
var region_chunks := 0
var living := false
# Somente madeira colocada de lado tem metadados. O byte original continua
# valendo para drops, ferramentas, receitas e geração nos dois motores.
var wood_axes: Dictionary = {}
var _underground_band := 0
var _keep_casters := false

# A seção e seu oclusor compartilham a transformação e a vida útil. Uma
# edição substitui os dois juntos, inclusive ao abrir uma passagem na parede.
class TerrainSection extends MeshInstance3D:
    var blocker: OccluderInstance3D
    var opaque: Array
    var shadow_data: Array
    var water_data: Array
    var mesh_bytes := 0

    func update_occlusion(opaque, indices: PackedInt32Array) -> void:
        if indices.is_empty():
            if blocker != null:
                blocker.queue_free()
                blocker = null
            return
        var shape := ArrayOccluder3D.new()
        shape.set_arrays(opaque[0], indices)
        if blocker == null:
            blocker = OccluderInstance3D.new()
            add_child(blocker)
        blocker.occluder = shape


signal storage_warning(message: String)
signal solar_changed(direction: Vector3)
signal haze_changed(color: Vector3)
signal lighting_changed(level: float, tint: Vector3)
signal surface_changed(key: Vector2i)
signal surface_window_changed
signal simulation_deactivated(key: Vector2i)
signal simulation_activated(key: Vector2i)
signal block_changed(pos: Vector3i, old_id: int, new_id: int)

const DIRS4: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIRS6: Array = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

var seed_value: int = 0
var cave_layout := 0
## Formato em disco escolhido ao abrir o mundo; voxels em memória seguem bytes.
var _chunk_format := 1
var legacy_biomes := false
var biome_scale: float = 1.0
## Pasta do mundo em disco ("" = sem persistência, ex.: fundo do menu).
var world_dir: String = ""
var render_distance: int = 6
var use_ao: bool = true
var render_pace: int = 1
## Centro de carregamento (posição do jogador / câmera).
var focus: Vector3 = Vector3.ZERO
var generator: RefCounted = null
var chunks: Dictionary = {}
# Portões ativos da mina. Colisão e seleção, sem gravar blocos temporários.
var mine_barriers: Dictionary = {}
var mat_skin: ShaderMaterial
var mat_opaque: ShaderMaterial = null
var mat_trans: ShaderMaterial = null
var _reflecting_water := false

const FULL_DETAIL_RADIUS_SQUARED := 10
const KEEP_FULL_DETAIL_RADIUS_SQUARED := 17
const UPLOAD_MARGIN := 48.0
const WATER_TICK := 0.14
const GRAVITY_BLOCK_TICK := 0.10
const GRAVITY_BLOCK_BUDGET := 24
const WATER_UPDATES_PER_TICK := 128
const LAN_EDIT_LIMIT := 2048
const MAX_CHUNK_PINS := 4
const BIOME_COLUMNS_SAVE_KEY := "command_biome_columns_v1"
const BIOME_COLUMNS_MAX := 512
# Aditivo do manifesto normal; não altera os bytes CBT1/CBT2.
var _biome_columns: Dictionary = {}
var _biome_columns_count := 0

# Session-local leases. Parked data is intentionally outside chunks: no
# world query, collision, edit, simulation or distant visual sees it.
var _chunk_pins: Dictionary = {}
var _parked_chunk_data: Dictionary = {}

var _falling_blocks: Dictionary = {}
var _falling_elapsed: float = 0.0
var _resume_jobs: Array = []
var _water_pending: Dictionary = {}
var _water_elapsed: float = 0.0
var water_wash_wire := Callable()
var _solid_tbl: PackedByteArray = PackedByteArray()
var _pending_gen: Array = []
var chunk_priority := ChunkPriority.new()
var _queue_order_dirty: bool = true
var _generation_order_dirty := true
var _last_priority_revision: int = -1
var _mesh_queue: Array = []
var _mesh_uploads: Dictionary = {}
var _upload_candidates := {}
var _candidate_pose := Transform3D.IDENTITY
var _candidate_planes: Array[Plane] = []
var _pending_bytes := 0
var _occluder_tiles := PackedByteArray()
var _occlusion_view: Viewport
var _occlusion_allowed := false
var _sight := preload("res://scripts/voxel/section_visibility.gd").new()
var _reload_time := -2000
var _transparent_leaves := false
var _uploads_dirty := true
var _view_transform := Transform3D.IDENTITY
var _view_projection := Projection()
var _modified_chunks := {}
# Só uma cena LAN inicializa este estado, mesmo com snapshot vazio. Os
# chunks continuam vindo da seed; o journal do anfitrião é o único save.
const RamTerrainImage = preload("res://scripts/core/solo_snapshot_image.gd")
var _ram_terrain_image: RamTerrainImage
var _lan_overlay_enabled := false
var _lan_overlay: Dictionary = {}
var _lan_placed_count := 0
var _ready_count := 0
var _meshed_count := 0
var terrain_revision := 0
var _view_planes: Array[Plane] = []
var _results: RefCounted = null
var _result_buffer: Array = []
var _task_ids: Array = []
var _jobs: Dictionary = {}
var loading_error: String = ""
var startup_loading: bool = false


func set_startup_loading(on: bool) -> void:
    startup_loading = on
    _force_refresh = true


func _effective_distance() -> int:
    return 2 if startup_loading else render_distance
var _max_jobs: int = 3
var _gen_inflight: int = 0
var _mesh_inflight: int = 0
var _last_focus_chunk: Vector2i = Vector2i(1048576, 1048576)
var _force_refresh: bool = true
var _active: bool = false


func setup(p_seed: int, p_dir: String, p_render: int, p_ao: bool, biome_multiplier: float = 1.0,
        legacy_layout: bool = false, caves: int = 0, chunk_format: int = 1,
        silent_lakes_layout: int = 0, enchanter_layout: int = 0, farm_water_layout: int = 0) -> void:
    seed_value = p_seed
    _keep_casters = RenderingServer.get_current_rendering_driver_name()=="vulkan"
    world_dir = p_dir
    render_distance = clampi(p_render, 2, 16)
    use_ao = p_ao
    biome_scale = biome_multiplier
    cave_layout = caves
    _chunk_format = 2 if chunk_format == 2 else 1
    legacy_biomes = legacy_layout
    generator = Gen.new(p_seed, biome_scale, legacy_biomes, cave_layout,
        silent_lakes_layout if _chunk_format == 1 else 0, enchanter_layout if _chunk_format == 1 else 0,
        farm_water_layout if _chunk_format == 1 else 0)
    _results = Results.new()
    _solid_tbl = BlockDB.SOLID
    set_render_pace(Settings.render_pace)
    var tex: Texture2D = Atlas.get_texture()
    mat_opaque = Shaders.make_material(false, tex)
    mat_skin = mat_opaque.duplicate()
    mat_trans = Shaders.make_material(true, tex)
    if living:
        mat_trans.set_shader_parameter("living_world",true)
        mat_opaque.set_shader_parameter("living_world",true)
        var demo := OS.has_feature("demo") or "--demo" in OS.get_cmdline_user_args()
        mat_opaque.set_shader_parameter("demo_fill",demo and seed_value == 121126)
    Settings.changed.connect(set_visual_options)
    set_visual_options()
    _active = true


func enable_terrain_occlusion() -> void:
    _occlusion_view = get_viewport()
    _occluder_tiles = Atlas.opaque_tiles()
    _occlusion_allowed = true
    Atlas.get_texture().changed.connect(_check_occluder_tiles)


func _check_occluder_tiles() -> void:
    # Se o novo pacote abrir transparências, desativar o descarte até
    # restaurar o atlas ou reabrir o mundo com as novas texturas.
    _occlusion_allowed = Atlas.opaque_tiles() == _occluder_tiles
    if not _occlusion_allowed:
        _occlusion_view.use_occlusion_culling = false
    else:
        _update_occlusion_height()


# No voo alto o terreno quase não cobre a paisagem. Dois limiares evitam
# alternar o teste a cada quadro durante a subida ou a descida.
func _update_occlusion_height() -> void:
    var ch = chunks.get(_last_focus_chunk)
    if ch == null or ch.state != 1:
        return
    var active := _occlusion_view.use_occlusion_culling
    var needed: bool = focus.y - ch.ymax < (20.0 if active else 16.0)
    if active != needed:
        _occlusion_view.use_occlusion_culling = needed


func set_render_distance(n: int) -> void:
    var v: int = clampi(n, 2, 16)
    if v != render_distance:
        render_distance = v
        _force_refresh = true


func set_render_pace(level: int) -> void:
    render_pace = clampi(level, 0, 2)
    var worker_limits: Array[int] = [2, 4, 7]
    _max_jobs = clampi(OS.get_processor_count() - 1, 1, worker_limits[render_pace])


func set_visual_options() -> void:
    if living:
        preload("res://scripts/entities/cave_sculpt.gd").select_density(Settings.texture_size)
    mat_opaque.set_shader_parameter("visual_style",Settings.shader_quality)
    mat_skin.set_shader_parameter("visual_style",Settings.shader_quality)
    var reflect_water: bool = living and Settings.water_reflections and Settings.shader_quality > 0
    # A composição Vulkan consulta a geometria. Não sobrepor o espelho em tela.
    if Settings.ray_tracing:
        reflect_water = false
    if reflect_water != _reflecting_water:
        _reflecting_water = reflect_water
        # A variante econômica dispensa as cópias de cor e de profundidade.
        mat_trans.shader.code = Shaders.water_shader(reflect_water)
    mat_trans.set_shader_parameter("hardware_reflections",Settings.ray_tracing)
    mat_trans.set_shader_parameter("visual_style",Settings.shader_quality)
    mat_trans.set_shader_parameter("animate_water", Settings.animate_water)
    for terrain in [mat_opaque,mat_skin,mat_trans]:
        terrain.set_shader_parameter("horizon_end",Settings.horizon_end)
    mat_opaque.set_shader_parameter("leaf_wind", Settings.leaf_wind)
    mat_opaque.set_shader_parameter("canopy_light", Settings.canopy_light)
    if _transparent_leaves == Settings.transparent_leaves:
        return
    _transparent_leaves = Settings.transparent_leaves
    mat_opaque.set_shader_parameter("transparent_leaves", _transparent_leaves)
    # Refazer apenas o entorno com geometria completa, pelo orçamento normal.
    for key: Vector2i in chunks:
        var ch = chunks[key]
        if ch.state == 1 and _in_render_range(key) and not _want_surface_only(key, ch):
            ch.dirty_mask = Volume.ALL if living else 0xFF
            _try_queue_mesh(key)


var light_level := -1.0
var _last_tint := Vector3.ZERO


var haze_color := Vector3(0.63,0.79,0.95)


func set_haze(color: Vector3) -> void:
    haze_color = color
    for material in [mat_opaque,mat_trans,mat_skin]:
        material.set_shader_parameter("haze_color",color)
    haze_changed.emit(color)


func set_lighting(daylight: float, sky_tint: Vector3) -> void:
    if light_level == daylight and _last_tint == sky_tint:
        return
    light_level = daylight
    _last_tint = sky_tint
    lighting_changed.emit(daylight, sky_tint)
    for m in [mat_opaque, mat_trans, mat_skin]:
        m.set_shader_parameter("daylight", daylight)
        m.set_shader_parameter("sky_tint", sky_tint)


func _process(delta: float) -> void:
    if not _active:
        return
    var probe := main_thread_probe
    var start := Time.get_ticks_usec() if probe != null else 0
    _update_chunk_set()
    if _occlusion_allowed:
        _update_occlusion_height()
    if not _task_ids.is_empty() or not _result_buffer.is_empty():
        _reap_tasks()
        _integrate_results([1000, 2200, 3800][render_pace])
    var integrated := Time.get_ticks_usec() if probe != null else 0
    if not _mesh_uploads.is_empty() or not _mesh_queue.is_empty() or not _pending_gen.is_empty():
        _refresh_view()
        if _uploads_dirty and not _mesh_uploads.is_empty():
            _upload_visible_meshes()
    var uploaded := Time.get_ticks_usec() if probe != null else 0
    var simulated := uploaded
    if _active:
        if not _lan_overlay_enabled:
            if not _resume_jobs.is_empty():
                _resume_simulation()
            _update_water(delta)
            _update_falling_blocks(delta)
        if probe != null:
            simulated = Time.get_ticks_usec()
        if not _pending_gen.is_empty() or not _mesh_queue.is_empty():
            _dispatch_jobs()
    if _occlusion_view!=null:
        var view := _occlusion_view.get_camera_3d()
        if view:
            _sight.update(view.get_camera_transform().origin,_occlusion_allowed)
    if probe != null and main_thread_probe == probe:
        probe.record_frame(start, integrated, uploaded, simulated, Time.get_ticks_usec())
    if not _batches.dirty.is_empty() and (not _uploads_dirty or _mesh_uploads.is_empty()):
        _batches.flush(self,_collect_batch,mat_opaque,16)


func visibility_stats() -> Dictionary:
    return {"sections":_sight.nodes.size(),"hidden":_sight.hidden}


# Recriar somente a imagem. Mantém a última malha até chegar a substituta,
# além dos blocos, do estado da simulação e dos dados do jogador.
func refresh_terrain() -> bool:
    var now := Time.get_ticks_msec()
    if not _active or now-_reload_time<1500:
        return false
    _reload_time = now
    _refresh_view()
    for key: Vector2i in chunks:
        var ch = chunks[key]
        if ch.state==1 and _in_render_range(key):
            ch.dirty_mask = Volume.ALL if living else 0xFF
            _try_queue_mesh(key)
    return true


func batches_ready() -> bool:
    return _batches.dirty.is_empty()


func _collect_batch(key: Vector2i, parts: Array) -> void:
    var ch = chunks.get(key)
    if ch == null or not ch.surface_only or ch.root == null or not ch.root.visible:
        return
    for section: TerrainSection in ch.section_nodes:
        if section != null and section.mesh_bytes > 0:
            parts.append(Batches.Part.new(section,ch.root.position+section.position,section.opaque))


func _refresh_view() -> void:
    var camera := get_viewport().get_camera_3d()
    if camera == null:
        if not _view_planes.is_empty():
            _view_planes.clear()
            _candidate_planes = []
            chunk_priority.set_view(Vector3.ZERO)
            _uploads_dirty = true
        return
    var pose := camera.get_camera_transform()
    var projection := camera.get_camera_projection()
    if not _view_planes.is_empty() and projection == _view_projection:
        if pose == _view_transform:
            return
        if not _uploads_dirty and _pending_gen.is_empty() and _mesh_queue.is_empty() and _within_view_margin(pose, _view_transform, 3.0):
            return
    else:
        _candidate_planes = []
    _view_transform = pose
    chunk_priority.set_view(-pose.basis.z)
    _view_projection = projection
    _view_planes = camera.get_frustum()
    _uploads_dirty = true


## A fila em RAM pode conter centenas de chunks atrás do jogador. A caixa de
## _chunk_in_view já reserva 8 blocos em XZ e 4 em Y. Reusar os planos enquanto
## até o ponto mais distante se deslocar menos de 3 blocos no espaço da câmera.
func _within_view_margin(pose: Transform3D, previous: Transform3D, margin: float) -> bool:
    var shift := pose.origin.distance_to(previous.origin)
    if shift >= margin:
        return false
    var center := Vector3(_last_focus_chunk.x * 16 + 8, 64, _last_focus_chunk.y * 16 + 8)
    var reach := pose.origin.distance_to(center) + Vector2((render_distance + 2) * 16, 68).length()
    # Para duas rotações, a soma dos quadrados das diferenças entre os
    # três eixos vale duas vezes a corda ao quadrado, mesmo em giros mínimos.
    var old := previous.basis
    var chord_squared := 0.5 * (pose.basis.x.distance_squared_to(old.x)
        + pose.basis.y.distance_squared_to(old.y) + pose.basis.z.distance_squared_to(old.z))
    return shift + sqrt(chord_squared) * reach < margin


func _exit_tree() -> void:
    if _occlusion_view != null:
        _occlusion_view.use_occlusion_culling = false
        Atlas.get_texture().changed.disconnect(_check_occluder_tiles)
    if _results != null:
        _results.cancelled = true
    for id in _task_ids:
        WorkerThreadPool.wait_for_task_completion(id)
    _task_ids.clear()
    _jobs.clear()


# ------------------------------------------------------------------ carregamento de chunks

func _update_chunk_set() -> void:
    var fc := Vector2i(floori(focus.x) >> 4, floori(focus.z) >> 4)
    if living:
        var band := 2 if focus.y < -64.0 else (1 if focus.y < 64.0 else 0)
        if band != _underground_band:
            _underground_band = band
            for dz in range(-5,6):
                for dx in range(-5,6):
                    var key := fc+Vector2i(dx,dz)
                    var near_chunk = chunks.get(key)
                    if near_chunk != null and near_chunk.meshed and not near_chunk.surface_only:
                        near_chunk.dirty_mask |= 0xffff
                        _try_queue_mesh(key)
    if fc == _last_focus_chunk and not _force_refresh:
        return
    _uploads_dirty = true
    _candidate_planes = []
    _last_focus_chunk = fc
    surface_window_changed.emit()
    _force_refresh = false
    var gen_r: int = _effective_distance() + 1
    var r2: int = gen_r * gen_r + 1
    var activate_pins: Array[Vector2i] = []
    for dz in range(-gen_r, gen_r + 1):
        for dx in range(-gen_r, gen_r + 1):
            if dx * dx + dz * dz > r2:
                continue
            var key := Vector2i(fc.x + dx, fc.y + dz)
            if not chunks.has(key):
                chunks[key] = Chunk.new(key.x, key.y)
                if _parked_chunk_data.has(key):
                    activate_pins.append(key)
                else:
                    _pending_gen.append(key)
    for key in activate_pins:
        var data = _parked_chunk_data[key]
        _parked_chunk_data.erase(key)
        # Fresh live instance: stale mesh results still refer to the old one.
        _publish_chunk_data(key, chunks[key], data)
    var ur: int = gen_r + 2
    var ur2: int = ur * ur
    var to_remove: Array = []
    for key2 in chunks:
        var k: Vector2i = key2
        var d: Vector2i = k - fc
        if d.x * d.x + d.y * d.y > ur2:
            to_remove.append(k)
    for k2 in to_remove:
        _unload_chunk(k2)
    # Sem essa compactação, chaves distantes acumulam no fim da fila quando
    # o jogador avança mais depressa que a geração ou alterna teletransportes.
    if not to_remove.is_empty() and not _pending_gen.is_empty():
        _pending_gen = _pending_gen.filter(func(p: Vector2i): return chunks.has(p))
    for key: Vector2i in chunks:
        var ch = chunks[key]
        if ch.root != null:
            var show_chunk: bool = ch.surface_ready and _in_render_range(key)
            if ch.root.visible != show_chunk:
                _batches.invalidate(key)
                ch.root.visible = show_chunk
        _update_simulation(ch, key)
        _try_queue_mesh(key)
    _generation_order_dirty = true
    _mesh_queue = _mesh_queue.filter(_in_render_range)
    _queue_order_dirty = true


func _unload_chunk(key: Vector2i) -> void:
    var ch = chunks.get(key)
    if ch == null:
        return
    if not _lan_overlay_enabled and ch.modified and world_dir != "" and ch.state == 1:
        if not _write_chunk(ch):
            storage_warning.emit(tr("Falha ao salvar o terreno %s. Alterações mantidas em memória.") % key)
            return
    if ch.root != null:
        _batches.invalidate(key)
        for section: TerrainSection in ch.section_nodes:
            if section != null:
                _batch_bytes -= section.mesh_bytes
        geometry_revision += 1
        if not ch.surface_only:
            _sight.drop_column(key,ch.section_nodes.size(),int(Volume.LOW/16.0) if living else 0)
        ch.root.queue_free()
    if ch.simulating:
        ch.simulating = false
        simulation_deactivated.emit(key)
    _modified_chunks.erase(key)
    if ch.state == 1:
        _ready_count -= 1
        terrain_revision += 1
    if ch.meshed:
        _meshed_count -= 1
    chunks.erase(key)
    _mesh_queue.erase(key)
    _drop_upload(key)
    if _chunk_pins.has(key) and ch.state == 1 and ch.storage_error == OK:
        ch.root = null
        ch.section_nodes.fill(null)
        ch.modified = false
        _parked_chunk_data[key] = ch


func chunk_pins() -> Array:
    return _chunk_pins.keys()


func has_chunk_pin(key: Vector2i) -> bool:
    return _chunk_pins.has(key)


func chunk_pin_parked(key: Vector2i) -> bool:
    return _parked_chunk_data.has(key)


func add_chunk_pins(keys: Array[Vector2i]) -> int:
    if world_dir.is_empty() or _lan_overlay_enabled:
        return -1
    if keys.size() > MAX_CHUNK_PINS:
        return -2
    var fresh: Array[Vector2i] = []
    for key in keys:
        if _chunk_pins.has(key) or key in fresh:
            continue
        var ch = chunks.get(key)
        if ch == null or ch.state != 1 or ch.storage_error != OK:
            return -1
        fresh.append(key)
    if fresh.size() + _chunk_pins.size() > MAX_CHUNK_PINS:
        return -2
    for key in fresh:
        _chunk_pins[key] = true
    return fresh.size()


func remove_chunk_pins(keys: Array[Vector2i]) -> int:
    var removed := 0
    for key in keys:
        if _chunk_pins.erase(key):
            _parked_chunk_data.erase(key)
            removed += 1
    return removed


func tracked_bytes() -> int:
    # Volume de blocos, três alturas e bioma por coluna, mais malhas na fila.
    var extra := Volume.COUNT*4096+2048 if living else 0
    return (_ready_count + _parked_chunk_data.size()) * (Chunk.VOLUME + 4 * Chunk.SIZE * Chunk.SIZE + extra) + _pending_bytes + _batch_bytes


func _neighbors_ready(key: Vector2i) -> bool:
    for d in DIRS4:
        var dd: Vector2i = d
        var n = chunks.get(key + dd)
        if n == null or n.state != 1:
            return false
    return true


func _in_render_range(key: Vector2i) -> bool:
    var radius: int = _effective_distance()
    return (key - _last_focus_chunk).length_squared() <= radius * radius + 1


func is_simulation_active(wx: int, wz: int) -> bool:
    var ch = chunks.get(Vector2i(wx >> 4, wz >> 4))
    return ch != null and ch.simulating


func _update_simulation(ch, key: Vector2i) -> void:
    var should_simulate: bool = world_dir != "" and ch.state == 1 and ch.storage_error == OK and not startup_loading and _in_render_range(key)
    if should_simulate and not ch.simulating:
        ch.simulating = true
        if not _lan_overlay_enabled:
            _queue_loaded_simulation(ch)
        simulation_activated.emit(key)
    elif not should_simulate and ch.simulating:
        ch.simulating = false
        simulation_deactivated.emit(key)


func has_surface_uploaded(key: Vector2i) -> bool:
    var ch = chunks.get(key)
    return ch != null and ch.surface_ready and _in_render_range(key)


func _want_surface_only(key: Vector2i, chunk) -> bool:
    var radius_squared: int = FULL_DETAIL_RADIUS_SQUARED
    if chunk.meshed and not chunk.surface_only:
        radius_squared = KEEP_FULL_DETAIL_RADIUS_SQUARED
    return (key - _last_focus_chunk).length_squared() > radius_squared


func _try_queue_mesh(key: Vector2i) -> void:
    var ch = chunks.get(key)
    if ch == null or ch.state != 1 or ch.root == null or ch.meshing:
        return
    if not _in_render_range(key):
        return
    var needs_full_remesh: bool = not ch.meshed or ch.surface_only != _want_surface_only(key, ch)
    # Chunks limpos no mesmo nível de detalhe não precisam consultar os vizinhos.
    if ch.dirty_mask == 0 and not needs_full_remesh:
        return
    if not _neighbors_ready(key):
        return
    if needs_full_remesh:
        ch.dirty_mask = Volume.ALL if living else 0xFF
    if not _mesh_queue.has(key):
        _mesh_queue.append(key)
        _queue_order_dirty = true


## Testa a caixa inteira do chunk contra os seis planos. A margem antecipa giros da câmera.
func _chunk_in_view(key: Vector2i, ymax: int, planes: Array[Plane], margin := 0.0) -> bool:
    var low := Volume.LOW if living and focus.y<64 else 0
    var high := ymax
    if living:
        var chunk = chunks.get(key)
        high = chunk.living.highest if chunk != null and chunk.living != null else Volume.HIGH
    var half_height: float = float(high-low+1) * 0.5
    var center := Vector3(float(key.x * 16 + 8), low+half_height, float(key.y * 16 + 8))
    var half_size := Vector3(16.0, half_height + 4.0, 16.0)
    for plane in planes:
        if plane.distance_to(center) > plane.normal.abs().dot(half_size) + margin:
            return false
    return true


func _order_jobs() -> void:
    var changed := _last_priority_revision != chunk_priority.revision
    if changed or _generation_order_dirty:
        _sort_chunks(_pending_gen)
        _generation_order_dirty = false
    if changed or _queue_order_dirty:
        _sort_chunks(_mesh_queue)
        _queue_order_dirty = false
    _last_priority_revision = chunk_priority.revision


func _sort_chunks(queue: Array) -> void:
    if queue.size() < 2:
        return
    var scores := {}
    for key: Vector2i in queue:
        scores[key] = chunk_priority.chunk_score(key - _last_focus_chunk)
    queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return scores[a] > scores[b])


func _dispatch_jobs() -> void:
    if _gen_inflight + _mesh_inflight >= _max_jobs:
        return
    _order_jobs()
    var cursor := 0
    while _gen_inflight + _mesh_inflight < _max_jobs:
        while not _pending_gen.is_empty():
            var pending = chunks.get(_pending_gen.front())
            if pending != null and pending.state == 0 and not pending.requested:
                break
            _pending_gen.pop_front()
        # Os candidatos anteriores continuam fora da vista durante este lote.
        var next_mesh := _next_visible_mesh(cursor)
        cursor = _mesh_queue.size() if next_mesh < 0 else next_mesh
        if next_mesh >= 0 and (_pending_gen.is_empty() or chunk_priority.chunk_level(_mesh_queue[next_mesh] - _last_focus_chunk) >= chunk_priority.chunk_level(_pending_gen.front() - _last_focus_chunk)):
            var key: Vector2i = _mesh_queue.pop_at(next_mesh)
            _start_mesh_job(key)
        elif not _pending_gen.is_empty():
            var key: Vector2i = _pending_gen.pop_front()
            _start_gen_job(key, chunks[key])
        elif not _mesh_queue.is_empty():
            var key: Vector2i = _mesh_queue.pop_front()
            _start_mesh_job(key)
        else:
            break


func _next_visible_mesh(index: int) -> int:
    while index < _mesh_queue.size():
        var key: Vector2i = _mesh_queue[index]
        var ch = chunks.get(key)
        if ch == null or not _in_render_range(key):
            _mesh_queue.remove_at(index)
            continue
        var offset := key - _last_focus_chunk
        if not _want_surface_only(key, ch) or _chunk_in_view(key, ch.ymax, _view_planes) \
                or (offset.length_squared() <= 36 and chunk_priority.on_route(offset)):
            return index
        index += 1
    return -1


# Reservar a fila rápida do pool para o início, o entorno imediato e a imagem atual.
# O trabalho antecipado atrás da câmera continua na fila normal junto do horizonte.
func _urgent(key: Vector2i, ymax: int) -> bool:
    var offset := key - _last_focus_chunk
    if startup_loading or offset.length_squared() <= FULL_DETAIL_RADIUS_SQUARED:
        return true
    return not _view_planes.is_empty() and _in_render_range(key) and _chunk_in_view(key,ymax,_view_planes)


## Optional static base for offline QA, not a public/hosted session API.
## Require an empty storage path and the existing non-saving overlay lane.
func install_ram_terrain_image(image: RamTerrainImage) -> bool:
    if image == null or _ram_terrain_image != null or not _lan_overlay_enabled or world_dir != "" \
            or generator == null or not chunks.is_empty() or not _task_ids.is_empty() or _chunk_format != 1:
        return false
    var meta: Variant = JSON.parse_string(image.manifest_bytes().get_string_from_utf8())
    # Native saved cells are exact. Fresh cells require the original generator
    # recipe; biome-column edits are deliberately unsupported in this slice.
    if not meta is Dictionary or image.seed() != seed_value or meta.has(BIOME_COLUMNS_SAVE_KEY) \
            or meta.get("biome_scale", 1.0) != biome_scale or typeof(meta.get("biome_layout", 1)) not in [TYPE_INT, TYPE_FLOAT] \
            or (meta.get("biome_layout", 1) < 2) != legacy_biomes or meta.get("cave_layout", 0) != cave_layout \
            or meta.get("silent_lakes_layout", 0) != generator.silent_lakes_layout \
            or meta.get("enchanter_layout", 0) != generator.enchanter_layout \
            or meta.get("farm_water_layout", 0) != generator.farm_water_layout:
        return false
    _ram_terrain_image = image
    return true


func _start_gen_job(key: Vector2i, ch) -> void:
    ch.requested = true
    var job = GenJob.new()
    job.key = key
    job.chunk_id = ch.get_instance_id()
    job.seed_value = seed_value
    job.living = living
    job.region_chunks = region_chunks
    job.biome_scale = biome_scale
    job.cave_layout = cave_layout
    job.silent_lakes_layout = generator.silent_lakes_layout
    job.enchanter_layout = generator.enchanter_layout
    job.farm_water_layout = generator.farm_water_layout
    job.allow_cbt2 = _chunk_format == 2
    job.legacy_biomes = legacy_biomes
    job.world_dir = "" if _lan_overlay_enabled else world_dir
    if _ram_terrain_image != null and _ram_terrain_image.has_chunk(key):
        job.has_ram_chunk = true
        job.ram_blocks = _ram_terrain_image.chunk_blocks(key)
    job.results = _results
    _gen_inflight += 1
    var task_id: int = WorkerThreadPool.add_task(job.run, _urgent(key,127), "gerar_chunk")
    _jobs[task_id] = job
    _task_ids.append(task_id)


func _collect_torches(key: Vector2i) -> PackedInt32Array:
    var out := PackedInt32Array()
    var ox: int = key.x * 16
    var oz: int = key.y * 16
    for dz in range(-1, 2):
        for dx in range(-1, 2):
            var nch = chunks.get(Vector2i(key.x + dx, key.y + dz))
            if nch == null:
                continue
            for t in nch.torches:
                var p: Vector3i = t
                if p.x >= ox - 10 and p.x <= ox + 25 and p.z >= oz - 10 and p.z <= oz + 25:
                    out.append(p.x)
                    out.append(p.y)
                    out.append(p.z)
    return out


func _start_mesh_job(key: Vector2i) -> void:
    var ch = chunks.get(key)
    if ch == null or ch.state != 1 or ch.meshing or ch.dirty_mask == 0:
        return
    var nbs: Array = [ch]
    var offs: Array = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
    for o in offs:
        var off: Vector2i = o
        var n = chunks.get(key + off)
        if n == null or n.state != 1:
            return
        nbs.append(n)
    var job = MeshJob.new()
    job.key = key
    job.chunk_id = ch.get_instance_id()
    job.surface_only = _want_surface_only(key, ch)
    if not wood_axes.is_empty():
        var axes: Dictionary = wood_axes.get(str(key),{})
        for cell in axes:
            job.wood_axes[int(cell)] = int(axes[cell])
    job.mask = ch.dirty_mask
    job.section_order = chunk_priority.section_order(focus.y, ch.ymax, job.surface_only)
    if living:
        job.floors = ch.living.floor_y
        job.focus_y = floori(focus.y)
    for n2 in nbs:
        if living:
            n2.living.shared = true
            job.blocks_n.append(n2.living.blocks)
            job.tops.append(n2.living.top)
        else:
            job.blocks_n.append(n2.blocks.duplicate())
        job.hard_n.append(n2.top_hard.duplicate())
        job.soft_n.append(n2.top_soft.duplicate())
    if not job.surface_only:
        # As quatro colunas diagonais fecham os cantos de rios entre chunks.
        for d in [Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(1,1)]:
            var diag = chunks.get(key+d)
            if diag == null or diag.state != 1:
                job.diagonals.append(PackedByteArray())
            elif living:
                diag.living.shared = true
                job.diagonals.append(diag.living.blocks)
            else:
                job.diagonals.append(diag.blocks)
    job.biomes = ch.biomes.duplicate()
    job.biome_revision = ch.biome_revision
    if not job.surface_only:
        job.torches = _collect_torches(key)
        job.occluder_tiles = _occluder_tiles
        job.transparent_leaves = _transparent_leaves
    job.ymax = ch.ymax
    job.use_ao = use_ao and not job.surface_only
    job.results = _results
    ch.meshing = true
    ch.meshing_mask = ch.dirty_mask
    ch.dirty_mask = 0
    _mesh_inflight += 1
    var task_id: int = WorkerThreadPool.add_task(job.run, _urgent(key,ch.ymax), "malha_chunk")
    _jobs[task_id] = job
    _task_ids.append(task_id)


func _reap_tasks() -> void:
    var i: int = 0
    while i < _task_ids.size():
        var id: int = _task_ids[i]
        if WorkerThreadPool.is_task_completed(id):
            WorkerThreadPool.wait_for_task_completion(id)
            var job = _jobs[id]
            if not job.finished:
                loading_error = tr("Falha no processamento do chunk %s") % str(job.key)
                push_error(loading_error)
                _active = false
            _jobs.erase(id)
            _task_ids.remove_at(i)
        else:
            i += 1


func _integrate_results(budget_us: int) -> void:
    _result_buffer.append_array(_results.take_all())
    var t0: int = Time.get_ticks_usec()
    while not _result_buffer.is_empty():
        var r: Dictionary = _result_buffer.pop_front()
        var rtype: int = r["type"]
        if rtype == 0:
            _apply_gen(r)
        else:
            _apply_mesh(r)
        if Time.get_ticks_usec() - t0 > budget_us:
            break


func _apply_gen(r: Dictionary) -> void:
    _gen_inflight = maxi(0, _gen_inflight - 1)
    var key: Vector2i = r["key"]
    var ch = chunks.get(key)
    if ch == null or ch.state != 0 or ch.get_instance_id() != int(r["chunk_id"]):
        return
    if r.get("invalid_ram", false):
        ch.storage_error = ERR_INVALID_DATA
        return # Fail closed: collision remains solid, no procedural substitute.
    _publish_chunk_data(key, ch, r["chunk"])


func _publish_chunk_data(key: Vector2i, ch, data) -> void:
    ch.storage_error = data.storage_error
    if ch.storage_error != OK:
        storage_warning.emit(tr("Trecho %s ilegível. Terreno provisório protegido contra edição.") % key)
    ch.blocks = data.blocks
    if living:
        ch.living = data.living
        ch.section_nodes.resize(Volume.COUNT)
    ch.top_hard = data.top_hard
    ch.top_soft = data.top_soft
    ch.top_occupied = data.top_occupied
    ch.biomes = data.biomes
    if _biome_columns.has(key):
        var overrides: Dictionary = _biome_columns[key]
        for index: int in overrides:
            ch.biomes[index] = overrides[index]
    ch.ymax = data.ymax
    ch.torches = data.torches
    ch.flowers = data.flowers
    ch.oak_root = data.oak_root
    ch.bee_homes = data.bee_homes
    ch.cherry_columns = data.cherry_columns
    ch.unstable = data.unstable
    ch.flowing = data.flowing
    ch.wet_edges = data.wet_edges
    ch.open_sources = data.open_sources
    if _lan_overlay_enabled:
        _replay_lan_chunk(key, ch)
    ch.state = 1
    _ready_count += 1
    terrain_revision += 1
    ch.modified = false
    _update_simulation(ch, key)
    var root := Node3D.new()
    root.name = "Chunk_%d_%d" % [key.x, key.y]
    root.position = Vector3(float(key.x * 16), 0.0, float(key.y * 16))
    root.visible = false
    add_child(root)
    ch.root = root
    _try_queue_mesh(key)
    for d in DIRS4:
        var dd: Vector2i = d
        _try_queue_mesh(key + dd)


func _apply_mesh(r: Dictionary) -> void:
    _mesh_inflight = maxi(0, _mesh_inflight - 1)
    var key: Vector2i = r["key"]
    var ch = chunks.get(key)
    if ch == null or ch.get_instance_id() != int(r["chunk_id"]):
        return
    ch.meshing = false
    if int(r.get("biome_revision", 0)) != ch.biome_revision:
        ch.dirty_mask = Volume.ALL if living else 0xFF
        _try_queue_mesh(key)
        return
    if _lan_overlay_enabled and (ch.dirty_mask & int(r["mask"])) != 0:
        # A cópia do worker é anterior a uma edição LAN. Não publique a
        # malha antiga sobre a colisão nova, inclusive na primeira exibição.
        ch.dirty_mask |= int(r["mask"])
        _try_queue_mesh(key)
        return
    var surface_only: bool = r["surface_only"]
    if ch.meshed and surface_only != _want_surface_only(key, ch):
        ch.dirty_mask |= int(r["mask"])
        _try_queue_mesh(key)
        return
    if not ch.meshed:
        _meshed_count += 1
    ch.meshed = true
    _uploads_dirty = true
    if ch.surface_only != surface_only:
        if surface_only:
            _sight.drop_column(key,ch.section_nodes.size(),int(Volume.LOW/16.0) if living else 0)
        _batches.invalidate(key)
    ch.surface_only = surface_only
    var pending: Dictionary = _mesh_uploads.get(key, {})
    for section in r["sections"]:
        var sy: int = section.sy
        if pending.has(sy):
            _pending_bytes -= int(pending[sy].bytes)
        if not surface_only and section.has("portals"):
            _sight.connect_section(Vector3i(ch.cx,sy+(int(Volume.LOW/16.0) if living else 0),ch.cz),section.portals)
        if section.o == null and section.t == null and ch.section_nodes[sy] == null:
            pending.erase(sy)
            continue
        var size: int = section.occlusion.size() * 4 if section.has("occlusion") else 0
        for data in [section.o, section.t]:
            if data != null:
                size += data[0].size() * 36 + data[3].size() * 4
        section.bytes = size
        _pending_bytes += size
        pending[sy] = section
    if pending.is_empty():
        _finish_surface(key, ch)
    else:
        _mesh_uploads[key] = pending
        if not _candidate_planes.is_empty() and _chunk_in_view(key, 127, _candidate_planes, UPLOAD_MARGIN):
            _upload_candidates[key] = true
    _try_queue_mesh(key)


func _drop_upload(key: Vector2i) -> void:
    _upload_candidates.erase(key)
    if _mesh_uploads.has(key):
        for section in _mesh_uploads[key].values():
            _pending_bytes -= int(section.bytes)
        _mesh_uploads.erase(key)


func _finish_surface(key: Vector2i, ch) -> void:
    _drop_upload(key)
    if not ch.surface_ready:
        ch.surface_ready = true
        ch.root.visible = _in_render_range(key)
        _batches.invalidate(key)
        surface_changed.emit(key)


# Num giro pequeno, retestar só as colunas que podem alcançar o campo de
# visão. Usar a altura máxima inclusive se o terreno mudar entre dois giros.
func _uploads_near_view() -> Dictionary:
    if startup_loading or _view_planes.is_empty() or _mesh_uploads.size() < 64:
        return _mesh_uploads
    if _candidate_planes.is_empty() or not _within_view_margin(_view_transform, _candidate_pose, UPLOAD_MARGIN):
        _upload_candidates.clear()
        for key: Vector2i in _mesh_uploads:
            if _in_render_range(key) and _chunk_in_view(key, 127, _view_planes, UPLOAD_MARGIN):
                _upload_candidates[key] = true
        _candidate_pose = _view_transform
        _candidate_planes = _view_planes
    return _upload_candidates


## Envia à GPU somente seções que podem entrar na imagem. O restante fica em RAM.
func _upload_visible_meshes() -> void:
    var section_budgets: Array[int] = [2, 5, 10]
    var budget: int = section_budgets[render_pace] + (4 if startup_loading else 0)
    # A máscara só troca o horizonte pela coluna completa. Selecionar no
    # máximo um chunk por vaga e terminar suas seções antes de abrir outro.
    var selected: Array[Vector2i] = []
    var scores := PackedInt32Array()
    var remaining := 0
    for key: Vector2i in _uploads_near_view():
        var ch = chunks.get(key)
        if ch == null or not _in_render_range(key):
            continue
        if not startup_loading and not _chunk_in_view(key, ch.ymax, _view_planes):
            continue
        remaining += _mesh_uploads[key].size()
        var score := chunk_priority.chunk_score(key - _last_focus_chunk)
        if scores.size() == budget:
            if score <= scores[0]:
                continue
            scores.remove_at(0)
            selected.pop_front()
        var at := scores.bsearch(score)
        scores.insert(at, score)
        selected.insert(at, key)
    _uploads_dirty = remaining > budget
    while budget > 0 and not selected.is_empty():
        var key: Vector2i = selected.pop_back()
        var ch = chunks[key]
        var pending: Dictionary = _mesh_uploads[key]
        var order := Volume.order(focus.y,ch.living.highest,ch.surface_only) if living else chunk_priority.section_order(focus.y, ch.ymax, ch.surface_only)
        for sy in order:
            if not pending.has(sy):
                continue
            _apply_section(ch, pending[sy])
            _pending_bytes -= int(pending[sy].bytes)
            pending.erase(sy)
            budget -= 1
            if budget == 0:
                break
        if pending.is_empty():
            _finish_surface(key, ch)


func _surface_from(data: Array, material: Material, mesh: ArrayMesh) -> void:
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = data[0]
    arrays[Mesh.ARRAY_TEX_UV] = data[1]
    arrays[Mesh.ARRAY_COLOR] = data[2]
    arrays[Mesh.ARRAY_INDEX] = data[3]
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    mesh.surface_set_material(mesh.get_surface_count() - 1, material)


func _apply_section(ch, sec: Dictionary) -> void:
    var sy: int = sec["sy"]
    var mi: TerrainSection = ch.section_nodes[sy]
    var o = sec["o"]
    var t = sec["t"]
    geometry_revision += 1
    _batches.invalidate(Vector2i(ch.cx,ch.cz))
    if mi != null:
        _batch_bytes -= mi.mesh_bytes
        mi.mesh_bytes = 0
        mi.opaque = []
    var section_pos := Vector3i(ch.cx,sy+(int(Volume.LOW/16.0) if living else 0),ch.cz)
    if o == null and t == null:
        if mi != null:
            _sight.track(section_pos,null)
            mi.queue_free()
            ch.section_nodes[sy] = null
        return
    var mesh := ArrayMesh.new()
    if o != null:
        _surface_from(o, mat_opaque, mesh)
    if t != null:
        _surface_from(t, mat_trans, mesh)
    if mi == null:
        mi = TerrainSection.new()
        mi.position = Vector3(0.0, float(sy * 16 + (Volume.LOW if living else 0)), 0.0)
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        ch.root.add_child(mi)
        ch.section_nodes[sy] = mi
    mi.mesh = mesh
    if not ch.surface_only:
        _sight.track(section_pos,mi)
    mi.shadow_data = [o[0],o[3],o[1],o[2]] if _keep_casters and o != null else []
    mi.water_data = []
    if _keep_casters and t != null:
        # Somente a lâmina superior participa de reflexos. Sem vidro ou
        # paredes laterais. Reutiliza posições dos quads já mesclados.
        var surfaces := PackedInt32Array()
        for start in range(0,t[0].size(),4):
            if t[2][start].a >= .7:
                continue
            var edge_a: Vector3 = t[0][start+1]-t[0][start]
            var edge_b: Vector3 = t[0][start+2]-t[0][start]
            if edge_a.cross(edge_b).y < -.5:
                surfaces.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
        if not surfaces.is_empty():
            mi.water_data = [t[0],surfaces]
    if ch.surface_only and o != null and t == null:
        mi.opaque = o
        mi.mesh_bytes = o[0].size()*36 + o[3].size()*4
        _batch_bytes += mi.mesh_bytes
    mi.update_occlusion(o, sec.get("occlusion", PackedInt32Array()))


# ------------------------------------------------------------------ acesso a blocos

func set_mine_barrier(cell: Vector3i, closed: bool) -> void:
    var ch = chunks.get(Vector2i(cell.x >> 4, cell.z >> 4))
    if closed:
        if ch != null and not mine_barriers.has(cell):
            mine_barriers[cell] = true
            ch.mine_barrier_count += 1
            terrain_revision += 1
    elif mine_barriers.erase(cell) and ch != null:
        ch.mine_barrier_count -= 1
        terrain_revision += 1


## Id do bloco; AIR fora da altura do mundo; -1 se o chunk ainda não está pronto.
func get_block(wx: int, wy: int, wz: int) -> int:
    if wy < (Volume.LOW if living else 0) or wy > (Volume.HIGH if living else 127):
        return Ids.AIR
    var ch = chunks.get(Vector2i(wx >> 4, wz >> 4))
    if ch == null or ch.state != 1:
        return -1
    if ch.mine_barrier_count > 0 and mine_barriers.has(Vector3i(wx, wy, wz)):
        return Ids.BEDROCK
    var i := (wx & 15) + ((wz & 15) << 4) + (wy << 8)
    return ch.living.blocks[i+Volume.OFFSET] if living else ch.blocks[i]


func build_height(y: int) -> bool:
    return y > Volume.LOW and y <= Volume.HIGH if living else y >= 1 and y <= 126


## Sólido para colisão. Chunks ainda não carregados contam como sólidos (ninguém entra no vazio).
func is_solid(wx: int, wy: int, wz: int) -> bool:
    if living:
        var block := get_block(wx,wy,wz)
        return block < 0 or _solid_tbl[block] == 1
    if wy < 0 or wy >= 128:
        return false
    var ch = chunks.get(Vector2i(wx >> 4, wz >> 4))
    if ch == null or ch.state != 1:
        return true
    if ch.mine_barrier_count > 0 and mine_barriers.has(Vector3i(wx, wy, wz)):
        return true
    return _solid_tbl[ch.blocks[(wx & 15) + ((wz & 15) << 4) + (wy << 8)]] == 1


func get_biome(wx: int, wz: int) -> int:
    var key := Vector2i(wx >> 4, wz >> 4)
    var index := (wx & 15) + ((wz & 15) << 4)
    var ch = chunks.get(key)
    if ch == null or ch.state != 1:
        if _biome_columns.has(key):
            var overrides: Dictionary = _biome_columns[key]
            if overrides.has(index):
                return int(overrides[index])
        if living and region_chunks>0:
            return Volume.Terrain.region_at(wx,wz,seed_value,region_chunks)
        return generator.column(wx, wz).y
    return ch.biomes[index]


func restore_biome_columns(raw: Variant) -> void:
    if not raw is Array or raw.size() > BIOME_COLUMNS_MAX:
        return
    for row: Variant in raw:
        if not row is Array or row.size() != 3:
            continue
        var bounds := [1000000, 1000000, Ids.BIOME_NAMES.size() - 1]
        var exact := true
        for i in 3:
            var n: Variant = row[i]
            if not (n is int or n is float) or not is_finite(float(n)) or absf(float(n)) > bounds[i] or float(n) != floorf(float(n)):
                exact = false
                break
        if not exact or int(row[2]) < 0:
            continue
        var x := int(row[0])
        var z := int(row[1])
        var key := Vector2i(x >> 4, z >> 4)
        var index := (x & 15) + ((z & 15) << 4)
        var values: Dictionary = _biome_columns.get_or_add(key, {})
        if not values.has(index):
            _biome_columns_count += 1
        values[index] = int(row[2])


func save_biome_columns() -> Array:
    var packed := []
    var keys := _biome_columns.keys()
    keys.sort()
    for key: Vector2i in keys:
        var values: Dictionary = _biome_columns[key]
        var ordered := values.keys()
        ordered.sort()
        for index: int in ordered:
            packed.append([(key.x << 4) + (index & 15), (key.y << 4) + (index >> 4), int(values[index])])
    return packed


func fill_biome_columns(lo: Vector2i, hi: Vector2i, biome: int, replace: int) -> int:
    if _lan_overlay_enabled or world_dir.is_empty() or lo.x > hi.x or lo.y > hi.y or (hi.x - lo.x + 1) * (hi.y - lo.y + 1) > 64:
        return -1
    if biome < 0 or biome >= Ids.BIOME_NAMES.size():
        return -1
    var pending := {}
    var next_count := _biome_columns_count
    var total := 0
    for x in range(lo.x, hi.x + 1):
        for z in range(lo.y, hi.y + 1):
            var key := Vector2i(x >> 4, z >> 4)
            var ch = chunks.get(key)
            if ch == null or ch.state != 1 or not ch.simulating or ch.storage_error != OK:
                return -1
            var index := (x & 15) + ((z & 15) << 4)
            var old: int = ch.biomes[index]
            if old == biome or (replace >= 0 and old != replace):
                continue
            var natural: int = generator.column(x, z).y
            var overrides: Dictionary = _biome_columns.get(key, {})
            var had := overrides.has(index)
            var keeping := biome != natural
            next_count += int(keeping) - int(had)
            var entries: Dictionary = pending.get_or_add(key, {})
            entries[index] = keeping
            total += 1
    if next_count > BIOME_COLUMNS_MAX:
        return -2
    for key: Vector2i in pending:
        var ch = chunks[key]
        var overrides: Dictionary = _biome_columns.get_or_add(key, {})
        for index: int in pending[key]:
            ch.biomes[index] = biome
            if pending[key][index]:
                overrides[index] = biome
            else:
                overrides.erase(index)
        if overrides.is_empty():
            _biome_columns.erase(key)
        ch.biome_revision += 1
        _drop_upload(key)
        ch.dirty_mask = Volume.ALL if living else 0xFF
        _try_queue_mesh(key)
    _biome_columns_count = next_count
    return total


var portable_light := Vector3.INF


func set_portable_light(at: Vector3) -> void:
    if portable_light == at:
        return
    portable_light = at
    var value := Vector4(at.x,at.y,at.z,1) if at.is_finite() else Vector4.ZERO
    mat_opaque.set_shader_parameter("portable",value)
    mat_skin.set_shader_parameter("portable",value)
    mat_trans.set_shader_parameter("portable",value)


# Apenas na tentativa de nascimento e no F3. Mesma queda radial da malha.
func local_light(cell: Vector3i) -> int:
    var level := sky_light(cell)
    return 9 if level == 9 else maxi(level, emitter_light(cell))


func sky_light(cell: Vector3i) -> int:
    if not sky_exposed(cell.x,cell.y,cell.z):
        return 1
    return clampi(1 + roundi(light_level * 8), 2, 9)


# O luar e a borda iluminada por uma tocha podem marcar 2 no F3.
# A tocha continua protegendo a célula mesmo quando o céu tem o mesmo nível.
func allows_hostile_light(cell: Vector3i, ceiling := 2) -> bool:
    return light_level >= 0.0 and sky_light(cell) <= ceiling and emitter_light(cell) == 1


func emitter_light(cell: Vector3i) -> int:
    var nearest := 100.0
    if portable_light.is_finite():
        nearest = minf(nearest,portable_light.distance_squared_to(Vector3(cell)+Vector3.ONE*.5))
    for x in range((cell.x-10)>>4,((cell.x+10)>>4)+1):
        for z in range((cell.z-10)>>4,((cell.z+10)>>4)+1):
            var chunk = chunks.get(Vector2i(x,z))
            if chunk!=null and chunk.state==1:
                for torch: Vector3i in chunk.torches:
                    nearest = minf(nearest,float(torch.distance_squared_to(cell)))
    # Dentro do raio de dez blocos ainda há contribuição, mesmo abaixo de meio nível.
    return maxi(2, 1 + roundi(8.0 * (1.0 - sqrt(nearest) * .1))) if nearest < 100.0 else 1


func hostile_spawn_y(wx: int, wz: int) -> int:
    var ch = chunks.get(Vector2i(wx >> 4, wz >> 4))
    if ch == null or ch.state != 1:
        return -1
    # A altura opaca já inclui coberturas. Não procurar outro piso sob o telhado.
    var y: int = ch.top_hard[(wx & 15) + ((wz & 15) << 4)]
    return y + 1 if hostile_floor(wx, y, wz) else -1


func hostile_floor(wx: int, y: int, wz: int) -> bool:
    if y < (Volume.LOW + 2 if living else 2) or y > (Volume.HIGH - 2 if living else 125):
        return false
    var floor_id: int = get_block(wx, y, wz)
    if floor_id not in [Ids.GRASS, Ids.DIRT, Ids.STONE, Ids.GRAVEL, Ids.SAND, Ids.SANDSTONE, Ids.SNOW, Ids.MYCELIUM]:
        return false
    if not is_solid(wx, y - 1, wz):
        return false
    for h in [y + 1, y + 2]:
        var id: int = get_block(wx, h, wz)
        if id != Ids.AIR and not Ids.is_grass_plant(id) and not Ids.is_petal(id):
            return false
    return true


func sky_exposed(wx: int, wy: int, wz: int) -> bool:
    var ch = chunks.get(Vector2i(wx >> 4, wz >> 4))
    if ch == null or ch.state != 1:
        return false
    return wy > ch.top_hard[(wx & 15) + ((wz & 15) << 4)]


## Instala o snapshot recebido/recuperado antes de iniciar o streaming.
## Cada grupo é x,y,z,id. AIR representa uma tábua já retirada, não escavação.
func apply_lan_edits(edits: PackedInt32Array) -> bool:
    if (_lan_overlay_enabled or not chunks.is_empty() or edits.size() % 4 != 0
            or edits.size() > LAN_EDIT_LIMIT * 4):
        return false
    var pending := {}
    var seen := {}
    var placed := 0
    for i in range(0, edits.size(), 4):
        var cell := Vector3i(edits[i], edits[i + 1], edits[i + 2])
        var id := edits[i + 3]
        if not _lan_valid_cell(cell) or id not in [Ids.AIR, Ids.PLANKS] or seen.has(cell):
            return false
        seen[cell] = true
        if id == Ids.PLANKS:
            var key := _lan_chunk_key(cell)
            var cells: Dictionary = pending.get(key, {})
            cells[_lan_block_index(cell)] = true
            pending[key] = cells
            placed += 1
    _lan_overlay = pending
    _lan_placed_count = placed
    _lan_overlay_enabled = true
    return true


func is_lan_cell_loaded(cell: Vector3i) -> bool:
    if not _lan_overlay_enabled or startup_loading or not _lan_valid_cell(cell):
        return false
    var key := _lan_chunk_key(cell)
    var ch = chunks.get(key)
    # O convidado persistente não tem pasta nem simulação de disco. O
    # alcance de edição exige dados prontos na região visível, não essa fila.
    return (ch != null and ch.state == 1 and ch.storage_error == OK
        and _in_render_range(key) and not mine_barriers.has(cell))


func is_lan_edit_at(cell: Vector3i) -> bool:
    if not _lan_overlay_enabled or not _lan_valid_cell(cell):
        return false
    var cells: Dictionary = _lan_overlay.get(_lan_chunk_key(cell), {})
    return cells.has(_lan_block_index(cell))


## Replica uma edição já autorizada, sem enfileirar simulação ou gravação CBT.
func apply_lan_edit(cell: Vector3i, id: int) -> bool:
    if not _lan_overlay_enabled or not _lan_valid_cell(cell) or id not in [Ids.AIR, Ids.PLANKS]:
        return false
    var key := _lan_chunk_key(cell)
    var index := _lan_block_index(cell)
    var cells: Dictionary = _lan_overlay.get(key, {})
    var was_placed := cells.has(index)
    if was_placed == (id == Ids.PLANKS):
        return true
    var ch = chunks.get(key)
    var loaded: bool = ch != null and ch.state == 1
    if loaded and (ch.storage_error != OK or mine_barriers.has(cell)
            or ch.blocks[index] != (Ids.PLANKS if was_placed else Ids.AIR)):
        return false
    if id == Ids.PLANKS:
        if _lan_placed_count >= LAN_EDIT_LIMIT:
            return false
        cells[index] = true
        _lan_overlay[key] = cells
        _lan_placed_count += 1
    else:
        cells.erase(index)
        if cells.is_empty():
            _lan_overlay.erase(key)
        _lan_placed_count -= 1
    if loaded:
        _refresh_lan_cell(ch, cell, index, id)
    return true


static func _lan_valid_cell(cell: Vector3i) -> bool:
    return cell.y >= 1 and cell.y < Chunk.HEIGHT


static func _lan_chunk_key(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 4, cell.z >> 4)


static func _lan_block_index(cell: Vector3i) -> int:
    return (cell.x & 15) + ((cell.z & 15) << 4) + (cell.y << 8)


func _replay_lan_chunk(key: Vector2i, ch) -> void:
    if not _lan_overlay.has(key) or ch.storage_error != OK:
        return
    var cells: Dictionary = _lan_overlay[key]
    var columns := {}
    var conflicts: Array[int] = []
    for index: int in cells:
        if ch.blocks[index] == Ids.AIR:
            ch.blocks[index] = Ids.PLANKS
            columns[index & 255] = true
        else:
            conflicts.append(index)
    # Mesmo que um snapshot inconsistente indique uma tábua natural, ela
    # nunca se torna editável. Só a seed decide se o local era ar.
    for index: int in conflicts:
        cells.erase(index)
    _lan_placed_count -= conflicts.size()
    if cells.is_empty():
        _lan_overlay.erase(key)
    for col: int in columns:
        ch._column_heights(col)
    if not columns.is_empty():
        ch._update_ymax()


func _refresh_lan_cell(ch, cell: Vector3i, index: int, id: int) -> void:
    var col := index & 255
    var before_hard: int = ch.top_hard[col]
    var before_soft: int = ch.top_soft[col]
    var lx := cell.x & 15
    var lz := cell.z & 15
    ch.blocks[index] = id
    ch.recompute_column(lx, lz)
    terrain_revision += 1
    _mark_edit(ch, lx, cell.y, lz)
    var after_hard: int = ch.top_hard[col]
    var after_soft: int = ch.top_soft[col]
    if before_hard != after_hard or before_soft != after_soft:
        var bottom := mini(mini(before_hard, after_hard), mini(before_soft, after_soft))
        var top := maxi(maxi(before_hard, after_hard), maxi(before_soft, after_soft))
        _mark_columns(ch, lx, lz, bottom >> 4, top >> 4)


## Troca um bloco e marca apenas as seções afetadas para nova malha.
## A cobrança opcional só acontece quando a edição já passou por todas as validações.
func set_block(wx: int, wy: int, wz: int, id: int, before_write: Callable = Callable(), wood_axis := 0) -> bool:
    if _lan_overlay_enabled or not BlockDB.is_valid(id):
        return false
    if wy < (Volume.LOW+1 if living else 0) or wy > (Volume.HIGH if living else 127):
        return false
    var key := Vector2i(wx >> 4, wz >> 4)
    var ch = chunks.get(key)
    if ch == null or ch.state != 1 or ch.storage_error != OK:
        return false
    if ch.mine_barrier_count > 0 and mine_barriers.has(Vector3i(wx, wy, wz)):
        return false
    var lx: int = wx & 15
    var lz: int = wz & 15
    var col: int = lx + (lz << 4)
    var i: int = col + (wy << 8)
    var old: int = ch.living.blocks[Volume.OFFSET+i] if living else ch.blocks[i]
    if id == Ids.CEMENT:
        if Ids.is_water(old):
            id = Ids.CONCRETE
        else:
            for d: Vector3i in DIRS6:
                if Ids.is_water(get_block(wx+d.x,wy+d.y,wz+d.z)):
                    id = Ids.CONCRETE
                    break
    elif Ids.is_water(id) and Ids.is_lava(old,wy):
        id = Ids.COBBLE
    elif Ids.is_water(id) and old == Ids.CEMENT:
        id = Ids.CONCRETE
    if old == id or (before_write.is_valid() and not before_write.call()):
        return false
    if wood_axis in [1,2] and id in Ids.ORIENTABLE_WOOD:
        wood_axes.get_or_add(str(key),{})[str(i)] = wood_axis
    elif not wood_axes.is_empty() and old in Ids.ORIENTABLE_WOOD:
        var axes: Dictionary = wood_axes.get(str(key),{})
        axes.erase(str(i))
        if axes.is_empty():
            wood_axes.erase(str(key))
    if living:
        ch.living.put(col,wy,id)
        if wy < 0 or wy >= 128:
            ch.modified = true
            terrain_revision += 1
            _modified_chunks[key] = true
            _mark_edit(ch,lx,wy,lz)
            var pos := Vector3i(wx,wy,wz)
            var hot := Ids.lava_emitter(pos)
            if BlockDB.EMIT[old] > 0 or BlockDB.EMIT[id] > 0 or (hot and (old == Ids.DEEP_LAVA or id == Ids.DEEP_LAVA)):
                ch.torches.erase(pos)
                if BlockDB.EMIT[id] > 0 or (hot and id == Ids.DEEP_LAVA):
                    ch.torches.append(pos)
                _mark_light_region(wx,wy,wz)
            ch.index_water(i, id)
            if old == Ids.WATER or id == Ids.WATER:
                ch.index_source(i)
            _queue_water_edit(pos,old,id)
            _queue_falling(pos)
            _queue_falling(pos+Vector3i.UP)
            _update_grass_pair(pos, old)
            block_changed.emit(pos,old,id)
            return true
    ch.blocks[i] = id
    if old in [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER,Ids.CHERRY_LEAVES] or id in [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER,Ids.CHERRY_LEAVES] or Ids.is_hive(old) or Ids.is_hive(id):
        ch.index_habitat(i)
    ch.index_cell(i)
    ch.index_cell(i+256)
    ch.modified = true
    terrain_revision += 1
    _modified_chunks[key] = true
    var oh: int = ch.top_hard[col]
    var os: int = ch.top_soft[col]
    ch.update_edited_column(lx, lz, wy, old, id)
    var nh: int = ch.top_hard[col]
    var ns: int = ch.top_soft[col]
    _mark_edit(ch, lx, wy, lz)
    if oh != nh or os != ns:
        var lo: int = mini(mini(oh, nh), mini(os, ns))
        var hi: int = maxi(maxi(oh, nh), maxi(os, ns))
        _mark_columns(ch, lx, lz, lo >> 4, hi >> 4)
    var wpos := Vector3i(wx, wy, wz)
    if BlockDB.EMIT[old] > 0:
        ch.torches.erase(wpos)
    if BlockDB.EMIT[id] > 0:
        ch.torches.append(wpos)
    if BlockDB.EMIT[old] > 0 or BlockDB.EMIT[id] > 0:
        _mark_light_region(wx, wy, wz)
    if world_dir != "":
        if old == Ids.WATER or id == Ids.WATER:
            ch.index_source(i)
        _queue_water_edit(wpos, old, id)
        _queue_falling(wpos)
        _queue_falling(wpos + Vector3i.UP)
    _update_grass_pair(wpos, old)
    if Ids.is_water(id):
        for d: Vector3i in DIRS6:
            var n := wpos + d
            if get_block(n.x,n.y,n.z) == Ids.CEMENT:
                set_block(n.x,n.y,n.z,Ids.CONCRETE)
    block_changed.emit(wpos, old, id)
    return true


func _update_grass_pair(p: Vector3i, old: int) -> void:
    if old == Ids.LONG_GRASS_TOP and get_block(p.x, p.y - 1, p.z) == Ids.LONG_GRASS:
        set_block(p.x, p.y - 1, p.z, Ids.AIR)
        return
    var above := get_block(p.x, p.y + 1, p.z)
    if (old == Ids.LONG_GRASS and above == Ids.LONG_GRASS_TOP) \
            or (above == Ids.LONG_GRASS and not supports(Ids.LONG_GRASS, p + Vector3i.UP)):
        set_block(p.x, p.y + 1, p.z, Ids.AIR)


func place_long_grass(pos: Vector3i) -> bool:
    if not build_height(pos.y) or not supports(Ids.LONG_GRASS, pos):
        return false
    var lower: int = get_block(pos.x, pos.y, pos.z)
    var upper: int = get_block(pos.x, pos.y + 1, pos.z)
    if (lower != Ids.AIR and lower != Ids.TALL_GRASS) or (upper != Ids.AIR and upper != Ids.TALL_GRASS):
        return false
    if not set_block(pos.x, pos.y, pos.z, Ids.LONG_GRASS):
        return false
    return set_block(pos.x, pos.y + 1, pos.z, Ids.LONG_GRASS_TOP)


func collision_height(x: int, y: int, z: int, front_z: float = -INF, front_x: float = -INF, width: float = 0.0) -> float:
    var id: int = get_block(x, y, z)
    if id >= Ids.TABLE:
        id = Ids.panel_base(id)
        if Ids.is_stair(id):
            var high := Ids.stair_direction(id)
            var edge := front_z if high.x == 0 else front_x
            if not is_finite(edge):
                return 1.0
            var middle := (z if high.x == 0 else x) + .5
            var upper := edge < middle if high.x + high.z < 0 else edge + width > middle
            return 1.0 if upper else .5
        if Ids.is_slab(id):
            return .5
        if id >= Ids.FLOORS and id < Ids.TURNED:
            return .125
        match id:
            Ids.SLAB, Ids.BENCH, Ids.BED, Ids.BED_END, Ids.BED_END+1, Ids.BED_END+2, Ids.BED_END+3:
                return 0.5
            Ids.TABLE:
                return 0.84
            Ids.TRAPDOOR:
                return 0.1875
    if id < 0 or _solid_tbl[id] != 0:
        return 1.0
    return Ids.layer_height(id)


## Altura da primeira superfície vista do céu, usada pela precipitação.
func column_top(wx: int, wz: int) -> int:
    var ch = chunks.get(Vector2i(wx >> 4, wz >> 4))
    if ch == null or ch.state != 1:
        return -1
    return ch.top_occupied[(wx & 15) + ((wz & 15) << 4)]


func water_contains(point: Vector3) -> bool:
    var cell := Vector3i(point.floor())
    var id: int = _water_block(cell)
    if not Ids.is_water(id):
        return false
    return point.y - floorf(point.y) < Ids.water_height(id) or Ids.is_water(_water_block(cell + Vector3i.UP))


## Velocidade da corrente em metros por segundo na altura consultada.
func water_current(point: Vector3) -> Vector3:
    if not water_contains(point):
        return Vector3.ZERO
    var cell := Vector3i(point.floor())
    var id: int = _water_block(cell)
    var level: int = Ids.water_distance(id)
    var flow := Vector3.ZERO
    for direction: Vector2i in DIRS4:
        var offset := Vector3i(direction.x, 0, direction.y)
        var neighbor: int = _water_block(cell + offset)
        if Ids.is_water(neighbor):
            flow += Vector3(offset) * float(Ids.water_distance(neighbor) - level)
        elif neighbor == Ids.AIR and Ids.is_water(_water_block(cell + offset + Vector3i.DOWN)):
            flow += Vector3(offset) * 2.0
    flow = flow.normalized() * 1.65 if flow.length_squared() > 0.01 else Vector3.ZERO
    if id == Ids.FLOW_FALLING and not is_solid(cell.x, cell.y - 1, cell.z):
        flow.y = -1.7
    return flow


func _water_block(pos: Vector3i) -> int:
    return get_block(pos.x, pos.y, pos.z)


func _queue_water_area(pos: Vector3i) -> void:
    for direction: Vector3i in DIRS6:
        _queue_water_cell(pos + direction)
    _queue_water_cell(pos)


func _queue_water_cell(pos: Vector3i) -> void:
    var id: int = _water_block(pos)
    if pos.y > (Volume.LOW if living else 0) and pos.y <= (Volume.HIGH if living else 127) \
            and (Ids.is_flowing_water(id) or Chunk.water_open(id)):
        _water_pending[pos] = true


func _queue_water_edit(pos: Vector3i, old: int, id: int) -> void:
    if Ids.is_water(old) or Ids.is_water(id):
        _queue_water_area(pos)
    for direction: Vector3i in DIRS6:
        var neighbor: Vector3i = pos + direction
        var adjacent := _water_block(neighbor)
        if adjacent == Ids.WATER and direction != Vector3i.DOWN:
            var ch = chunks[Vector2i(neighbor.x >> 4, neighbor.z >> 4)]
            ch.index_source((neighbor.x & 15) + ((neighbor.z & 15) << 4) + (neighbor.y << 8))
        if Ids.is_water(adjacent):
            _queue_water_area(neighbor)


func _queue_loaded_simulation(chunk) -> void:
    for i: int in chunk.unstable:
        _falling_blocks[chunk.world_cell(i)] = true
    _add_resume_job(chunk, chunk.flowing, false)
    _add_resume_job(chunk, chunk.open_sources, false)
    _add_resume_job(chunk, chunk.wet_edges, true)
    for d: Vector2i in DIRS4:
        var n = chunks.get(Vector2i(chunk.cx,chunk.cz) + d)
        if n != null and n.simulating:
            _add_resume_job(n, n.wet_edges, true, -d)

func _add_resume_job(ch, cells: Dictionary, edge: bool, toward := Vector2i.ZERO) -> void:
    if not cells.is_empty():
        _resume_jobs.append({"ch": weakref(ch), "cells":cells.keys(), "i":0, "edge":edge, "toward":toward})

func _resume_simulation() -> void:
    var end := Time.get_ticks_usec() + 400
    while not _resume_jobs.is_empty() and Time.get_ticks_usec() < end:
        var job: Dictionary = _resume_jobs.front()
        var ch = job.ch.get_ref()
        if ch == null or not ch.simulating or job.i >= job.cells.size():
            _resume_jobs.pop_front()
            continue
        var i: int = job.cells[job.i]
        job.i += 1
        var p: Vector3i = ch.world_cell(i)
        if not Ids.is_water(_water_block(p)):
            continue
        if not job.edge:
            _queue_water_area(p)
            continue
        # Um fluxo mantido na borda por falta do vizinho pode agora drenar.
        _queue_water_cell(p)
        # Só testa o voxel do outro lado da fronteira, nunca a coluna toda.
        for d: Vector2i in DIRS4:
            if job.toward != Vector2i.ZERO and d != job.toward:
                continue
            if ((i & 15) + d.x) in [-1,16] or (((i >> 4) & 15) + d.y) in [-1,16]:
                var adjacent := p + Vector3i(d.x,0,d.y)
                if get_block(adjacent.x,adjacent.y,adjacent.z)==Ids.CEMENT:
                    set_block(adjacent.x,adjacent.y,adjacent.z,Ids.CONCRETE)
                else:
                    _queue_water_cell(adjacent)

func _has_gravity(id: int) -> bool:
    return Chunk.falls(id)


func _queue_falling(pos: Vector3i) -> void:
    if pos.y > (Volume.LOW+1 if living else 1) and _has_gravity(get_block(pos.x, pos.y, pos.z)) and BlockDB.is_replaceable(get_block(pos.x, pos.y - 1, pos.z)):
        _falling_blocks[pos] = true


func _update_falling_blocks(delta: float) -> void:
    if startup_loading or _falling_blocks.is_empty():
        return
    _falling_elapsed += delta
    if _falling_elapsed < GRAVITY_BLOCK_TICK:
        return
    _falling_elapsed = 0.0
    var batch: Array[Vector3i] = []
    for pos: Vector3i in _falling_blocks:
        batch.append(pos)
        if batch.size() >= GRAVITY_BLOCK_BUDGET:
            break
    for pos in batch:
        _falling_blocks.erase(pos)
    # De baixo para cima para cada bloco avançar no máximo uma célula neste passo.
    batch.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y < b.y)
    for pos in batch:
        if not is_simulation_active(pos.x, pos.z):
            continue
        var id: int = get_block(pos.x, pos.y, pos.z)
        if _has_gravity(id) and BlockDB.is_replaceable(get_block(pos.x, pos.y - 1, pos.z)):
            if set_block(pos.x, pos.y - 1, pos.z, id):
                set_block(pos.x, pos.y, pos.z, Ids.AIR)


func _update_water(delta: float) -> void:
    if startup_loading or _water_pending.is_empty():
        return
    _water_elapsed += delta
    if _water_elapsed < WATER_TICK:
        return
    _water_elapsed = 0.0
    var batch: Array[Vector3i] = []
    for pos: Vector3i in _water_pending:
        batch.append(pos)
        if batch.size() >= WATER_UPDATES_PER_TICK:
            break
    for pos in batch:
        _water_pending.erase(pos)
    for pos in batch:
        _update_water_cell(pos)


func _update_water_cell(pos: Vector3i) -> void:
    if pos.y <= (Volume.LOW if living else 0) or pos.y > (Volume.HIGH if living else 127) or not is_simulation_active(pos.x, pos.z):
        return
    var current: int = _water_block(pos)
    if not Ids.is_flowing_water(current) and not Chunk.water_open(current):
        return
    if (current == Ids.SLAB or current == Ids.ENERGY_MODULE) \
            and (not water_wash_wire.is_valid() or not water_wash_wire.call(pos, current)):
        return
    var best: int = Ids.FLOW_LAST - Ids.FLOW_FIRST + 2
    var missing_neighbor: bool = false
    var sources := 0
    for direction: Vector2i in DIRS4:
        var neighbor: Vector3i = pos + Vector3i(direction.x, 0, direction.y)
        var neighbor_id: int = _water_block(neighbor)
        if neighbor_id < 0:
            missing_neighbor = true
        elif Ids.is_water(neighbor_id):
            if neighbor_id == Ids.WATER:
                sources += 1
            # Uma coluna de água parada também sustenta o rio no nível acima.
            # Antes, só o fundo sólido permitia fluxo lateral, deixando buracos.
            var support: int = _water_block(neighbor + Vector3i.DOWN)
            if Chunk.water_support(support):
                best = mini(best, Ids.water_distance(neighbor_id) + 1)
    # Duas fontes reais e suporte no destino regeneram a fonte, inclusive
    # dentro de rios profundos. Não promover corrente/queda a fonte por si só.
    # A regeneração vem antes da queda para restaurar o volume de baixo para cima.
    if sources >= 2 and Chunk.water_support(_water_block(pos + Vector3i.DOWN)):
        set_block(pos.x, pos.y, pos.z, Ids.WATER)
        return
    if Ids.is_water(_water_block(pos + Vector3i.UP)):
        set_block(pos.x, pos.y, pos.z, Ids.FLOW_FALLING)
        return
    if best <= Ids.FLOW_LAST - Ids.FLOW_FIRST + 1:
        set_block(pos.x, pos.y, pos.z, Ids.FLOW_FIRST + best - 1)
    elif Ids.is_flowing_water(current) and not missing_neighbor:
        set_block(pos.x, pos.y, pos.z, Ids.AIR)


func _mark_section(ch, sy: int) -> void:
    if living:
        sy += 16
    if sy < 0 or sy >= (Volume.COUNT if living else 8):
        return
    ch.dirty_mask |= (1 << sy)
    var key := Vector2i(ch.cx, ch.cz)
    if _lan_overlay_enabled:
        var waiting: Dictionary = _mesh_uploads.get(key, {})
        if waiting.has(sy):
            _pending_bytes -= int(waiting[sy].bytes)
            waiting.erase(sy)
            if waiting.is_empty():
                _drop_upload(key)
    if ch.meshed and not ch.meshing and not _mesh_queue.has(key):
        _mesh_queue.push_front(key)
        _queue_order_dirty = true


func _mark_range(key: Vector2i, s0: int, s1: int) -> void:
    var ch = chunks.get(key)
    if ch == null or ch.state != 1:
        return
    for s in range(maxi(s0, -16 if living else 0), mini(s1, 31 if living else 7) + 1):
        _mark_section(ch, s)


func _mark_columns(ch, lx: int, lz: int, s0: int, s1: int) -> void:
    var key := Vector2i(ch.cx, ch.cz)
    _mark_range(key, s0, s1)
    if (lx == 0 or lx == 15) and (lz == 0 or lz == 15):
        _mark_range(key+Vector2i(signi(lx-8),signi(lz-8)),s0,s1)
    if lx == 0:
        _mark_range(key + Vector2i(-1, 0), s0, s1)
    if lx == 15:
        _mark_range(key + Vector2i(1, 0), s0, s1)
    if lz == 0:
        _mark_range(key + Vector2i(0, -1), s0, s1)
    if lz == 15:
        _mark_range(key + Vector2i(0, 1), s0, s1)


func _mark_edit(ch, lx: int, wy: int, lz: int) -> void:
    var sy: int = wy >> 4
    var s0: int = sy
    var s1: int = sy
    if (wy & 15) == 0:
        s0 = sy - 1
    if (wy & 15) == 15:
        s1 = sy + 1
    _mark_columns(ch, lx, lz, s0, s1)


func _mark_light_region(wx: int, wy: int, wz: int) -> void:
    var s0: int = (wy - 10) >> 4
    var s1: int = (wy + 10) >> 4
    for cz in range((wz - 10) >> 4, ((wz + 10) >> 4) + 1):
        for cx in range((wx - 10) >> 4, ((wx + 10) >> 4) + 1):
            _mark_range(Vector2i(cx, cz), s0, s1)


# ------------------------------------------------------------------ consultas

## Raycast por voxels (Amanatides & Woo). Retorna {} ou {"pos","normal","id","dist"}.
func raycast(origin: Vector3, dir: Vector3, max_dist: float, combat: bool = false, collect_source: bool = false) -> Dictionary:
    var d: Vector3 = dir.normalized()
    var x: int = floori(origin.x)
    var y: int = floori(origin.y)
    var z: int = floori(origin.z)
    var step_x: int = 1 if d.x > 0.0 else -1
    var step_y: int = 1 if d.y > 0.0 else -1
    var step_z: int = 1 if d.z > 0.0 else -1
    var big: float = 1.0e30
    var t_delta_x: float = big
    var t_delta_y: float = big
    var t_delta_z: float = big
    var t_max_x: float = big
    var t_max_y: float = big
    var t_max_z: float = big
    if d.x != 0.0:
        t_delta_x = absf(1.0 / d.x)
        t_max_x = (float(x + (1 if d.x > 0.0 else 0)) - origin.x) / d.x
    if d.y != 0.0:
        t_delta_y = absf(1.0 / d.y)
        t_max_y = (float(y + (1 if d.y > 0.0 else 0)) - origin.y) / d.y
    if d.z != 0.0:
        t_delta_z = absf(1.0 / d.z)
        t_max_z = (float(z + (1 if d.z > 0.0 else 0)) - origin.z) / d.z
    var t: float = 0.0
    var nrm := Vector3i.ZERO
    var first: bool = true
    while t <= max_dist:
        var id: int = get_block(x, y, z)
        if id < 0:
            return {}
        if collect_source and id == Ids.WATER:
            return {"pos":Vector3i(x,y,z),"normal":nrm,"id":id,"dist":t}
        if id != Ids.AIR and not Ids.is_water(id) and not Ids.is_lava(id,y) and (not combat or BlockDB.SHAPE[id] != BlockDB.SHAPE_CROSS) and (not first or BlockDB.TOGGLE.has(id)):
            var cell := Vector3i(x, y, z)
            if not Ids.is_layer(id) and not Ids.is_grass_plant(id) and BlockDB.SHAPE[id] != BlockDB.SHAPE_DETAIL:
                return {"pos": cell, "normal": nrm, "id": id, "dist": t}
            var bounds: AABB = BlockDB.selection_box(id)
            bounds.position += Vector3(cell)
            var point = bounds.intersects_ray(origin, d)
            if point != null and (not first or not bounds.has_point(origin)):
                var distance: float = (point - origin).dot(d)
                if distance >= t - 0.0001 and distance <= max_dist:
                    return {"pos": cell, "normal": _box_normal(bounds, point), "id": id, "dist": distance}
        first = false
        if t_max_x < t_max_y and t_max_x < t_max_z:
            x += step_x
            t = t_max_x
            t_max_x += t_delta_x
            nrm = Vector3i(-step_x, 0, 0)
        elif t_max_y < t_max_z:
            y += step_y
            t = t_max_y
            t_max_y += t_delta_y
            nrm = Vector3i(0, -step_y, 0)
        else:
            z += step_z
            t = t_max_z
            t_max_z += t_delta_z
            nrm = Vector3i(0, 0, -step_z)
    return {}


func _box_normal(bounds: AABB, point: Vector3) -> Vector3i:
    var smallest: float = INF
    var normal := Vector3i.ZERO
    for axis in range(3):
        var low: float = absf(point[axis] - bounds.position[axis])
        var high: float = absf(point[axis] - bounds.end[axis])
        if minf(low, high) < smallest:
            smallest = minf(low, high)
            normal = Vector3i.ZERO
            normal[axis] = -1 if low < high else 1
    return normal


## Y do bloco de chão sólido mais alto da coluna (ignora troncos e folhas); -1 se o chunk não está pronto.
func ground_y(wx: int, wz: int) -> int:
    var ch = chunks.get(Vector2i(wx >> 4, wz >> 4))
    if ch == null or ch.state != 1:
        return -1
    var col: int = (wx & 15) + ((wz & 15) << 4)
    for y in range(ch.living.top[col] if living else 127, 0, -1):
        var b: int = ch.living.blocks[Volume.OFFSET+col+(y<<8)] if living else ch.blocks[col + (y << 8)]
        if living and b in [Ids.CHERRY_LEAVES,Ids.CHERRY_LOG]:
            continue
        if _solid_tbl[b] == 1 and b != Ids.LEAVES and b != Ids.LEAVES_PINE and b != Ids.LOG_OAK and b != Ids.LOG_PINE:
            return y
    return -1


## Y onde uma criatura de 1,8 m pode ficar de pé na coluna; -1 se não for possível.
func find_standing_y(wx: int, wz: int) -> int:
    var gy: int = ground_y(wx, wz)
    if gy < 0:
        return -1
    if is_solid(wx, gy + 1, wz) or is_solid(wx, gy + 2, wz):
        return -1
    if Ids.is_water(get_block(wx, gy + 1, wz)):
        return -1
    return gy + 1


## Verdadeiro quando os chunks ao redor do ponto já têm dados e malha.
func is_area_ready(center: Vector3, radius: int) -> bool:
    var cc := Vector2i(floori(center.x) >> 4, floori(center.z) >> 4)
    for dz in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            var ch = chunks.get(Vector2i(cc.x + dx, cc.y + dz))
            if ch == null or ch.state != 1 or not ch.meshed:
                return false
    return true


func area_progress(center: Vector3, radius: int) -> float:
    var cc := Vector2i(floori(center.x) >> 4, floori(center.z) >> 4)
    var total: int = 0
    var done: int = 0
    for dz in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            total += 1
            var ch = chunks.get(Vector2i(cc.x + dx, cc.y + dz))
            if ch != null and ch.state == 1 and ch.meshed and not _mesh_uploads.has(Vector2i(cc.x + dx, cc.y + dz)):
                done += 1
    return float(done) / float(maxi(total, 1))


## Plantas precisam de chão; tochas precisam de qualquer bloco sólido adjacente.
func supports(id: int, p: Vector3i) -> bool:
    if Ids.is_petal(id) or id == Ids.FALLEN_NUT:
        return is_solid(p.x, p.y - 1, p.z) and collision_height(p.x, p.y - 1, p.z) == 1.0
    if BlockDB.shape_of(id) != BlockDB.SHAPE_CROSS:
        return true
    if id == Ids.LONG_GRASS_TOP:
        return get_block(p.x, p.y - 1, p.z) == Ids.LONG_GRASS
    if id == Ids.TORCH:
        for o in DIRS6:
            var off: Vector3i = o
            if off.y > 0:
                continue
            if is_solid(p.x + off.x, p.y + off.y, p.z + off.z):
                return true
        return false
    return is_solid(p.x, p.y - 1, p.z)


## Posições vizinhas de `p` com plantas/tochas que perderam o suporte.
func unsupported_neighbors(p: Vector3i) -> Array:
    var out: Array = []
    for o in DIRS6:
        var off: Vector3i = o
        var q: Vector3i = p + off
        var id: int = get_block(q.x, q.y, q.z)
        if id > 0 and (BlockDB.shape_of(id) == BlockDB.SHAPE_CROSS or Ids.is_petal(id) or id == Ids.FALLEN_NUT) and not supports(id, q):
            out.append(q)
    return out


# ------------------------------------------------------------------ persistência

func has_unsaved_chunks() -> bool:
    return not _modified_chunks.is_empty()


## Somente as chaves já marcadas por set_block; não percorre o mapa.
func modified_chunk_keys() -> Array:
    return _modified_chunks.keys()


## A escrita ocorre na thread dona do chunk. O autosave pode chamar uma
## vez por quadro sem competir com a saída, descarga ou outra gravação.
func save_modified_chunk(key: Vector2i) -> bool:
    if not _modified_chunks.has(key):
        return true
    if _lan_overlay_enabled or world_dir == "":
        return false
    var ch = chunks.get(key)
    if ch == null or ch.state != 1 or not ch.modified:
        return false
    if not _write_chunk(ch):
        return false
    ch.modified = false
    _modified_chunks.erase(key)
    return true


func _write_chunk(ch) -> bool:
    if living:
        return ch.living.save(world_dir,ch.cx,ch.cz)
    return Storage.write_chunk(world_dir,ch.cx,ch.cz,ch.blocks,_chunk_format)


func save_modified_chunks() -> int:
    if _lan_overlay_enabled or world_dir == "":
        return 0
    var n: int = 0
    for key: Vector2i in modified_chunk_keys():
        if save_modified_chunk(key):
            n += 1
    return n

func debug_counts() -> String:
    return tr("chunks %d (dados %d, malha %d) · aguardando GPU %d") % [chunks.size(), _ready_count, _meshed_count, _mesh_uploads.size()]
