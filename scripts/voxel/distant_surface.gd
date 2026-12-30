extends Node3D
## Regiões distantes sem entidades, colisões ou simulação. Cache reutilizável em RAM.

signal camera_cell_changed(center: Vector2)
signal camera_height_changed(floor_y: int)

# Todas as faces deste lote são verticais. Só ocultar se o quadrado inteiro
# da câmera estiver atrás de TODAS as faces, inclusive copas e bordas.
class BackFaces extends MeshInstance3D:
    var side: Vector2i
    var lo: Vector2
    var hi: Vector2
    var covered := false

    func configure(direction: Vector2i, origin: Vector2) -> void:
        side = direction
        var bounds := self.get_aabb()
        var extent := bounds.end
        lo = origin + Vector2(bounds.position.x,bounds.position.z) - Vector2(9,9)
        hi = origin + Vector2(extent.x,extent.z) + Vector2(9,9)

    func update_side(center: Vector2) -> void:
        var needed := (side.x>0 and center.x<=hi.x) or (side.x<0 and center.x>=lo.x) or (
            side.y>0 and center.y<=hi.y) or (side.y<0 and center.y>=lo.y)
        visible = needed and not covered


# Só há faces horizontais voltadas para baixo neste lote. Guardar a maior
# altura permite desativar inclusive as bases das copas durante o sobrevoo.
class BottomFaces extends MeshInstance3D:
    var covered := false
    var ceiling: float

    func update_height(floor_y: int) -> void:
        visible = not covered and floor_y <= ceiling


# As malhas de uma página são estáticas. Guardar o alcance real em XZ evita
# consultar todas as caixas no servidor a cada novo chunk da máscara.
class SectorPage extends MeshInstance3D:
    var parts: Array[GeometryInstance3D] = []
    var footprints: Array[Rect2] = []

    func attach(part: GeometryInstance3D) -> void:
        add_child(part)
        var bounds := part.get_aabb()
        var lo := bounds.position
        parts.append(part)
        if part is MultiMeshInstance3D and not bounds.has_volume():
            # Alguns drivers só expõem a caixa do MultiMesh após a primeira
            # atualização. A página inteira contém todas as flores nesse caso.
            footprints.append(Rect2(0,0,256,256))
        else:
            footprints.append(Rect2(lo.x,lo.z,bounds.size.x,bounds.size.z))


