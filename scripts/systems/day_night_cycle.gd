extends Node3D
## Ciclo de dia e noite: rotação do sol e da lua, cor do céu e iluminação do terreno.
## time_of_day: 0.25 = nascer do sol, 0.5 = meio-dia, 0.75 = pôr do sol, 0.0 = meia-noite.

const TICKS_PER_DAY := 24000
const CALENDAR_SAVE_KEY := "world_calendar_day_v1"
const MAX_CALENDAR_DAY := 2147483646
var time_of_day: float = 0.30
var calendar_day: int = 0
## Duração de um dia completo, em segundos.
var day_length: float = 720.0
var running: bool = true
var cycle_enabled := true
var daylight: float = 1.0
var underwater: bool = false
var cloud_cover: float = 0.0
var lightning: float = 0.0

var world: Node3D = null
var camera: Camera3D = null
var env: Environment = null
var _gradient: ShaderMaterial
var _last_sky := Color(-1,-1,-1)
var _clouds: MultiMeshInstance3D
var _cloud_mat: ShaderMaterial
@onready var _settings: Node = self.get_node("/root/Settings")
var _last_cloud_tint := Color.TRANSPARENT
var _last_angle := -100.0
var _last_clear := false
var _living := false
var _last_ambient_color := Color.TRANSPARENT
var _last_ambient_energy := -1.0


func setup(p_world: Node3D, p_camera: Camera3D, p_env: Environment) -> void:
    world = p_world
    _living = world != null and world.get("living") == true
    camera = p_camera
    env = p_env
    if env != null:
        var shader := Shader.new()
        shader.code = """
shader_type sky;
uniform vec4 horizon : source_color = vec4(0.65,0.80,0.94,1.0);
uniform vec4 zenith : source_color = vec4(0.25,0.49,0.81,1.0);
uniform vec3 solar_axis = vec3(1.0,0.0,0.0);
uniform vec4 solar_color : source_color = vec4(1.0,0.95,0.75,1.0);
uniform vec4 moon_color : source_color = vec4(0.85,0.90,1.0,1.0);
uniform bool clear_sky = true;
void sky() {
    float height = smoothstep(-0.12,0.86,EYEDIR.y);
    COLOR = mix(horizon.rgb,zenith.rgb,height);
    // Projeção no fundo do céu, sempre atrás de terreno, água e nuvens.
    float alignment = dot(EYEDIR, solar_axis);
    if (clear_sky && abs(alignment) > 0.98 && EYEDIR.y > -0.025) {
        vec3 right_axis = normalize(cross(solar_axis, vec3(0.0,1.0,0.0)));
        vec3 up_axis = cross(right_axis, solar_axis);
        vec2 projected = abs(vec2(dot(EYEDIR,right_axis),dot(EYEDIR,up_axis)));
        float half_size = alignment > 0.0 ? 0.11 : 0.075;
        if (max(projected.x,projected.y) < half_size * abs(alignment)) {
            COLOR = alignment > 0.0 ? solar_color.rgb : moon_color.rgb;
        }
    }
}
"""
        _gradient = ShaderMaterial.new()
        _gradient.shader = shader
        var background := Sky.new()
        background.radiance_size = Sky.RADIANCE_SIZE_32
        background.sky_material = _gradient
        env.sky = background
        env.background_mode = Environment.BG_SKY
        env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        env.ambient_light_sky_contribution = 0.0
        _last_ambient_color = Color.TRANSPARENT
        _last_ambient_energy = -1.0
        env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
    _make_clouds()
    update_sky(0.0)


func solar_direction() -> Vector3:
    var angle := (time_of_day - .25)*TAU
    if _living:
        return Vector3(.657*cos(angle),.351*sin(angle),-.754*cos(angle)).normalized()
    return Vector3(cos(angle),sin(angle),.25).normalized()


