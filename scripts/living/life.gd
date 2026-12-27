extends Node3D
## Fauna visual do Mundo Vivo. Usa o índice de flores das abelhas, sem
## alterar a simulação. A queda de pétalas continua em cherry_petals.gd.

const BUTTERFLIES := 24
const FIREFLIES := 92
const RANGE_SQ := 38.0 * 38.0
const SCAN_INTERVAL := 0.30
const CHUNKS_PER_FRAME := 5
const FLOWERS_PER_CHUNK := 128

# As trajetórias, asas e pulsos são calculados no shader. Cada instância
# guarda a posição da flor, uma fase normalizada e o lado da asa.
const FLIGHT := """
uniform float clock;
vec3 orbit(float h, out vec3 radial) {
    float theta = h + clock * 0.76;
    float radius = 0.5 + 0.48 * sin(theta * 0.68);
    radial = vec3(cos(theta), 0.0, sin(theta));
    return radial * radius + vec3(0.0, 1.14 + radius * 0.72 + 0.18 * cos(theta * 3.0), 0.0);
}
"""

const WINGS := """
shader_type spatial;
render_mode unshaded, cull_disabled;
""" + FLIGHT + """
varying vec3 tint;
void vertex() {
    float h = INSTANCE_CUSTOM.x * 51.0;
    float side = INSTANCE_CUSTOM.y * 2.0 - 1.0;
    vec3 radial;
    vec3 center = orbit(h, radial);
    vec3 tangent = vec3(-radial.z, 0.0, radial.x);
    float flap = 0.66 + 0.6 * cos(clock * 16.0 + h);
    float span = 0.094 + VERTEX.x * 0.19;
    VERTEX = center + tangent * (VERTEX.y * 0.23)
        + radial * (side * span * cos(flap)) + vec3(0.0, span * sin(flap), 0.0);
    tint = mod(h, 3.0) > 1.5 ? vec3(1.0, 0.61, 0.12) : vec3(0.23, 0.85, 1.0);
}
void fragment() {
    vec2 p = min(floor(UV * 6.0), vec2(5.0));
    if (p.x + p.y < 2.0 || abs(p.y - p.x) > 4.0 || (p.y == 2.0 && p.x >= 4.0)) {
        discard;
    }
    bool edge = p.x == 0.0 || p.y == 5.0 || p.x == 5.0 || p.y == 0.0;
    vec3 color = edge ? mix(tint, vec3(0.16, 0.09, 0.13), 0.86) : tint;
    ALBEDO = p.x == 4.0 && p.y == 4.0 ? vec3(1.0) : color;
    // Desenhar as asas no passe de transparências, fora da captura opaca
    // que o reflexo de compatibilidade usa para reconstruir a paisagem.
    ALPHA = 1.0;
}
"""

const GLOW := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
""" + FLIGHT + """
void vertex() {
    float h = INSTANCE_CUSTOM.x * 51.0;
    vec3 radial;
    vec3 center = orbit(h, radial);
    float size = 0.38 + 0.20 * sin(clock * 3.0 + h);
    VERTEX = center + size * (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y);
}
void fragment() {
    float r = length(UV - vec2(0.5));
    ALBEDO = vec3(1.35, 1.0, 0.31);
    ALPHA = min(1.0, (1.0 - smoothstep(0.06, 0.5, r)) * 0.62 + step(r, 0.125));
}
"""

var _world: Node3D
var _camera: Camera3D
var _sky: Node3D
var _settings: Node
var _view := MultiMeshInstance3D.new()
var _batch := MultiMesh.new()
var _wings := ShaderMaterial.new()
var _glow := ShaderMaterial.new()
var _day := true
var _clock := 0.0
var _cooldown := 0.0
var _revision := -1
var _origin := Vector3.ZERO
var _center := Vector2i.ZERO
var _next_chunk := 25
var _nearby: Array[Vector4] = []


func setup(world: Node3D, camera: Camera3D, sky: Node3D) -> void:
    _world = world
    _camera = camera
    _sky = sky
    _wings.shader = Shader.new()
    _wings.shader.code = WINGS
    _wings.render_priority = 2
    _glow.shader = Shader.new()
    _glow.shader.code = GLOW
    _batch.transform_format = MultiMesh.TRANSFORM_3D
    _batch.use_custom_data = true
    _batch.mesh = QuadMesh.new()
    _batch.instance_count = maxi(2 * BUTTERFLIES, FIREFLIES)
    _batch.visible_instance_count = 0
    _view.multimesh = _batch
    _view.material_override = _wings
    _view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _view.extra_cull_margin = 3.0
    add_child(_view)
    _settings = world.get_node("/root/Settings")
    _settings.changed.connect(_on_settings_changed)
    _on_settings_changed()


func _on_settings_changed() -> void:
    visible = _settings.living_particles
    set_process(visible)
    if not visible:
        _batch.visible_instance_count = 0
        _next_chunk = 25
        _revision = -1
        _cooldown = 0.0
        _nearby.clear()


func _visit(key: Vector2i) -> void:
    var chunk = _world.chunks.get(key)
    if chunk == null:
        return
    var budget := FLOWERS_PER_CHUNK
    for cell: int in chunk.flowers:
        if budget == 0:
            break
        budget -= 1
        var x := key.x * 16 + (cell & 15) + 0.5
        var z := key.y * 16 + ((cell >> 4) & 15) + 0.5
        var y := cell >> 8
        if absf(y - _origin.y) > 24.0:
            continue
        var dist := (x - _origin.x) * (x - _origin.x) + (z - _origin.z) * (z - _origin.z)
        if dist <= RANGE_SQ and absf(sin(x * 27.41 + z * 11.763)) >= 0.77:
            _nearby.append(Vector4(dist, x, y, z))


func _publish(day: bool) -> void:
    _day = day
    _view.material_override = _wings if day else _glow
    _nearby.sort()
    var count := 0
    for i in mini(_nearby.size(), BUTTERFLIES if day else FIREFLIES):
        var p := _nearby[i]
        var transform_at := Transform3D(Basis.IDENTITY, Vector3(p.y, p.z, p.w))
        var phase := absf(sin(p.y * 27.41 + p.w * 11.763))
        for side in range(2 if day else 1):
            _batch.set_instance_transform(count, transform_at)
            _batch.set_instance_custom_data(count, Color(phase, side, 0, 1))
            count += 1
    _batch.visible_instance_count = count


func _process(delta: float) -> void:
    _clock += delta
    _cooldown -= delta
    var day: bool = _sky.daylight > 0.5
    if _next_chunk == 25 and _cooldown <= 0.0:
        _cooldown = SCAN_INTERVAL
        var pos := _camera.global_position
        if _revision != _world.terrain_revision or pos.distance_squared_to(_origin) >= 16.0:
            _revision = _world.terrain_revision
            _origin = pos
            _center = Vector2i(floori(pos.x) >> 4, floori(pos.z) >> 4)
            _next_chunk = 0
            _nearby.clear()
    if _next_chunk < 25:
        # O lote anterior permanece visível enquanto a nova janela é lida.
        for i in range(_next_chunk, mini(25, _next_chunk + CHUNKS_PER_FRAME)):
            _visit(_center + Vector2i(i % 5 - 2, floori(i / 5.0) - 2))
            _next_chunk += 1
        if _next_chunk == 25:
            _publish(day)
    elif day != _day:
        _publish(day)
    if _batch.visible_instance_count:
        var material := _wings if _day else _glow
        material.set_shader_parameter("clock", _clock)