const Shaders = preload("res://scripts/voxel/world_shaders.gd")
const Batches = preload("res://scripts/voxel/terrain_batches.gd")
var _batches := Batches.new()
const Job = preload("res://scripts/voxel/distant_surface_job.gd")
const Results = preload("res://scripts/voxel/chunk_results.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const SIZE := 256
const PAGE_CHUNKS := SIZE >> 4
const MASK_SIZE := 35
const EVICT_GPU_AFTER := 1.30
const ENGINE_MEMORY_TARGET := 4 * 1024 * 1024 * 1024
const SHADER := Shaders.OPAQUE_HEADER + Shaders.LAKE_LIGHT + """
uniform bool water_reflections = true;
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
#ifdef FLOWER
    const bool flower = true;
#else
    const bool flower = false;
#endif
    vec2 world_uv = !flower && UV.x > 1.5 ? world_position.xz
        : (UV.x < 0.5 ? vec2(world_position.z, -world_position.y) : vec2(world_position.x, -world_position.y));
    // Derivar antes de fract e do descarte evita faixas nas bordas dos blocos.
    float width_px = float(textureSize(atlas,0).x);
    float span = width_px/16.0 - 1.0;
    float lod = tile_lod(world_uv * span);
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
    int tile = int(COLOR.a * 255.0 + 0.5) + (UV.y >= 31.5 ? 256 : 0);
    vec2 atlas_offset = vec2(float(tile % 16), float(tile / 16)) / 16.0;
    vec2 sample_uv = atlas_offset + (vec2(0.5) + projected * span) / width_px;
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
    shade *= mod(UV.y, 32.0) >= 15.5 ? 0.71 : 1.0;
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
    if (living_world && visual_style > 0) {
        vec3 ray = world_position-CAMERA_POSITION_WORLD;
        float depth = 1.-smoothstep(38.,60.,CAMERA_POSITION_WORLD.y);
        float day = clamp((light-.14)/.86,0.,1.);
        col = display_color(col);
        if (tile == 27) {
            vec3 direction = normalize(ray);
            float fresnel = pow(1.-abs(direction.y),3.);
            float ripple;
            col = lake_surface(world_position,direction,floor(world_position.xz*12.)/12.,animate_water?TIME:0.,day,fresnel,ripple);
            if (water_reflections && direction.y<0.) {
                col = mix(col,reflected_sky(-direction.y,day),.16+.66*fresnel);
            }
        }
        ALBEDO = living_air(col,ray,depth,day);
    } else {
        ALBEDO = aerial(col,dist);
    }
}
"""

# Além do fim do smoothstep, o peso da textura é exatamente zero. Só aplicar
# em páginas sem árvores, flores e edifícios, fora da máscara em toda a região.
const FAR_SHADER := Shaders.OPAQUE_HEADER + """
uniform float light = 1.0;
uniform vec3 sky_tint = vec3(1.0);
uniform int visual_style = 1;
void fragment() {
    vec3 col = COLOR.rgb * max(vec3(0.22), sky_tint * light);
    if (visual_style == 0) {
        col = COLOR.rgb * mix(0.42, 1.0, clamp(light, 0.0, 1.0));
    } else if (visual_style == 2) {
        col = pow(col, vec3(0.91)) * mix(vec3(0.84,0.93,1.10), vec3(1.08,1.02,0.92), clamp(light,0.0,1.0));
    }
    if (living_world && visual_style > 0) {
        vec3 ray = mat3(INV_VIEW_MATRIX) * VERTEX;
        float depth = 1.-smoothstep(38.,60.,CAMERA_POSITION_WORLD.y);
        ALBEDO = living_air(display_color(col),ray,depth,clamp((light-.14)/.86,0.,1.));
    } else {
        ALBEDO = aerial(col, length(VERTEX));
    }
}
"""

var world: Node3D
var camera: Camera3D
var _results = Results.new()
var _material: ShaderMaterial
var _plants := ShaderMaterial.new()
var _outside := ShaderMaterial.new()
var _far := ShaderMaterial.new()
var _mask_rows := PackedInt64Array()
var _flower_mesh: ArrayMesh
var _mask: Image
var _mask_texture: ImageTexture
# _wanted é o detalhe definitivo. _next guarda a etapa em andamento por região.
var _wanted: Dictionary = {}
var _next: Dictionary = {}
var _priority: Array[Vector2i] = []
var _to_upload: Array[Vector2i] = []
var _far_queue: Array[Vector2i] = []
var _far_jobs := 0
var _staging := {}
var _drawn_count := 0
var _settled: bool = false
var _last_priority_revision: int = -1
var _ahead := Vector2.ZERO
var _scores := {}
var _priority_chunk := Vector2i(1000000, 1000000)
var _jobs: Dictionary = {}
var _building: Dictionary = {}
var _cache: Dictionary = {}
var _pages: Dictionary = {}
var _bytes: int = 0
var _origin := Vector2i(1000000, 1000000)
var _eye_cell := Vector2(INF,INF)
var _eye_floor := -2147483648
var _direction := Vector3.ZERO
var _view_radius: int = 0
var _detail_min := Vector2i.ZERO
var _detail_max := Vector2i.ZERO
var _bounds_origin := Vector2i(1000000,1000000)
var _detailed_horizon := true
var _view_fov: float = 0.0
var _mask_window_dirty := true
var _mask_cells: Dictionary = {}
var _mask_center := Vector2i.ZERO
var _mask_radius := 17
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
    _mask_rows.resize(MASK_SIZE)
    _mask = Image.create(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_L8)
    _mask.fill(Color.BLACK)
    _mask_texture = ImageTexture.create_from_image(_mask)
    var shader := Shader.new()
    shader.code = SHADER
    _material = ShaderMaterial.new()
    _material.shader = shader
    # Os dois planos de cada flor aparecem dos dois lados com os mesmos índices.
    _plants.shader = Shader.new()
    _plants.shader.code = "#define FLOWER\n" + SHADER.replace("cull_back","cull_disabled")
    for material in [_material, _plants]:
        material.set_shader_parameter("detail_mask", _mask_texture)
    _outside.shader = Shader.new()
    _outside.shader.code = "#define OUTSIDE_MASK\n" + SHADER
    for material in [_material, _plants, _outside]:
        material.set_shader_parameter("atlas", Atlas.get_texture())
    _far.shader = Shader.new()
    _far.shader.code = FAR_SHADER
    if world.living:
        world.solar_changed.connect(_set_sun)
        _set_sun(world.mat_opaque.get_shader_parameter("living_sun"))
    _set_haze(world.haze_color)
    world.haze_changed.connect(_set_haze)
    world.lighting_changed.connect(_set_light)
    _set_light(world.light_level, world._last_tint)
    Settings.changed.connect(_style)
    _style()


func _set_sun(direction: Vector3) -> void:
    for material in [_material, _plants, _outside, _far]:
        material.set_shader_parameter("living_sun",direction)


func _set_haze(color: Vector3) -> void:
    for material in [_material, _plants, _outside, _far]:
        material.set_shader_parameter("haze_color",color)


func _style() -> void:
    if _detailed_horizon != Settings.detailed_horizon:
        _detailed_horizon = Settings.detailed_horizon
        _view_radius = 0
    for material in [_material, _plants, _outside, _far]:
        material.set_shader_parameter("visual_style", Settings.shader_quality)
        material.set_shader_parameter("living_world", world.living)
        material.set_shader_parameter("horizon_end",Settings.horizon_end)
    for material in [_material, _outside]:
        material.set_shader_parameter("animate_water", Settings.animate_water)
        material.set_shader_parameter("hardware_reflections", Settings.ray_tracing)
        material.set_shader_parameter("water_reflections", Settings.water_reflections and not Settings.ray_tracing)


func _set_light(level: float, tint: Vector3) -> void:
    for material in [_material, _plants, _outside, _far]:
        material.set_shader_parameter("light", clampf(level, 0.0, 1.35))
        material.set_shader_parameter("sky_tint", tint)


func _exit_tree() -> void:
    _results.cancelled = true
    for id in _jobs:
        WorkerThreadPool.wait_for_task_completion(id)
    _jobs.clear()


## Páginas de 16 chunks. A diagonal cobre qualquer posição da câmera
## dentro da página. A névoa usa a distância exata em blocos.
static func radius_for(blocks: float) -> int:
    return ceili(blocks/SIZE + sqrt(2.0))


func cache_mb() -> float:
    return float(_bytes) / 1048576.0


func draw_count() -> int:
    return _drawn_count


func _process(delta: float) -> void:
    _elapsed += delta
    var p: Vector3 = camera.global_position
    var cell := Vector2(floori(p.x)>>4,floori(p.z)>>4)*16.0 + Vector2(8,8)
    if cell != _eye_cell:
        _eye_cell = cell
        camera_cell_changed.emit(cell)
    var floor_y := floori(p.y) & ~7
    if floor_y != _eye_floor:
        _eye_floor = floor_y
        camera_height_changed.emit(floor_y)
    # O mesmo rumo governa a fila local e o horizonte. Só o voo rápido
    # acrescenta uma faixa extra de floresta ao conjunto de páginas.
    _ahead = world.chunk_priority.travel if world.chunk_priority.fast_travel else Vector2.ZERO
    var center := Vector2i(floori(p.x) >> 8, floori(p.z) >> 8)
    var forward: Vector3 = -camera.global_basis.z
    var radius := radius_for(Settings.horizon_end)
    # Numa volta curta perto da borda, a página anterior continua pronta.
    # A margem só atrasa a simplificação. Uma aproximação ganha detalhe já.
    var lower := Vector2i(floori(p.x-32.) >> 8,floori(p.z-32.) >> 8)
    var upper := Vector2i(floori(p.x+32.) >> 8,floori(p.z+32.) >> 8)
    var margin_changed := lower != _detail_min or upper != _detail_max
    _detail_min = lower
    _detail_max = upper
    if margin_changed or center != _origin or forward.dot(_direction) < 0.985 or radius != _view_radius or absf(camera.fov - _view_fov) > 4.0:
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
    if _settled and not _batches.dirty.is_empty():
        _batches.flush(self,_far_part,_far,SIZE)


func batches_ready() -> bool:
    return _batches.dirty.is_empty()


func _far_part(patch: Vector2i, parts: Array) -> void:
    var page = _pages.get(patch)
    if page == null or not page.node.visible or page.node.material_override != _far:
        return
    var entry = _cache.get(page.key)
    if entry != null and not entry.v.is_empty():
        parts.append(Batches.Part.new(page.node,page.node.position,[entry.v,entry.uv,entry.colors]))


func _mark_mask_cell(key: Vector2i) -> void:
    _mask_cells[key] = true


# A textura cobre 35 × 35 chunks, mas só os do raio local podem ser brancos.
# Incluir um chunk de margem para copas e paredes nas divisas.
func _mask_pages(center: Vector2i, affected: Dictionary, radius: int = 17) -> void:
    var reach := radius+1
    for z in range((center.y-reach)>>4, ((center.y+reach)>>4)+1):
        for x in range((center.x-reach)>>4, ((center.x+reach)>>4)+1):
            affected[Vector2i(x,z)] = true


func _mask_area() -> Rect2:
    var center := Vector2(_mask_center*16)+Vector2(8,8)
    var half_size := Vector2.ONE*(_mask_radius*16+10)
    return Rect2(center-half_size,half_size*2)


func _update_mask() -> void:
    var changed := {}
    var dirty := Rect2()
    if _mask_window_dirty:
        # Reativar os setores que saíram da janela, mesmo após um teletransporte.
        _mask_pages(_mask_center,changed,_mask_radius)
        dirty = _mask_area()
        _mask_radius = world.render_distance
        _mask_center = Vector2i(floori(world.focus.x) >> 4,floori(world.focus.z) >> 4)
        _mask.fill(Color.BLACK)
        _mask_rows.fill(0)
        for key: Vector2i in world.chunks:
            if world.has_surface_uploaded(key):
                _write_mask_cell(key,true)
        for material in [_material, _plants]:
            material.set_shader_parameter("mask_center",Vector2(_mask_center))
        _mask_window_dirty = false
        _mask_pages(_mask_center,changed,_mask_radius)
        dirty = dirty.merge(_mask_area())
    else:
        # Cada célula afeta sua página e, na borda, as copas adjacentes.
        for key: Vector2i in _mask_cells:
            _write_mask_cell(key,world.has_surface_uploaded(key))
            var cell := Rect2(Vector2(key*16),Vector2(16,16)).grow(.125)
            dirty = cell if not dirty.has_area() else dirty.merge(cell)
            for z in range((key.y-1)>>4, ((key.y+1)>>4)+1):
                for x in range((key.x-1)>>4, ((key.x+1)>>4)+1):
                    changed[Vector2i(x,z)] = true
    for patch in changed:
        var page = _pages.get(patch)
        if page != null and page.node.visible:
            _check_bounds(page.node,dirty)
    _mask_cells.clear()
    _mask_texture.update(_mask)

func _write_mask_cell(key: Vector2i, ready: bool) -> void:
    var pixel := key-_mask_center+Vector2i(17,17)
    if pixel.x>=0 and pixel.y>=0 and pixel.x<MASK_SIZE and pixel.y<MASK_SIZE:
        _mask.set_pixelv(pixel,Color.WHITE if ready else Color.BLACK)
        if ready:
            _mask_rows[pixel.y] |= 1 << pixel.x
        else:
            _mask_rows[pixel.y] &= ~(1 << pixel.x)


# O retângulo pode tocar a janela sem tocar nenhum chunk pronto. Nesse
# caso, usar o shader sem consulta à máscara nem descarte de fragmentos.
enum Coverage { EMPTY, PARTIAL, FULL }


func _coverage(lo: Vector3, hi: Vector3) -> Coverage:
    # Folga para o arredondamento e o deslocamento das paredes no shader.
    var a := Vector2i(floori(lo.x-.125)>>4,floori(lo.z-.125)>>4) - _mask_center + Vector2i(17,17)
    var b := Vector2i(floori(hi.x+.125)>>4,floori(hi.z+.125)>>4) - _mask_center + Vector2i(17,17)
    if b.x < 0 or b.y < 0 or a.x >= MASK_SIZE or a.y >= MASK_SIZE:
        return Coverage.EMPTY
    var full := a.x >= 0 and a.y >= 0 and b.x < MASK_SIZE and b.y < MASK_SIZE
    a = a.maxi(0)
    b = b.mini(MASK_SIZE - 1)
    var bits := ((1 << (b.x-a.x+1))-1) << a.x
    var any := false
    for row in range(a.y,b.y+1):
        var line := _mask_rows[row] & bits
        full = full and line == bits
        any = any or line != 0
        if any and not full:
            return Coverage.PARTIAL
    return Coverage.FULL if full else Coverage.EMPTY


func _select_pages() -> void:
    var moved := _bounds_origin != _origin
    _bounds_origin = _origin
    var planes: Array[Plane] = camera.get_frustum()
    # A caixa de cada página tem a mesma extensão. Expanda os seis planos
    # uma única vez por seleção, em vez de projetar a caixa para cada teste.
    var extent := Vector3(142.,76.,142.)
    for i in planes.size():
        planes[i].d += planes[i].normal.abs().dot(extent)
    var new_wanted: Dictionary = {}
    for z in range(-_view_radius, _view_radius + 1):
        var span := _visible_span(planes,_origin,z,_view_radius)
        var first := span.x
        var last := span.y
        # As duas fileiras vizinhas guardam cobertura mesmo atrás da câmera.
        if absi(z)<=2:
            first = mini(first,-2)
            last = maxi(last,2)
        for x in range(first,last+1):
            var offset := Vector2i(x, z)
            var d: int = offset.length_squared()
            if d > _view_radius * _view_radius:
                continue
            var patch: Vector2i = _origin + offset
            var spacing: int = spacing_for(d)
            if not _detailed_horizon:
                spacing = maxi(4, spacing)
            if d > 2 and (x<span.x or x>span.y):
                if d > 8:
                    continue
                # Antecipar giros bruscos. Atrás da câmera basta o relevo de reserva.
                spacing = mini(8,_pages[patch].key.y) if _pages.has(patch) else 8
            # Uma região extra na direção do voo, sem mexer na distância da simulação.
            if spacing==8 and not _ahead.is_zero_approx() and _in_corridor(patch):
                spacing = 4
            if _detailed_horizon and spacing>1 and _detail_min!=_detail_max and _pages.has(patch):
                var current: int = _pages[patch].key.y
                if current<spacing:
                    var nearest := patch.clamp(_detail_min,_detail_max)
                    if spacing_for(patch.distance_squared_to(nearest))<=current:
                        spacing = current
            new_wanted[patch] = Vector3i(patch.x, spacing, patch.y)
    _wanted = new_wanted
    _next.clear()
    _priority.clear()
    _far_queue.clear()
    _to_upload.clear()
    _drawn_count = 0
    for patch: Vector2i in _wanted:
        var key: Vector3i = _wanted[patch]
        if _pages.has(patch) and _pages[patch].key == key:
            continue
        # Se não há relevo ainda, preencher o vazio com o próprio terreno da seed
        # antes de gerar as 65.536 colunas e as árvores. Nunca rebaixar uma página.
        if key.y < 8 and not _pages.has(patch) and not _cache.has(key) and not _building.has(key):
            key = Vector3i(key.x,8,key.z)
        elif key.y == 1 and _pages.has(patch) and _pages[patch].key.y > 4:
            key = _intermediate(patch,key)
        _queue_page(patch,key)
    # A troca de direção pode alterar a etapa de uma região ainda em montagem.
    for patch in _staging.keys():
        if _next.get(patch) != _staging[patch].key:
            _staging[patch].node.queue_free()
            _staging.erase(patch)
    _far_queue.sort_custom(func(a: Vector2i,b: Vector2i) -> bool:
        return a.distance_squared_to(_origin) > b.distance_squared_to(_origin))
    _sort_priority()
    _settled = false
    for patch: Vector2i in _pages:
        var page: Dictionary = _pages[patch]
        if not _wanted.has(patch):
            if page.node.visible:
                if page.node.material_override == _far:
                    # Malha mais leve, sem máscara local. Se só virou a câmera,
                    # conserve o lote 2 × 2 e deixe o frustum descartar o que
                    # ficou atrás. Descarte normal ao sair do raio ou aproximar.
                    var d := patch.distance_squared_to(_origin)
                    if page.key.y==32 and d>49 and d<=_view_radius*_view_radius:
                        continue
                    _batches.invalidate(patch)
                page.seen = _elapsed
                page.node.hide()
                if _evict_timer.is_stopped():
                    _evict_timer.start(EVICT_GPU_AFTER)
        else:
            _drawn_count += 1
            # A máscara já trata as mudanças de chunks. Um giro sem mudança
            # de página não altera o material de uma malha que já está visível.
            if page.node.visible and not moved:
                continue
            var was_far: bool = page.node.visible and page.node.material_override == _far
            if not page.node.visible or page.node.mesh != null:
                _check_bounds(page.node)
            if was_far != (page.node.material_override == _far):
                _batches.invalidate(patch)
            page.node.show()
            page.seen = _elapsed
    _trim_cache()


func _queue_page(patch: Vector2i, key: Vector3i, ordered := false) -> void:
    _next[patch] = key
    if _building.has(key) and not _cache.has(key):
        return
    if key.y>=16 and not _cache.has(key) and not _pages.has(patch):
        _far_queue.append(patch)
        return
    var queue := _to_upload if _cache.has(key) else _priority
    if ordered:
        _insert_by_score(queue,patch)
    else:
        queue.append(patch)


static func spacing_for(distance_squared: int) -> int:
    if distance_squared <= 2:
        return 1
    if distance_squared <= 5:
        return 4
    if distance_squared <= 16:
        return 8
    return 16 if distance_squared <= 49 else 32


# Na altura de referência, cada plano corta uma linha de páginas em um
# intervalo de X. A interseção exclui também os cantos de fora do círculo.
static func _visible_span(planes: Array[Plane], origin: Vector2i, z: int, radius: int) -> Vector2i:
    var bound := floori(sqrt(radius*radius-z*z))
    var first := -bound
    var last := bound
    var center := Vector3(origin.x*SIZE+SIZE/2,58.,(origin.y+z)*SIZE+SIZE/2)
    for plane in planes:
        var slope := plane.normal.x*SIZE
        var delta := plane.d-plane.normal.dot(center)
        if slope>0.:
            if delta<first*slope:
                return Vector2i(radius+1,-radius-1)
            if delta<last*slope:
                last = floori(delta/slope)
        elif slope<0.:
            if delta<last*slope:
                return Vector2i(radius+1,-radius-1)
            if delta<first*slope:
                first = ceili(delta/slope)
        elif delta<0.:
            return Vector2i(radius+1,-radius-1)
    return Vector2i(first,last)


func _integrate() -> void:
    for id in _jobs.keys():
        if WorkerThreadPool.is_task_completed(id):
            WorkerThreadPool.wait_for_task_completion(id)
            if _jobs[id].far_job:
                _far_jobs -= 1
            _building.erase(_jobs[id].key)
            _jobs.erase(id)
    var ready: Array = _results.take_all()
    for entry in ready:
        _bytes += int(entry.bytes)
        entry.seen = _elapsed
        _cache[entry.key] = entry
        var patch := Vector2i(entry.key.x, entry.key.z)
        if _next.get(patch) == entry.key:
            _insert_by_score(_to_upload,patch)
            _settled = false
    if not ready.is_empty():
        _trim_cache()


func _sort_priority() -> void:
    _last_priority_revision = world.chunk_priority.revision
    _priority_chunk = Vector2i(floori(world.focus.x) >> 4, floori(world.focus.z) >> 4)
    _scores.clear()
    for patch in _priority + _to_upload:
        _scores[patch] = _page_score(patch)
    _priority.sort_custom(_by_score)
    _to_upload.sort_custom(_by_score)


func _page_score(patch: Vector2i) -> int:
    var first: Vector2i = patch * PAGE_CHUNKS
    var nearest := Vector2i(
        clampi(_priority_chunk.x, first.x, first.x + PAGE_CHUNKS - 1),
        clampi(_priority_chunk.y, first.y, first.y + PAGE_CHUNKS - 1))
    var score: int = world.chunk_priority.chunk_score(nearest - _priority_chunk)
    if _needs_cover(patch):
        return 20000000+score
    if _on_route(patch):
        return 10000000+score
    return score


func _by_score(a: Vector2i, b: Vector2i) -> bool:
    return _scores[a] < _scores[b]


func _insert_by_score(queue: Array[Vector2i], patch: Vector2i) -> void:
    _scores[patch] = _page_score(patch)
    queue.insert(queue.bsearch_custom(patch,_by_score),patch)


func _intermediate(patch: Vector2i, target: Vector3i) -> Vector3i:
    if _cache.has(target) or _building.has(target):
        return target
    var forest := Vector3i(target.x,4,target.z)
    if _building.has(forest) or _staging.has(patch) or _in_corridor(patch):
        return forest
    return target


func _on_route(patch: Vector2i) -> bool:
    return _next[patch].y == 4 and _in_corridor(patch)


func _in_corridor(patch: Vector2i) -> bool:
    var center := Vector2(patch*SIZE) + Vector2(128,128)
    var offset := center-Vector2(world.focus.x,world.focus.z)
    if _ahead.is_zero_approx():
        var look: Vector2 = world.chunk_priority.travel
        if look == Vector2.ZERO:
            look = Vector2(_direction.x,_direction.z).normalized()
        return offset.dot(look) > 0 and absf(offset.cross(look)) < 200 and offset.length_squared() < 512*512
    return offset.dot(_ahead) > -64.0 and absf(offset.cross(_ahead)) < 320.0


func _needs_cover(patch: Vector2i) -> bool:
    return not _pages.has(patch) and _next[patch].y >= 8 and patch.distance_squared_to(_origin) <= 16


func _schedule() -> void:
    if _settled:
        return
    var player_chunk := Vector2i(floori(world.focus.x) >> 4, floori(world.focus.z) >> 4)
    if _last_priority_revision != world.chunk_priority.revision or _priority_chunk != player_chunk:
        _sort_priority()
    var budget: int = [1, 2, 4][world.render_pace]
    var workers: int = [1, 2, 3][world.render_pace]
    # Todas as páginas deste quadro compartilham o prazo, inclusive o relevo
    # provisório. A primeira parcela sempre avança para não travar a fila.
    var deadline: int = Time.get_ticks_usec()+[700,1400,2600][world.render_pace]
    while budget > 0 and not _to_upload.is_empty():
        var patch: Vector2i = _to_upload.pop_back()
        var key: Vector3i = _next[patch]
        var entry: Dictionary = _cache[key]
        if not entry.sectors.is_empty() and not _prepare(patch,key,entry.sectors,deadline):
            _to_upload.append(patch)
            break
        if _elapsed - float(entry.seen) > 0.45:
            cache_hits += 1
        entry.seen = _elapsed
        # A ordem de inserção mantém a página usada no fim da fila de descarte.
        _cache.erase(key)
        _cache[key] = entry
        _upload(patch, key, entry)
        _next.erase(patch)
        if _wanted[patch] != key:
            var target: Vector3i = _wanted[patch]
            if key.y>4 and target.y==1:
                target = _intermediate(patch,target)
            _queue_page(patch,target,true)
        budget -= 1
        if key.y<=4 or Time.get_ticks_usec()>=deadline:
            break
    while not _priority.is_empty():
        var patch: Vector2i = _priority.back()
        var urgent := _needs_cover(patch) or _on_route(patch)
        # Um pedido curto pode passar à frente das malhas densas já em voo.
        if _jobs.size()-_far_jobs >= workers + int(urgent):
            break
        _priority.pop_back()
        _launch(_next[patch],urgent,false)
    # As regiões externas custam poucas centenas de faces. Manter uma faixa de
    # trabalho curta evita que toda a linha do horizonte espere pelas florestas.
    var outer_budget := 1 if world.render_pace==0 else 2
    while _far_jobs < outer_budget and not _far_queue.is_empty():
        _launch(_next[_far_queue.pop_back()],true,true)
    _settled = _priority.is_empty() and _to_upload.is_empty() and _far_queue.is_empty()
    if _settled:
        _trim_cache()


func _launch(key: Vector3i, urgent: bool, far_job: bool) -> void:
    var worker = Job.new()
    worker.eye = _eye_cell
    worker.living = world.living
    worker.region_chunks = world.region_chunks
    var task: Callable = worker.build.bind(key, world.seed_value, _results, world.biome_scale,
        world.legacy_biomes, true, int(world.generator.enchanter_layout),
        int(world.generator.farm_water_layout))
    var id: int = WorkerThreadPool.add_task(task,urgent,"relevo distante")
    _jobs[id] = {"key": key, "worker": worker, "far_job": far_job}
    _building[key] = true
    _far_jobs += int(far_job)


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
func _prepare(patch: Vector2i, key: Vector3i, sectors: Array, deadline: int) -> bool:
    if not _staging.has(patch):
        var holder := SectorPage.new()
        holder.hide()
        add_child(holder)
        _staging[patch] = {"key":key,"node":holder,"index":0}
    var state: Dictionary = _staging[patch]
    # O limite vale também entre os lotes do mesmo setor. Uma chamada ao
    # servidor pode ultrapassar o prazo, mas a próxima fica para outro quadro.
    while state.index < sectors.size()*4:
        @warning_ignore("integer_division")
        var sector = sectors[state.index/4]
        var stage: int = state.index%4
        state.index += 1
        if stage==0 and not sector.flowers.is_empty():
            _add_flowers(state.node,sector.flowers)
        elif stage==1 and not sector.back.v.is_empty():
            var back := BackFaces.new()
            back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            back.mesh = _surface(sector.back)
            back.configure(sector.side,Vector2(patch*SIZE))
            camera_cell_changed.connect(back.update_side)
            state.node.attach(back)
        elif stage==2 and not sector.bottom.v.is_empty():
            var bottom := BottomFaces.new()
            bottom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            bottom.mesh = _surface(sector.bottom)
            bottom.ceiling = bottom.get_aabb().end.y
            camera_height_changed.connect(bottom.update_height)
            state.node.attach(bottom)
        elif stage==3 and not sector.v.is_empty():
            var part := MeshInstance3D.new()
            part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            part.mesh = _surface(sector)
            state.node.attach(part)
        if Time.get_ticks_usec() >= deadline:
            break
    return state.index == sectors.size()*4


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
        if old.material_override == _far:
            _batches.invalidate(patch)
        old.hide()
        old.queue_free()
    else:
        _drawn_count += 1
    node.position = Vector3(patch.x * SIZE, 0, patch.y * SIZE)
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if not entry.flowers.is_empty():
        _add_flowers(node,entry.flowers)
    _check_bounds(node)
    node.show()
    _pages[patch] = {"key": key, "node": node, "seen": _elapsed}
    if node.material_override == _far:
        _batches.invalidate(patch)


func _add_flowers(node: MeshInstance3D, buffer: PackedFloat32Array) -> void:
    if _flower_mesh == null:
        _flower_mesh = Job.new().flower_mesh()
        _flower_mesh.surface_set_material(0,_plants)
    var plants := MultiMeshInstance3D.new()
    plants.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var instances := MultiMesh.new()
    instances.transform_format = MultiMesh.TRANSFORM_3D
    instances.use_colors = true
    instances.mesh = _flower_mesh
    instances.instance_count = buffer.size() >> 4
    instances.buffer = buffer
    plants.multimesh = instances
    if node is SectorPage:
        node.attach(plants)
    else:
        node.add_child(plants)


# O raio da simulação delimita todos os pixels brancos da máscara. Fora dele,
# o relevo opaco pode usar o teste de profundidade antecipado. Flores mantêm alpha.
func _check_bounds(node: MeshInstance3D, dirty := Rect2()) -> void:
    var center := Vector2(_mask_center*16)+Vector2(8,8)
    var radius := float(world.render_distance*16+10)
    if node.mesh != null:
        # A câmera pode percorrer 256 blocos antes de _select_pages rodar de novo.
        var offset := (Vector2i(floori(node.position.x)>>8,floori(node.position.z)>>8)-_origin).abs()
        var gap := Vector2i(maxi(0,offset.x-1),maxi(0,offset.y-1))
        if gap.length_squared() > 9:
            if node.material_override != _far:
                node.material_override = _far
        else:
            _check_part(node,node.position,center,radius)
    elif node is SectorPage:
        var filtered := dirty.has_area()
        var origin := node.position
        dirty.position -= Vector2(origin.x,origin.z)
        for i in node.parts.size():
            if filtered and not dirty.intersects(node.footprints[i],true):
                continue
            var part: GeometryInstance3D = node.parts[i]
            if part is MeshInstance3D:
                _check_part(part,origin,center,radius)
            elif part is MultiMeshInstance3D:
                var bounds: AABB = part.get_aabb()
                part.visible = not bounds.has_volume() or _coverage(origin+bounds.position,origin+bounds.end) != Coverage.FULL


func _check_part(part: MeshInstance3D, origin: Vector3, center: Vector2, radius: float) -> void:
    var bounds := part.get_aabb()
    var lo := origin + bounds.position
    var hi := origin + bounds.end
    var masked := hi.x>=center.x-radius and lo.x<=center.x+radius and hi.z>=center.y-radius and lo.z<=center.y+radius
    var coverage := _coverage(lo,hi) if masked else Coverage.EMPTY
    if part is BackFaces:
        part.covered = coverage == Coverage.FULL
        part.update_side(_eye_cell)
    elif part is BottomFaces:
        part.covered = coverage == Coverage.FULL
        part.update_height(_eye_floor)
    elif part.get_parent() != self:
        part.visible = coverage != Coverage.FULL
    var desired: Material = _outside if coverage == Coverage.EMPTY else null
    if part.material_override != desired:
        part.material_override = desired


func _evict_hidden() -> void:
    var remaining: float = INF
    for patch: Vector2i in _pages.keys():
        var page: Dictionary = _pages[patch]
        if page.node.visible:
            continue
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
        return tr("Memória Godot: %.1f MiB") % (float(engine_bytes) / 1048576.0)
    return tr("RAM contabilizada (parcial): %.1f MiB") % (float(tracked) / 1048576.0)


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
        if _next.get(patch) == key:
            continue
        discard.append(key)
        _bytes -= int(_cache[key].bytes)
        if _bytes <= limit:
            break
    for key in discard:
        _cache.erase(key)
