extends Node3D
## Regiões distantes sem entidades, colisões ou simulação. Cache reutilizável em RAM.

const Job = preload("res://scripts/voxel/distant_surface_job.gd")
const Results = preload("res://scripts/voxel/chunk_results.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const SIZE := 256
const MASK_SIZE := 35
const EVICT_GPU_AFTER := 1.30
const ENGINE_MEMORY_TARGET := 440 * 1048576
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D detail_mask : filter_nearest, repeat_disable;
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform vec2 mask_center = vec2(0.0);
uniform float light = 1.0;
varying vec3 world_position;

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec2 column = floor(world_position.xz / 16.0) - mask_center + vec2(17.0);
    if (all(greaterThanEqual(column, vec2(0.0))) && all(lessThan(column, vec2(35.0)))) {
        if (texture(detail_mask, (column + vec2(0.5)) / 35.0).r > 0.5) {
            discard;
        }
    }
    vec2 world_uv = UV.x > 1.5 ? world_position.xz
        : (UV.x < 0.5 ? vec2(world_position.z, -world_position.y) : vec2(world_position.x, -world_position.y));
    vec2 projected = fract(world_uv * 0.5);
    int tile = int(COLOR.a * 255.0 + 0.5);
    vec2 atlas_offset = vec2(float(tile % 16), float(tile / 16)) / 16.0;
    vec2 sample_uv = atlas_offset + (vec2(0.5) + projected * 31.0) / 512.0;
    vec3 texel = texture(atlas, sample_uv).rgb;
    float detail = 1.0 - smoothstep(160.0, 565.0, length(VERTEX));
    float brightness = dot(texel, vec3(0.299, 0.587, 0.114));
    vec3 grain = COLOR.rgb * (0.76 + brightness * 0.48);
    vec3 material = mix(grain, texel, UV.x > 1.5 ? 0.45 : 0.30);
    ALBEDO = mix(COLOR.rgb, material, detail) * light;
}
"""

var world: Node3D
var camera: Camera3D
var _results = Results.new()
var _material: ShaderMaterial
var _mask: Image
var _mask_texture: ImageTexture
var _wanted: Dictionary = {}
var _priority: Array[Vector2i] = []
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
var _sky_light := -1.0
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
    _material.set_shader_parameter("atlas", Atlas.get_texture())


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
    var count: int = 0
    for page in _pages.values():
        if page.node.visible:
            count += 1
    return count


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
    var light := clampf(float(world.mat_opaque.get_shader_parameter("daylight")),0.18,1.35)
    if absf(light-_sky_light)>0.002:
        _material.set_shader_parameter("light",light)
        _sky_light = light
    _integrate()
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
            if not _within_view(patch, planes):
                continue
            var spacing: int = spacing_for(d)
            new_wanted[patch] = Vector3i(patch.x, spacing, patch.y)
    _wanted = new_wanted
    _priority.clear()
    for patch: Vector2i in _wanted:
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
            page.node.show()
            page.seen = _elapsed
    _trim_cache()


static func spacing_for(distance_squared: int) -> int:
    if distance_squared <= 2:
        return 4
    if distance_squared <= 16:
        return 8
    return 16 if distance_squared <= 49 else 32


func _within_view(patch: Vector2i, planes: Array[Plane]) -> bool:
    var center := Vector3(float(patch.x * SIZE + SIZE / 2), 58.0, float(patch.y * SIZE + SIZE / 2))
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
    if not ready.is_empty():
        _trim_cache()


func _sort_priority() -> void:
    _last_priority_revision = world.chunk_priority.revision
    _priority_chunk = Vector2i(floori(world.focus.x) >> 4, floori(world.focus.z) >> 4)
    var scores: Dictionary = {}
    for patch in _priority:
        var first: Vector2i = patch * (SIZE / 16)
        var nearest := Vector2i(
            clampi(_priority_chunk.x, first.x, first.x + SIZE / 16 - 1),
            clampi(_priority_chunk.y, first.y, first.y + SIZE / 16 - 1))
        scores[patch] = world.chunk_priority.chunk_score(nearest - _priority_chunk)
    _priority.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return scores[a] > scores[b])


func _schedule() -> void:
    if _settled:
        return
    var player_chunk := Vector2i(floori(world.focus.x) >> 4, floori(world.focus.z) >> 4)
    if _last_priority_revision != world.chunk_priority.revision or _priority_chunk != player_chunk:
        _sort_priority()
    var budget: int = [1, 2, 4][world.render_pace]
    var workers: int = [1, 2, 3][world.render_pace]
    var missing: bool = false
    # O anel já está ordenado; só o recalculamos quando a câmera muda de região ou direção.
    for patch in _priority:
        var key: Vector3i = _wanted[patch]
        if _pages.has(patch) and _pages[patch].key == key:
            continue
        missing = true
        if budget > 0 and _cache.has(key):
            var entry: Dictionary = _cache[key]
            if _elapsed - float(entry.seen) > 0.45:
                cache_hits += 1
            entry.seen = _elapsed
            _upload(patch, key, entry)
            budget -= 1
        elif _jobs.size() < workers and not _cache.has(key) and not _building.has(key):
            var worker = Job.new()
            var id: int = WorkerThreadPool.add_task(worker.build.bind(key, world.seed_value, _results, world.biome_scale, world.legacy_biomes), false, "relevo distante")
            _jobs[id] = {"key": key, "worker": worker}
            _building[key] = true
        if budget <= 0 and _jobs.size() >= workers:
            break
    _settled = not missing


func _upload(patch: Vector2i, key: Vector3i, entry: Dictionary) -> void:
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = entry.v
    arrays[Mesh.ARRAY_COLOR] = entry.colors
    arrays[Mesh.ARRAY_TEX_UV] = entry.uv
    arrays[Mesh.ARRAY_INDEX] = entry.indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    mesh.surface_set_material(0, _material)
    var node: MeshInstance3D
    if _pages.has(patch):
        node = _pages[patch].node
    else:
        node = MeshInstance3D.new()
        node.position = Vector3(patch.x * SIZE, 0, patch.y * SIZE)
        node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(node)
    node.mesh = mesh
    node.show()
    _pages[patch] = {"key": key, "node": node, "seen": _elapsed}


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

func _trim_cache() -> void:
    var limit: int = Settings.surface_cache_mb * 1048576
    var engine_bytes: int = OS.get_static_memory_usage()
    if engine_bytes > ENGINE_MEMORY_TARGET:
        limit = mini(limit, maxi(0, _bytes - (engine_bytes - ENGINE_MEMORY_TARGET)))
    if _bytes <= limit:
        return
    var candidates: Array = _cache.keys()
    candidates.sort_custom(func(a: Vector3i, b: Vector3i): return _cache[a].seen < _cache[b].seen)
    for key: Vector3i in candidates:
        var patch := Vector2i(key.x, key.z)
        if _wanted.get(patch) == key:
            continue
        _bytes -= int(_cache[key].bytes)
        _cache.erase(key)
        if _bytes <= limit:
            break
