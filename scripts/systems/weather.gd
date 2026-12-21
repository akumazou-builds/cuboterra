extends Node3D
## Precipitação local em uma MultiMesh. Neve acumula em pequenas amostras do terreno carregado.

signal energy_wind_changed

const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")

const Forecast = preload("res://scripts/systems/regional_weather.gd")
const Kind = Forecast.Kind

const PARTICLE_LIMIT := 400
const PARTICLE_INTERVAL := 1.0 / 30.0
const SNOW_INTERVAL := 0.50
const WEATHER_LABELS := ["Limpo", "Chuva leve", "Chuva forte", "Tempestade", "Neve"]

var game: Node
var kind: Kind = Kind.CLEAR
var intensity: float = 0.0
var climate: Forecast
var cycle_enabled := true
var _frozen_kind := -1
var _region := Vector2i(2147483647, 2147483647)
var _thunder_clock: float = 0.0
var _thunder_delay: float = -1.0
var _particle_clock: float = 0.0
var _snow_clock: float = 0.0
var _snow_patch: Vector2i
var _patch_ticks: int = 0
var _rng := RandomNumberGenerator.new()
var _visual_rng := RandomNumberGenerator.new()
var _points := PackedVector3Array()
var _floors := PackedFloat32Array()
var _instance := MultiMeshInstance3D.new()
var _batch := MultiMesh.new()
var _material := StandardMaterial3D.new()
var _rain_mesh := BoxMesh.new()
var _snow_mesh := BoxMesh.new()
var _active_count: int = 0
var _center := Vector3.ZERO


func setup(game_world: Node, seed_value: int) -> void:
    game = game_world
    _rng.seed = seed_value ^ 0x79A30B
    _visual_rng.seed = seed_value ^ 0x3C6E21
    climate = Forecast.new(seed_value, game.meta.get("weather", {}))
    _rain_mesh.size = Vector3(0.021, 0.58, 0.021)
    _snow_mesh.size = Vector3(0.064, 0.064, 0.064)
    _material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _material.albedo_color = Color(0.62, 0.77, 0.91, 0.54)
    _rain_mesh.material = _material
    _snow_mesh.material = _material
    _batch.transform_format = MultiMesh.TRANSFORM_3D
    _batch.mesh = _rain_mesh
    _batch.instance_count = PARTICLE_LIMIT
    _batch.visible_instance_count = 0
    _instance.multimesh = _batch
    _instance.custom_aabb = AABB(Vector3(-45, -15, -45), Vector3(90, 36, 90))
    _instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_instance)
    _points.resize(PARTICLE_LIMIT)
    _floors.resize(PARTICLE_LIMIT)


func description() -> String:
    return WEATHER_LABELS[kind]


func _process(delta: float) -> void:
    if not game.started:
        return
    var position_now: Vector3 = game.player.global_position
    var region := Forecast.region_at(floori(position_now.x), floori(position_now.z))
    var changed: bool = cycle_enabled and game.sky.running and climate.advance(delta, game.sky.day_length)
    if changed:
        energy_wind_changed.emit()
    if changed or region != _region:
        _region = region
        _patch_ticks = 0
        if cycle_enabled:
            _set_kind(climate.forecast(region))
    var target: float = _target_intensity()
    intensity = move_toward(intensity, target, delta * 0.38)
    game.sky.cloud_cover = intensity
    _update_thunder(delta)
    if not Settings.weather_particles or kind == Kind.CLEAR or game.player.head_in_water:
        _particle_clock = 0.0
        if _active_count > 0:
            _batch.visible_instance_count = 0
            _active_count = 0
    else:
        _particle_clock += delta
        if _particle_clock >= PARTICLE_INTERVAL:
            var step: float = minf(_particle_clock, 0.10)
            _particle_clock = 0.0
            _draw_precipitation(step)
    if kind == Kind.SNOW:
        _snow_clock += delta
        if _snow_clock >= SNOW_INTERVAL:
            _snow_clock = 0.0
            var p: Vector3 = game.player.global_position
            _deposit_snow(floori(p.x), floori(p.z))


func set_from_command(value: String) -> bool:
    var modes := {"limpo": Kind.CLEAR, "leve": Kind.DRIZZLE, "forte": Kind.RAIN, "tempestade": Kind.STORM, "neve": Kind.SNOW}
    if not modes.has(value):
        return false
    climate.force(modes[value])
    _set_kind(modes[value])
    if not cycle_enabled:
        _frozen_kind = int(kind)
    energy_wind_changed.emit()
    return true


