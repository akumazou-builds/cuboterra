extends Node3D
## Regiões distantes sem entidades, colisões ou simulação. Cache reutilizável em RAM.

const Shaders = preload("res://scripts/voxel/world_shaders.gd")
const Job = preload("res://scripts/voxel/distant_surface_job.gd")
const Results = preload("res://scripts/voxel/chunk_results.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const SIZE := 256
const PAGE_CHUNKS := SIZE >> 4
const MASK_SIZE := 35
const EVICT_GPU_AFTER := 1.30
const ENGINE_MEMORY_TARGET := 4 * 1024 * 1024 * 1024
const SHADER := Shaders.OPAQUE_HEADER + """
uniform sampler2D detail_mask : filter_nearest, repeat_disable;
uniform vec2 mask_center = vec2(0.0);
uniform float light = 1.0;
uniform vec3 sky_tint = vec3(1.0);
uniform int visual_style = 1;
varying vec3 world_position;

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    bool flower = UV.x > 2.5;
    vec2 world_uv = !flower && UV.x > 1.5 ? world_position.xz
        : (UV.x < 0.5 ? vec2(world_position.z, -world_position.y) : vec2(world_position.x, -world_position.y));
    // Derivar antes de fract e do descarte evita faixas nas bordas dos blocos.
    float lod = tile_lod(world_uv * 31.0);
#ifndef OUTSIDE_MASK
    vec2 owner = world_position.xz;
    if (UV.x < 0.5) {
        owner.x += UV.x * 0.08;
    } else if (UV.x < 1.5) {
        owner.y += (UV.x - 1.0) * 0.08;
    }
    vec2 column = floor(owner / 16.0) - mask_center + vec2(17.0);
    if (all(greaterThanEqual(column, vec2(0.0))) && all(lessThan(column, vec2(35.0)))) {
        if (texture(detail_mask, (column + vec2(0.5)) / 35.0).r > 0.5) {
            discard;
        }
    }
#endif
    vec2 projected = fract(world_uv);
    int tile = int(COLOR.a * 255.0 + 0.5);
    vec2 atlas_offset = vec2(float(tile % 16), float(tile / 16)) / 16.0;
    vec2 sample_uv = atlas_offset + (vec2(0.5) + projected * 31.0) / 512.0;
    float dist = length(VERTEX);
    float detail = 1.0 - smoothstep(208.0, 768.0, dist);
    vec4 sample_color = vec4(1.0);
    if (detail > 0.0 || tile == 241 || flower) {
        sample_color = textureLod(atlas, sample_uv * vec2(1.0,0.5), flower ? min(lod,2.0) : lod);
    }
#ifndef OUTSIDE_MASK
    if (flower && sample_color.a < 0.35) {
        discard;
    }
#endif
    vec3 texel = sample_color.rgb;
    if (tile == 24) {
        texel = mix(vec3(0.13,0.20,0.25),texel,sample_color.a);
    }
    float shade = UV.x > 1.5 ? 1.0 : (UV.x < 0.5 ? 0.824 : 0.904);
    shade *= UV.y >= 15.5 ? 0.71 : 1.0;
    vec3 material = texel * biome_tint(int(UV.y + 0.5) % 16) * shade;
    vec3 col = mix(COLOR.rgb, material, detail * 0.88) * max(vec3(0.22), sky_tint * light);
    if (visual_style == 0) {
        col = mix(COLOR.rgb, texel, detail * 0.88) * mix(0.42, 1.0, clamp(light, 0.0, 1.0));
    } else if (visual_style == 2) {
        col = pow(col, vec3(0.91)) * mix(vec3(0.84,0.93,1.10), vec3(1.08,1.02,0.92), clamp(light,0.0,1.0));
    }
    if (tile == 241) {
        col = max(col, texel * vec3(1.0,0.80,0.55));
    }
    ALBEDO = aerial(col, dist);
}
"""

var world: Node3D
var camera: Camera3D
var _results = Results.new()
var _material: ShaderMaterial
var _outside := ShaderMaterial.new()
var _flower_mesh: ArrayMesh
var _mask: Image
var _mask_texture: ImageTexture
var _wanted: Dictionary = {}
var _priority: Array[Vector2i] = []
var _to_upload: Array[Vector2i] = []
var _staging := {}
var _drawn_count := 0
var _settled: bool = false
var _last_priority_revision: int = -1
var _priority_chunk := Vector2i(1000000, 1000000)
var _jobs: Dictionary = {}
var _building: Dictionary = {}
var _cache: Dictionary = {}
var _pages: Dictionary = {}
var _bytes: int = 0
var _origin := Vector2i(1000000, 1000000)
var _direction := Vector3.ZERO
var _view_radius: int = 0
var _view_fov: float = 0.0
var _mask_window_dirty := true
var _mask_cells: Dictionary = {}
var _mask_center := Vector2i.ZERO
var _evict_timer: Timer
var _elapsed: float = 0.0
var cache_hits: int = 0


func setup(local_world: Node3D, view: Camera3D) -> void:
    world = local_world
    camera = view
    world.surface_changed.connect(_mark_mask_cell)
    world.surface_window_changed.connect(func(): _mask_window_dirty = true)
    _evict_timer = Timer.new()
    _evict_timer.one_shot = true
    _evict_timer.timeout.connect(_evict_hidden)
    add_child(_evict_timer)
    Settings.changed.connect(_trim_cache)
    _mask = Image.create(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_L8)
    _mask.fill(Color.BLACK)
    _mask_texture = ImageTexture.create_from_image(_mask)
    var shader := Shader.new()
    shader.code = SHADER
    _material = ShaderMaterial.new()
    _material.shader = shader
    _material.set_shader_parameter("detail_mask", _mask_texture)
    _outside.shader = Shader.new()
    _outside.shader.code = "#define OUTSIDE_MASK\n" + SHADER
    for material in [_material, _outside]:
        material.set_shader_parameter("atlas", Atlas.get_texture())
    _set_haze(world.haze_color)
    world.haze_changed.connect(_set_haze)
    world.lighting_changed.connect(_set_light)
    _set_light(world.light_level, world._last_tint)
    Settings.changed.connect(_style)
    _style()


func _set_haze(color: Vector3) -> void:
    for material in [_material, _outside]:
        material.set_shader_parameter("haze_color",color)


func _style() -> void:
    for material in [_material, _outside]:
        material.set_shader_parameter("visual_style", Settings.shader_quality)


func _set_light(level: float, tint: Vector3) -> void:
    for material in [_material, _outside]:
        material.set_shader_parameter("light", clampf(level, 0.0, 1.35))
        material.set_shader_parameter("sky_tint", tint)


func _exit_tree() -> void:
    _results.cancelled = true
    for id in _jobs:
        WorkerThreadPool.wait_for_task_completion(id)
    _jobs.clear()


static func radius_for(altitude: float) -> int:
    return clampi(12 + ceili(sqrt(maxf(0.0, altitude - 42.0)) * 0.66), 12, 28)


func cache_mb() -> float:
    return float(_bytes) / 1048576.0


func draw_count() -> int:
    return _drawn_count


func _process(delta: float) -> void:
    _elapsed += delta
    var p: Vector3 = camera.global_position
    var center := Vector2i(floori(p.x) >> 8, floori(p.z) >> 8)
    var forward: Vector3 = -camera.global_basis.z
    var radius: int = radius_for(p.y)
    if center != _origin or forward.dot(_direction) < 0.985 or radius != _view_radius or absf(camera.fov - _view_fov) > 4.0:
        _origin = center
        _direction = forward
        _view_radius = radius
        _view_fov = camera.fov
        camera.far = float(radius * SIZE + 450)
        _select_pages()
    if _mask_window_dirty or not _mask_cells.is_empty():
        _update_mask()
    if not _jobs.is_empty():
        _integrate()
    if not _settled:
        _schedule()


func _mark_mask_cell(key: Vector2i) -> void:
    _mask_cells[key] = true

func _update_mask() -> void:
    if _mask_window_dirty:
        _mask_center = Vector2i(floori(world.focus.x) >> 4,floori(world.focus.z) >> 4)
        _mask.fill(Color.BLACK)
        for key: Vector2i in world.chunks:
            if world.has_surface_uploaded(key):
                _write_mask_cell(key,true)
        _material.set_shader_parameter("mask_center",Vector2(_mask_center))
        _mask_window_dirty = false
        for page in _pages.values():
            if page.node.visible:
                _check_bounds(page.node)
    else:
        for key: Vector2i in _mask_cells:
            _write_mask_cell(key,world.has_surface_uploaded(key))
    _mask_cells.clear()
    _mask_texture.update(_mask)

func _write_mask_cell(key: Vector2i, ready: bool) -> void:
    var pixel := key-_mask_center+Vector2i(17,17)
    if pixel.x>=0 and pixel.y>=0 and pixel.x<MASK_SIZE and pixel.y<MASK_SIZE:
        _mask.set_pixelv(pixel,Color.WHITE if ready else Color.BLACK)


func _select_pages() -> void:
    var planes: Array[Plane] = camera.get_frustum()
    var new_wanted: Dictionary = {}
    for z in range(-_view_radius, _view_radius + 1):
        for x in range(-_view_radius, _view_radius + 1):
            var offset := Vector2i(x, z)
            var d: int = offset.length_squared()
            if d > _view_radius * _view_radius:
                continue
            var patch: Vector2i = _origin + offset
            if d > 2 and not _within_view(patch, planes):
                continue
            var spacing: int = spacing_for(d)
            new_wanted[patch] = Vector3i(patch.x, spacing, patch.y)
    for patch in _staging.keys():
        if new_wanted.get(patch) != _staging[patch].key:
            _staging[patch].node.queue_free()
            _staging.erase(patch)
    _wanted = new_wanted
    _priority.clear()
    _to_upload.clear()
    _drawn_count = 0
    for patch: Vector2i in _wanted:
        var key: Vector3i = _wanted[patch]
        if _pages.has(patch) and _pages[patch].key == key:
            continue
        if _cache.has(key):
            _to_upload.append(patch)
        elif not _building.has(key):
            _priority.append(patch)
    _sort_priority()
    _settled = false
    for patch: Vector2i in _pages:
        var page: Dictionary = _pages[patch]
        if not _wanted.has(patch):
            if page.node.visible:
                page.seen = _elapsed
                page.node.hide()
                if _evict_timer.is_stopped():
                    _evict_timer.start(EVICT_GPU_AFTER)
        else:
            _drawn_count += 1
            if not page.node.visible:
                _check_bounds(page.node)
            page.node.show()
            page.seen = _elapsed
    _trim_cache()


static func spacing_for(distance_squared: int) -> int:
    if distance_squared <= 2:
        return 1
    if distance_squared <= 5:
        return 4
    if distance_squared <= 16:
        return 8
    return 16 if distance_squared <= 49 else 32


func _within_view(patch: Vector2i, planes: Array[Plane]) -> bool:
    var center := Vector3(float(patch.x * SIZE + (SIZE >> 1)), 58.0, float(patch.y * SIZE + (SIZE >> 1)))
    var extent := Vector3(142.0, 76.0, 142.0)
    for plane in planes:
        if plane.distance_to(center) > plane.normal.abs().dot(extent):
            return false
    return true


func _integrate() -> void:
    for id in _jobs.keys():
        if WorkerThreadPool.is_task_completed(id):
            WorkerThreadPool.wait_for_task_completion(id)
            _building.erase(_jobs[id].key)
            _jobs.erase(id)
    var ready: Array = _results.take_all()
    for entry in ready:
        _bytes += int(entry.bytes)
        entry.seen = _elapsed
        _cache[entry.key] = entry
        var patch := Vector2i(entry.key.x, entry.key.z)
        if _wanted.get(patch) == entry.key:
            _to_upload.append(patch)
            _settled = false
    if not ready.is_empty():
        _trim_cache()


func _sort_priority() -> void:
    _last_priority_revision = world.chunk_priority.revision
    _priority_chunk = Vector2i(floori(world.focus.x) >> 4, floori(world.focus.z) >> 4)
    var scores: Dictionary = {}
    for patch in _priority + _to_upload:
        var first: Vector2i = patch * PAGE_CHUNKS
        var nearest := Vector2i(
            clampi(_priority_chunk.x, first.x, first.x + PAGE_CHUNKS - 1),
            clampi(_priority_chunk.y, first.y, first.y + PAGE_CHUNKS - 1))
        scores[patch] = world.chunk_priority.chunk_score(nearest - _priority_chunk)
    var by_score := func(a: Vector2i, b: Vector2i) -> bool: return scores[a] < scores[b]
    _priority.sort_custom(by_score)
    _to_upload.sort_custom(by_score)


func _schedule() -> void:
    if _settled:
        return
    var player_chunk := Vector2i(floori(world.focus.x) >> 4, floori(world.focus.z) >> 4)
    if _last_priority_revision != world.chunk_priority.revision or _priority_chunk != player_chunk:
        _sort_priority()
    var budget: int = [1, 2, 4][world.render_pace]
    var workers: int = [1, 2, 3][world.render_pace]
    while budget > 0 and not _to_upload.is_empty():
        var patch: Vector2i = _to_upload.pop_back()
        var key: Vector3i = _wanted[patch]
        var entry: Dictionary = _cache[key]
        if not entry.sectors.is_empty() and not _prepare(patch,key,entry.sectors):
            _to_upload.append(patch)
            break
        if _elapsed - float(entry.seen) > 0.45:
            cache_hits += 1
        entry.seen = _elapsed
        # A ordem de inserção mantém a página usada no fim da fila de descarte.
        _cache.erase(key)
        _cache[key] = entry
        _upload(patch, key, entry)
        budget -= 1
        if not entry.sectors.is_empty():
            break
    while _jobs.size() < workers and not _priority.is_empty():
        var patch: Vector2i = _priority.pop_back()
        var key: Vector3i = _wanted[patch]
        var worker = Job.new()
        var id: int = WorkerThreadPool.add_task(worker.build.bind(key, world.seed_value, _results, world.biome_scale, world.legacy_biomes, true), false, "relevo distante")
        _jobs[id] = {"key": key, "worker": worker}
        _building[key] = true
    _settled = _priority.is_empty() and _to_upload.is_empty()
    if _settled:
        _trim_cache()


func _surface(entry) -> ArrayMesh:
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = entry.v
    arrays[Mesh.ARRAY_COLOR] = entry.colors
    arrays[Mesh.ARRAY_TEX_UV] = entry.uv
    arrays[Mesh.ARRAY_INDEX] = entry.indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    mesh.surface_set_material(0, _material)
    return mesh


# Preparar em partes, preservando a página anterior até a troca completa.
func _prepare(patch: Vector2i, key: Vector3i, sectors: Array) -> bool:
    if not _staging.has(patch):
        var holder := MeshInstance3D.new()
        holder.hide()
        add_child(holder)
        _staging[patch] = {"key":key,"node":holder,"index":0}
    var state: Dictionary = _staging[patch]
    var end: int = Time.get_ticks_usec() + [700,1400,2600][world.render_pace]
    while state.index < sectors.size():
        var sector = sectors[state.index]
        state.index += 1
        if sector.v.is_empty():
            continue
        var part := MeshInstance3D.new()
        part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        part.mesh = _surface(sector)
        state.node.add_child(part)
        if Time.get_ticks_usec() >= end:
            break
    return state.index == sectors.size()


func _upload(patch: Vector2i, key: Vector3i, entry: Dictionary) -> void:
    var node: MeshInstance3D
    if _staging.has(patch):
        node = _staging[patch].node
        _staging.erase(patch)
    else:
        node = MeshInstance3D.new()
        node.mesh = _surface(entry)
        add_child(node)
    if _pages.has(patch):
        var old: Node3D = _pages[patch].node
        old.hide()
        old.queue_free()
    else:
        _drawn_count += 1
    node.position = Vector3(patch.x * SIZE, 0, patch.y * SIZE)
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _check_bounds(node)
    var plants: MultiMeshInstance3D
    if not entry.flowers.is_empty():
        if _flower_mesh == null:
            _flower_mesh = Job.new().flower_mesh()
            _flower_mesh.surface_set_material(0,_material)
        plants = MultiMeshInstance3D.new()
        plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        node.add_child(plants)
        var instances := MultiMesh.new()
        instances.transform_format = MultiMesh.TRANSFORM_3D
        instances.use_colors = true
        instances.mesh = _flower_mesh
        instances.instance_count = entry.flowers.size() >> 4
        instances.buffer = entry.flowers
        plants.multimesh = instances
    node.show()
    _pages[patch] = {"key": key, "node": node, "seen": _elapsed}


# O raio da simulação delimita todos os pixels brancos da máscara. Fora dele,
# o relevo opaco pode usar o teste de profundidade antecipado. Flores mantêm alpha.
func _check_bounds(node: MeshInstance3D) -> void:
    var center := Vector2(_mask_center*16)+Vector2(8,8)
    var radius := float(world.render_distance*16+10)
    if node.mesh != null:
        _check_part(node,node.position,center,radius)
    else:
        for part in node.get_children():
            if part is MeshInstance3D:
                _check_part(part,node.position,center,radius)


func _check_part(part: MeshInstance3D, origin: Vector3, center: Vector2, radius: float) -> void:
    var bounds := part.get_aabb()
    var lo := origin + bounds.position
    var hi := origin + bounds.end
    var masked := hi.x>=center.x-radius and lo.x<=center.x+radius and hi.z>=center.y-radius and lo.z<=center.y+radius
    var desired: Material = null if masked else _outside
    if part.material_override != desired:
        part.material_override = desired


func _evict_hidden() -> void:
    var remaining: float = INF
    for patch: Vector2i in _pages.keys():
        var page: Dictionary = _pages[patch]
        if not _wanted.has(patch) and _elapsed - float(page.seen) > EVICT_GPU_AFTER:
            page.node.queue_free()
            _pages.erase(patch)
        elif not _wanted.has(patch):
            remaining = minf(remaining,maxf(0.04,EVICT_GPU_AFTER-(_elapsed-float(page.seen))))
    if is_finite(remaining):
        _evict_timer.start(remaining)

func tracked_bytes() -> int:
    return _bytes + world.tracked_bytes()


func memory_label(engine_bytes: int) -> String:
    var tracked := tracked_bytes()
    if engine_bytes > 0 and engine_bytes >= tracked:
        return "Memória Godot: %.1f MiB" % (float(engine_bytes) / 1048576.0)
    return "RAM contabilizada (parcial): %.1f MiB" % (float(tracked) / 1048576.0)


func _trim_cache() -> void:
    var limit: int = Settings.surface_cache_mb * 1048576
    var engine_bytes := maxi(OS.get_static_memory_usage(), tracked_bytes())
    if engine_bytes > ENGINE_MEMORY_TARGET:
        limit = mini(limit, maxi(0, _bytes - (engine_bytes - ENGINE_MEMORY_TARGET)))
    if _bytes <= limit:
        return
    var discard: Array[Vector3i] = []
    for key: Vector3i in _cache:
        var patch := Vector2i(key.x, key.z)
        # A GPU já tem sua cópia depois do envio. Proteja apenas envios pendentes.
        if _wanted.get(patch) == key and (not _pages.has(patch) or _pages[patch].key != key):
            continue
        discard.append(key)
        _bytes -= int(_cache[key].bytes)
        if _bytes <= limit:
            break
    for key in discard:
        _cache.erase(key)