func _make_clouds() -> void:
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 camera_xz;
varying float face;
void vertex() {
    vec2 anchor = INSTANCE_CUSTOM.xy * 1024.0;
    vec2 center = mod(anchor + vec2(TIME*0.85,TIME*0.19) - camera_xz + 512.0,1024.0) - 512.0;
    // Compensa a escala e a origem de cada caixa no MultiMesh.
    VERTEX.xz += (center - anchor) / vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz));
    face = 0.80 + 0.15*NORMAL.y + 0.05*NORMAL.x;
}
void fragment() { ALBEDO = tint.rgb * face; }
"""
    _cloud_mat = ShaderMaterial.new()
    _cloud_mat.shader = shader
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_custom_data = true
    mm.mesh = BoxMesh.new()
    const CLOUD_COUNT := 80
    mm.instance_count = CLOUD_COUNT * 4
    var rng := RandomNumberGenerator.new()
    rng.seed = 19573
    for i in range(CLOUD_COUNT):
        var cx := rng.randf()*1024.0
        var cz := rng.randf()*1024.0
        var y := rng.randf_range(0.0,16.0)
        for j in range(4):
            var dims := Vector3(rng.randf_range(20,42), rng.randf_range(3,9), rng.randf_range(16,37))
            var pos := Vector3(cx + j*12.0,y + rng.randf_range(0,3),cz + rng.randf_range(-9,9))
            mm.set_instance_transform(i*4+j,Transform3D(Basis.from_scale(dims),pos))
            mm.set_instance_custom_data(i*4+j,Color(cx/1024.0,cz/1024.0,0,1))
    _clouds = MultiMeshInstance3D.new()
    _clouds.multimesh = mm
    _clouds.material_override = _cloud_mat
    _clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _clouds.custom_aabb = AABB(Vector3(-600,-16,-600), Vector3(1200,60,1200))
    add_child(_clouds)


func _process(delta: float) -> void:
    update_sky(delta)
    if _clouds != null and _clouds.visible and camera != null and global_position != camera.global_position:
        global_position = camera.global_position
        _clouds.position.y = 150.0-global_position.y
        _cloud_mat.set_shader_parameter("camera_xz",Vector2(global_position.x,global_position.z))


func daytime_ticks() -> int:
    # Clamp only the rounding at the end of the day; the day flips at dawn.
    return clampi(floori(fposmod(time_of_day - 0.25, 1.0) * TICKS_PER_DAY + 0.0000001), 0, TICKS_PER_DAY - 1)


func restore_calendar(day: Variant) -> void:
    calendar_day = 0
    if not (day is int or day is float) or not is_finite(float(day)):
        return
    if float(day) >= 0.0 and float(day) <= float(MAX_CALENDAR_DAY):
        calendar_day = int(day)


func set_calendar_ticks(ticks: int) -> void:
    @warning_ignore("integer_division")
    calendar_day = clampi(ticks / TICKS_PER_DAY, 0, MAX_CALENDAR_DAY)
    set_daytime_ticks(posmod(ticks, TICKS_PER_DAY))


func set_daytime_ticks(ticks: int) -> void:
    time_of_day = fposmod(0.25 + float(ticks) / TICKS_PER_DAY, 1.0)


func add_time_ticks(ticks: int) -> void:
    set_calendar_ticks(calendar_day * TICKS_PER_DAY + daytime_ticks() + ticks)


func wake_next_morning(sleep_day: int) -> void:
    calendar_day = mini(maxi(calendar_day, sleep_day + 1), MAX_CALENDAR_DAY)
    set_daytime_ticks(1000)


func _advance_time(days: float) -> void:
    if days <= 0.0:
        return
    var next := time_of_day + days
    # Ordinary frames avoid the extra calendar arithmetic until crossing dawn.
    if days >= 1.0 or (time_of_day < 0.25 and next >= 0.25) or next >= 1.25:
        var dawns := floori(next - 0.25) - floori(time_of_day - 0.25)
        calendar_day = mini(calendar_day + dawns, MAX_CALENDAR_DAY)
    time_of_day = fposmod(next, 1.0)


func update_sky(delta: float) -> void:
    if running and cycle_enabled:
        _advance_time(delta / maxf(day_length, 10.0))
    var ang: float = (time_of_day - 0.25) * TAU
    var elev: float = sin(ang)
    daylight = smoothstep(-0.18, 0.25, elev)
    var twi: float = 1.0 - smoothstep(0.0, 0.35, absf(elev))
    var col: Color = Color(0.015, 0.025, 0.07).lerp(Color(0.50, 0.72, 0.96), daylight)
    if _living:
        col = col.lerp(Color("#287dc8"),daylight)
    col = col.lerp(Color(0.95, 0.5, 0.3), twi * 0.5)
    col = col.lerp(Color(0.30, 0.38, 0.48) * lerpf(0.32, 1.0, daylight), cloud_cover * 0.78)
    col = col.lerp(Color(0.82, 0.87, 1.0), lightning)
    if underwater:
        col = Color(0.08, 0.24, 0.45).lerp(Color(0.02, 0.05, 0.12), 1.0 - daylight)
    if _clouds != null:
        _clouds.visible = not underwater and _settings.show_clouds
    if _clouds != null and _clouds.visible:
        var cloud_tint := Color("#344261").lerp(Color("#fff7e5"), daylight)
        cloud_tint = cloud_tint.lerp(Color("#f6be90"), twi*0.5).darkened(cloud_cover*0.46)
        cloud_tint = cloud_tint.lerp(Color.WHITE, lightning * 0.8)
        if cloud_tint != _last_cloud_tint:
            _last_cloud_tint = cloud_tint
            _cloud_mat.set_shader_parameter("tint", cloud_tint)
    if _gradient != null and Vector3(col.r-_last_sky.r,col.g-_last_sky.g,col.b-_last_sky.b).length_squared() > 0.00008:
        _last_sky = col
        var horizon := col.lerp(Color("#dae7ef"),daylight*0.36*(1.0-cloud_cover))
        if _living:
            horizon = horizon.lerp(Color("#c9e8fa"),daylight*(1.0-cloud_cover))
        if underwater:
            horizon = col
        _gradient.set_shader_parameter("horizon",horizon)
        if world != null:
            world.set_haze(Vector3(horizon.r,horizon.g,horizon.b))
        _gradient.set_shader_parameter("zenith",col.darkened(0.15))
    if world != null:
        var tint: Vector3 = Vector3(0.65, 0.78, 1.0).lerp(Vector3.ONE, daylight)
        var weather_light: float = lerpf(1.0, 0.63, cloud_cover)
        world.set_lighting(lerpf(0.14, 1.0, daylight) * weather_light + lightning * 0.6, tint)
    # O terreno usa shaders próprios. Modelos 3D nativos precisam de uma
    # luz ambiente não preta para exibir as cores, inclusive em cavernas.
    if env != null:
        var ambient := Color("#a6bbde").lerp(Color("#fff3df"), daylight)
        if underwater:
            ambient = ambient.lerp(Color("#7da9da"), 0.42)
        var energy := lerpf(0.42, 0.93, daylight) * lerpf(1.0, 0.80, cloud_cover) + lightning * 0.30
        if absf(energy - _last_ambient_energy) > 0.005:
            env.ambient_light_energy = energy
            _last_ambient_energy = energy
        if absf(ambient.r - _last_ambient_color.r) + absf(ambient.g - _last_ambient_color.g) \
                + absf(ambient.b - _last_ambient_color.b) > 0.009:
            env.ambient_light_color = ambient
            _last_ambient_color = ambient
    var clear := not underwater and cloud_cover < 0.60
    if _gradient != null and (absf(ang - _last_angle) > 0.00045 or clear != _last_clear):
        _last_angle = ang
        _last_clear = clear
        _gradient.set_shader_parameter("clear_sky", clear)
        var sun := solar_direction()
        _gradient.set_shader_parameter("solar_axis", sun)
        if _living:
            world.mat_opaque.set_shader_parameter("living_sun",sun)
            world.mat_trans.set_shader_parameter("living_sun",sun)
            world.solar_changed.emit(sun)
        _gradient.set_shader_parameter("solar_color", Color(1.0, 0.95, 0.75).lerp(Color(1.0, 0.6, 0.3), twi))


## 0.0 .. 1.0 (1 = pleno dia)
func get_daylight() -> float:
    return daylight


func is_night() -> bool:
    return daylight < 0.3


func clock_text() -> String:
    var hours: float = fposmod(time_of_day * 24.0 + 0.0, 24.0)
    return "%02d:%02d" % [int(hours), int((hours - floorf(hours)) * 60.0)]
