extends Node3D
## Só mantém prazos para colunas de cerejeira próximas e com chão disponível.
const Ids = preload("res://scripts/core/ids.gd")
const INTERVAL := 120.0
const RADIUS := 8
const MAX_PARTICLES := 96
const BUDGET := 8
var game: Node
var _center := Vector2i.ZERO
var _tracked: Dictionary = {}
var _work: Dictionary = {}
var _deadlines: Dictionary = {}
var _wake := Timer.new()
var _window_dirty := true
var _visual_dirty := true
var _batch := MultiMesh.new()
var _material := ShaderMaterial.new()


func setup(session: Node) -> void:
    game = session
    game.world.surface_window_changed.connect(_window)
    game.world.simulation_activated.connect(_activate)
    game.world.block_changed.connect(_edit)
    _wake.one_shot = true
    _wake.timeout.connect(_expire)
    add_child(_wake)
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock;
void vertex() {
    float t = fract(clock * 0.24 + INSTANCE_CUSTOM.x);
    float a = 6.283185 * (t + INSTANCE_CUSTOM.y);
    VERTEX.x += 0.34 * sin(a) + 0.10 * sin(a * 3.0);
    VERTEX.z += 0.31 * cos(a);
    VERTEX.y -= t * INSTANCE_CUSTOM.z;
}
void fragment() { ALBEDO = COLOR.rgb; }
"""
    _material.shader = shader
    var mesh := BoxMesh.new()
    mesh.size = Vector3(0.093, 0.028, 0.064)
    mesh.material = _material
    _batch.transform_format = MultiMesh.TRANSFORM_3D
    _batch.use_custom_data = true
    _batch.use_colors = true
    _batch.mesh = mesh
    _batch.instance_count = MAX_PARTICLES
    _batch.visible_instance_count = 0
    var view := MultiMeshInstance3D.new()
    view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    view.extra_cull_margin = 16.0
    view.multimesh = _batch
    add_child(view)


func _window() -> void:
    _window_dirty = true
    set_process(true)


func _active(key: Vector2i) -> bool:
    return key.distance_squared_to(_center) <= RADIUS * RADIUS and game.world.is_simulation_active(key.x * 16, key.y * 16)


func _activate(key: Vector2i) -> void:
    if _tracked.has(key) or not _active(key):
        return
    var chunk = game.world.chunks[key]
    if chunk.cherry_columns.is_empty():
        return
    _tracked[key] = {}
    for col: int in chunk.cherry_columns:
        _work[key * 16 + Vector2i(col & 15, col >> 4)] = true
    set_process(true)


func _refresh() -> void:
    _window_dirty = false
    var focus: Vector3 = game.world.focus
    _center = Vector2i(floori(focus.x) >> 4, floori(focus.z) >> 4)
    for key: Vector2i in _tracked.keys():
        if not _active(key):
            for at: Vector2i in _tracked[key]:
                _deadlines.erase(at)
            _tracked.erase(key)
    for dz in range(-RADIUS, RADIUS + 1):
        for dx in range(-RADIUS, RADIUS + 1):
            _activate(_center + Vector2i(dx,dz))
    _visual_dirty = true


func _edit(pos: Vector3i, old: int, current: int) -> void:
    var key := Vector2i(pos.x >> 4, pos.z >> 4)
    if not _tracked.has(key):
        if current == Ids.CHERRY_LEAVES:
            _activate(key)
        return
    var at := Vector2i(pos.x, pos.z)
    if old == Ids.CHERRY_LEAVES or current == Ids.CHERRY_LEAVES or _tracked[key].has(at):
        _work[at] = true
        set_process(true)


func _landing(at: Vector2i, leaf: int) -> int:
    for y in range(leaf - 1, maxi(0, leaf - 17), -1):
        var id: int = game.world.get_block(at.x, y, at.y)
        if id == Ids.AIR or Ids.is_petal(id):
            continue
        if id in [Ids.GRASS, Ids.DIRT, Ids.STONE, Ids.SAND, Ids.GRAVEL, Ids.MYCELIUM] and y + 1 < leaf:
            return y + 1
        break
    return -1


func _update_column(at: Vector2i) -> void:
    var key := Vector2i(at.x >> 4, at.y >> 4)
    if not _tracked.has(key) or not _active(key):
        return
    var col := (at.x & 15) + ((at.y & 15) << 4)
    var leaf: int = game.world.chunks[key].cherry_columns.get(col, -1)
    var previous: Vector2i = _tracked[key].get(at, Vector2i(-1,-1))
    var ground := _landing(at, leaf) if leaf >= 0 else -1
    if previous != Vector2i(leaf, ground):
        _visual_dirty = true
        _deadlines.erase(at)
    if leaf < 0:
        _tracked[key].erase(at)
        return
    _tracked[key][at] = Vector2i(leaf, ground)
    if ground < 0:
        return
    var id: int = game.world.get_block(at.x, ground, at.y)
    if id == Ids.PETAL_LAST or (id != Ids.AIR and not Ids.is_petal(id)):
        _deadlines.erase(at)
        return
    if not _deadlines.has(at):
        _deadlines[at] = game.play_time + INTERVAL
    elif game.play_time >= _deadlines[at]:
        var next := Ids.PETAL_FIRST if id == Ids.AIR else id + 1
        _deadlines.erase(at)
        game.world.set_block(at.x, ground, at.y, next)


func _expire() -> void:
    # Os prazos entram em ordem crescente. Apenas os vencidos vão à fila.
    for at: Vector2i in _deadlines:
        if _deadlines[at] > game.play_time or _work.size() >= BUDGET:
            break
        _work[at] = true
    set_process(true)


func _visuals() -> void:
    _visual_dirty = false
    var count := 0
    var nearest := _tracked.keys()
    nearest.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(_center) < b.distance_squared_to(_center))
    for key: Vector2i in nearest:
        if key.distance_squared_to(_center) > RADIUS * RADIUS:
            continue
        for at: Vector2i in _tracked[key]:
            var gap: Vector2i = _tracked[key][at]
            if gap.y < 0:
                continue
            var phase := float(hash(at) & 1023) / 1024.0
            var spawn := Vector3(at.x + 0.5, gap.x - 0.04, at.y + 0.5)
            _batch.set_instance_transform(count, Transform3D(Basis(Vector3.UP, phase * TAU), spawn))
            _batch.set_instance_custom_data(count, Color(phase, 1.0 - phase, gap.x - gap.y - 0.12, 1))
            _batch.set_instance_color(count, Color("#f08ba4").lerp(Color("#ffe6e1"), phase))
            count += 1
            if count == MAX_PARTICLES:
                break
        if count == MAX_PARTICLES:
            break
    _batch.visible_instance_count = count


func _process(_delta: float) -> void:
    if not game.started:
        return
    if _window_dirty:
        _refresh()
    for i in range(mini(BUDGET, _work.size())):
        var at: Vector2i = _first_work()
        _work.erase(at)
        _update_column(at)
    if _deadlines.is_empty() and not _wake.is_stopped():
        _wake.stop()
    if _wake.is_stopped() and not _deadlines.is_empty():
        _wake.start(maxf(0.05, _first_deadline() - game.play_time))
    if _visual_dirty:
        _visuals()
    if _batch.visible_instance_count > 0:
        _material.set_shader_parameter("clock", fmod(game.play_time, 1000.0))
    elif _work.is_empty():
        set_process(false)


func _first_deadline() -> float:
    for at in _deadlines:
        return _deadlines[at]
    return game.play_time + INTERVAL


func _first_work() -> Vector2i:
    for at in _work:
        return at
    return Vector2i.ZERO
