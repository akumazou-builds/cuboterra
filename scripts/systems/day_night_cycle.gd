extends Node3D
## Ciclo de dia e noite: rotação do sol e da lua, cor do céu e iluminação do terreno.
## time_of_day: 0.25 = nascer do sol, 0.5 = meio-dia, 0.75 = pôr do sol, 0.0 = meia-noite.

var time_of_day: float = 0.30
## Duração de um dia completo, em segundos.
var day_length: float = 720.0
var running: bool = true
var daylight: float = 1.0
var underwater: bool = false
var cloud_cover: float = 0.0
var lightning: float = 0.0

var world: Node3D = null
var camera: Camera3D = null
var env: Environment = null
var _sun: MeshInstance3D = null
var _moon: MeshInstance3D = null
var _sun_mat: StandardMaterial3D = null
var _sky_dist: float = 150.0


func setup(p_world: Node3D, p_camera: Camera3D, p_env: Environment) -> void:
    world = p_world
    camera = p_camera
    env = p_env
    _sun = _make_body(Color(1.0, 0.95, 0.75))
    _sun_mat = _sun.material_override
    _moon = _make_body(Color(0.85, 0.9, 1.0))
    set_far(camera.far)
    update_sky(0.0)


func _make_body(color: Color) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var q := QuadMesh.new()
    q.size = Vector2(1.0, 1.0)
    mi.mesh = q
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.albedo_color = color
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    mi.material_override = m
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mi)
    return mi


func set_far(far: float) -> void:
    _sky_dist = far * 0.8


func _process(delta: float) -> void:
    if camera != null:
        global_position = camera.global_position
    update_sky(delta)


func update_sky(delta: float) -> void:
    if running:
        time_of_day = fposmod(time_of_day + delta / maxf(day_length, 10.0), 1.0)
    var ang: float = (time_of_day - 0.25) * TAU
    var elev: float = sin(ang)
    daylight = smoothstep(-0.18, 0.25, elev)
    var twi: float = 1.0 - smoothstep(0.0, 0.35, absf(elev))
    var col: Color = Color(0.015, 0.025, 0.07).lerp(Color(0.50, 0.72, 0.96), daylight)
    col = col.lerp(Color(0.95, 0.5, 0.3), twi * 0.5)
    col = col.lerp(Color(0.30, 0.38, 0.48) * lerpf(0.32, 1.0, daylight), cloud_cover * 0.78)
    col = col.lerp(Color(0.82, 0.87, 1.0), lightning)
    if underwater:
        col = Color(0.08, 0.24, 0.45).lerp(Color(0.02, 0.05, 0.12), 1.0 - daylight)
    if env != null:
        env.background_color = col
    if world != null:
        var tint: Vector3 = Vector3(0.65, 0.78, 1.0).lerp(Vector3.ONE, daylight)
        var weather_light: float = lerpf(1.0, 0.63, cloud_cover)
        world.set_lighting(lerpf(0.14, 1.0, daylight) * weather_light + lightning * 0.6, tint)
    if _sun != null:
        var dir: Vector3 = Vector3(cos(ang), sin(ang), 0.25).normalized()
        _sun.position = dir * _sky_dist
        _moon.position = -dir * _sky_dist
        _sun.scale = Vector3.ONE * (_sky_dist * 0.22)
        _moon.scale = Vector3.ONE * (_sky_dist * 0.15)
        _sun.look_at(global_position, Vector3.UP)
        _moon.look_at(global_position, Vector3.UP)
        _sun.visible = elev > -0.12 and cloud_cover < 0.60
        _moon.visible = elev < 0.12 and cloud_cover < 0.60
        _sun_mat.albedo_color = Color(1.0, 0.95, 0.75).lerp(Color(1.0, 0.6, 0.3), twi)


## 0.0 .. 1.0 (1 = pleno dia)
func get_daylight() -> float:
    return daylight


func is_night() -> bool:
    return daylight < 0.3


func clock_text() -> String:
    var hours: float = fposmod(time_of_day * 24.0 + 0.0, 24.0)
    return "%02d:%02d" % [int(hours), int((hours - floorf(hours)) * 60.0)]