func set_cycle_enabled(enabled: bool, restored: Variant = null) -> void:
    if cycle_enabled == enabled:
        return
    cycle_enabled = enabled
    var p: Vector3 = game.player.global_position
    var region := Forecast.region_at(floori(p.x), floori(p.z))
    if enabled:
        _frozen_kind = -1
        _set_kind(climate.forecast(region))
    else:
        _frozen_kind = int(climate.forecast(region)) if _region.x == 2147483647 else int(kind)
        if restored is int or restored is float:
            var numeric := float(restored)
            if is_finite(numeric) and numeric == floorf(numeric) and numeric >= Kind.CLEAR and numeric <= Kind.SNOW:
                _frozen_kind = int(numeric)
        _set_kind(_frozen_kind as Kind)
    energy_wind_changed.emit()


func save_state() -> Dictionary:
    var state := climate.save_state()
    if not cycle_enabled:
        state["frozen_kind"] = _frozen_kind
    return state


## Vento por região e período já persistidos no clima, sem novo relógio.
func wind_output_at(x: int, z: int) -> int:
    var region := Forecast.region_at(x, z)
    var base := 3 if region == Vector2i.ZERO and climate.period == 0 else posmod(
        hash([climate.world_seed, region, climate.period, 17381]), 5)
    var forecast := climate.forecast(region) if cycle_enabled else kind
    var boost := 2 if forecast == Kind.STORM else 0
    return mini(5, base + boost)


func _set_kind(next: Kind) -> void:
    if kind == next:
        return
    var previous: Kind = kind
    kind = next
    _thunder_delay = -1.0
    _snow_clock = 0.0
    if kind == Kind.STORM:
        _thunder_clock = _rng.randf_range(16.0, 29.0)
    if kind == Kind.CLEAR or kind == Kind.SNOW or previous == Kind.SNOW:
        _batch.visible_instance_count = 0
        _active_count = 0
    _batch.mesh = _snow_mesh if kind == Kind.SNOW else _rain_mesh
    _material.albedo_color = Color(0.91, 0.96, 1, 0.89) if kind == Kind.SNOW else Color(0.62, 0.77, 0.91, 0.54)


func _target_intensity() -> float:
    match kind:
        Kind.DRIZZLE: return 0.31
        Kind.RAIN: return 0.71
        Kind.STORM: return 1.0
        Kind.SNOW: return 0.67
        _: return 0.0


func _update_thunder(delta: float) -> void:
    game.sky.lightning = move_toward(game.sky.lightning, 0.0, delta * 5.0)
    if _thunder_delay >= 0.0:
        _thunder_delay -= delta
        if _thunder_delay <= 0.0:
            _thunder_delay = -1.0
            Sfx.play("thunder", -7.0)
    if kind != Kind.STORM:
        return
    _thunder_clock -= delta
    if _thunder_clock <= 0.0:
        _thunder_clock = _rng.randf_range(35.0, 90.0)
        _thunder_delay = _rng.randf_range(0.35, 1.2)
        game.sky.lightning = 0.63
        var center: Vector3 = game.player.global_position
        var angle: float = _rng.randf_range(0, TAU)
        var distance: float = _rng.randf_range(9.0, 36.0)
        var x: int = floori(center.x + cos(angle) * distance)
        var z: int = floori(center.z + sin(angle) * distance)
        if _rng.randi_range(1, 256) == 1:
            strike_column(x,z)
        else:
            _draw_bolt(Vector3(x, maxf(136.0, center.y + 36.0), z), 16)


func strike_column(x: int, z: int) -> bool:
    var y: int = game.world.column_top(x, z)
    if y < 1:
        return false
    var id: int = game.world.get_block(x, y, z)
    var ground := Vector3(x + 0.5, y + 1.01, z + 0.5)
    _draw_bolt(ground)
    if id != Ids.SNOW and not Ids.is_snow_layer(id):
        return false
    if Ids.is_snow_layer(id):
        ground.y = y + 0.01
    return game.mobs.spawn_snow_guardian(ground)


func _draw_bolt(ground: Vector3, length: int = 70) -> void:
    var line := ImmediateMesh.new()
    line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
    line.surface_add_vertex(Vector3.ZERO)
    var offset := Vector2.ZERO
    for i in range(1, 11):
        offset += Vector2(_visual_rng.randf_range(-3.0, 3.0), _visual_rng.randf_range(-3.0, 3.0))
        line.surface_add_vertex(Vector3(offset.x, float(i) * float(length) / 10.0, offset.y))
    line.surface_end()
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#e7e5fb")
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var bolt := MeshInstance3D.new()
    bolt.mesh = line
    bolt.material_override = material
    bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(bolt)
    bolt.global_position = ground
    var tween := bolt.create_tween()
    tween.tween_interval(0.19)
    tween.tween_callback(bolt.queue_free)


func _draw_precipitation(delta: float) -> void:
    var caps: Array[int] = [105, 240, PARTICLE_LIMIT]
    var count: int = roundi(float(caps[Settings.quality]) * sqrt(intensity))
    var center: Vector3 = game.player.camera.global_position
    if _center.distance_squared_to(center) > 144.0:
        _active_count = 0
    _center = center
    _instance.global_position = center
    var snowy: bool = kind == Kind.SNOW
    var speed: float = 3.9 if snowy else lerpf(16.0, 27.0, intensity)
    var near_spread: float = 12.0 if snowy else 10.0
    var slant: float = 0.14 if kind == Kind.STORM else 0.05
    var tilt := Basis(Vector3.FORWARD, slant)
    var far_tilt := tilt.scaled(Vector3.ONE * 1.65)
    for i in range(count):
        # Um quarto das partículas forma uma cortina mais distante na mesma MultiMesh.
        var far_particle := (i & 3) == 3
        var spread: float = 42.0 if far_particle else near_spread
        var point: Vector3 = _points[i]
        point.y -= speed * delta
        if i >= _active_count or point.y < _floors[i] or point.y < center.y - 10.0 or absf(point.x - center.x) > spread or absf(point.z - center.z) > spread:
            point = _spawn_particle(i, center, spread, i >= _active_count)
        _points[i] = point
        var shape: Basis = far_tilt if far_particle else tilt
        if point.y < _floors[i]:
            shape = Basis.from_scale(Vector3.ZERO)
        _batch.set_instance_transform(i, Transform3D(shape, point - center))
    _active_count = count
    _batch.visible_instance_count = count


func _spawn_particle(index: int, center: Vector3, spread: float, scatter: bool) -> Vector3:
    var x: float = center.x + _visual_rng.randf_range(-spread, spread)
    var z: float = center.z + _visual_rng.randf_range(-spread, spread)
    var top: int = game.world.column_top(floori(x), floori(z))
    var floor_height: float = 160.0 if top < 0 else float(top + 1)
    _floors[index] = floor_height
    var y: float = center.y + _visual_rng.randf_range(10.0, 17.0)
    if scatter and y > floor_height:
        y = _visual_rng.randf_range(maxf(center.y - 7.0, floor_height), y)
    return Vector3(x, y, z)


func _deposit_snow(wx: int, wz: int) -> void:
    if _patch_ticks <= 0 or _snow_patch.distance_squared_to(Vector2i(wx, wz)) > 28 * 28:
        _snow_patch = Vector2i(wx + _rng.randi_range(-17, 17), wz + _rng.randi_range(-17, 17))
        _patch_ticks = 3
    _patch_ticks -= 1
    var placed: int = 0
    for _attempt in range(16):
        var x: int = _snow_patch.x + _rng.randi_range(-4, 4)
        var z: int = _snow_patch.y + _rng.randi_range(-4, 4)
        if _deposit_at(x, z):
            placed += 1
            if placed >= 5:
                break


func _deposit_at(x: int, z: int) -> bool:
    var region := Forecast.region_at(x, z)
    if region != _region and climate.forecast(region) != Kind.SNOW:
        return false
    if not game.world.is_simulation_active(x, z):
        return false
    var y: int = game.world.column_top(x, z)
    if y < 1 or y > 126:
        return false
    var existing: int = game.world.get_block(x, y, z)
    if Ids.is_snow_layer(existing):
        if existing < Ids.SNOW_LAYER_LAST:
            return game.world.set_block(x, y, z, existing + 1)
        return false
    if BlockDB.is_solid_block(existing) and existing != Ids.GLASS:
        return game.world.set_block(x, y + 1, z, Ids.SNOW_LAYER_FIRST)
    return false
