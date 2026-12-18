extends Node3D
## Sentinela de magnetita, carvão e cobre: martelos e placas que protegem o núcleo.
signal fall_finished

const CHARCOAL := Color("#353236")
const MAGNETITE := Color("#56515a")
const GRAY := Color("#777076")
const RUST := Color("#885039")
const COPPER := Color("#b06c45")
const BRONZE := Color("#d89c66")
const SLAG := Color("#584241")
const PATINA := Color("#56776b")
const SCALE := Color("#3c4646")
const CORE := Color("#dba375")
const CORE_EDGE := Color("#eecca0")
const BODY_HOME := Vector3(0.0, 0.44, 0.0)
const FALL_SECONDS := 0.70

static var _parts: Array[ArrayMesh] = []
var _body: MeshInstance3D
var _crown: MeshInstance3D
var _core: MeshInstance3D
var _arms: Array[MeshInstance3D] = []
var _shields: Array[MeshInstance3D] = []
var _tick := 0.0
var _recoil := 0.0
var _strike := 0
var _falling := false


func _ready() -> void:
    if _parts.is_empty():
        _build()
    _part(self, &"Blocks", Vector3.ZERO, 0)
    _body = _part(self, &"Furnace", BODY_HOME, 1)
    _crown = _part(_body, &"Helm", Vector3(0.0, 1.21, -0.044), 2)
    _core = _part(_body, &"Core", Vector3(0.0, 0.64, -0.363), 3)
    for i in 2:
        var side := float(i * 2 - 1)
        var glove := _part(_body, &"LeftHammer" if i == 0 else &"RightHammer", Vector3(side * 0.67, 0.83, -0.027), 4)
        _arms.append(glove)
        var plate := _part(_body, &"LeftShield" if i == 0 else &"RightShield", Vector3(side * 0.43, 0.38, -0.425), 5)
        plate.scale.x = -side
        _shields.append(plate)
    _neutral()
    var actor := get_parent()
    # Forma e momento de cada martelo seguem o índice do impacto, não um relógio visual.
    if actor.has_signal("damaged"):
        actor.connect("damaged", damaged)
    if actor.has_signal("impact_at"):
        actor.connect("impact_at", _on_impact)


func _on_impact(index: int, _point: Vector3, _radius: float) -> void:
    _strike = clampi(index, 0, 2)


func damaged(amount: float) -> void:
    if not _falling and amount > 0.0:
        _recoil = maxf(_recoil, lerpf(0.35, 1.0, clampf(amount / 10.0, 0.0, 1.0)))


func set_pose(delta: float, phase: StringName, progress: float = 0.0) -> void:
    if not is_node_ready() or _falling:
        return
    if phase == &"dead":
        _fall()
        return
    var dt := clampf(delta, 0.0, 0.10)
    if dt == 0.0:
        if phase == &"idle":
            _neutral()
        return
    var p := clampf(progress, 0.0, 1.0)
    _tick = fposmod(_tick + dt * 1.8, TAU)
    var crouch := sin(_tick) * 0.018
    var tilt := sin(_tick + 0.34) * 0.022
    var roll := 0.0
    var helm := 0.0
    var close := 0.32
    var lift := -0.074
    var finesse := 0.0
    var pulse := 0.0
    var speed := 18.0
    match phase:
        &"windup":
            _strike = 0
            var tension := smoothstep(0.02, 0.87, p)
            finesse = smoothstep(0.35, 0.93, p) * sin(p * TAU * 6.0)
            close = lerpf(0.32, 0.012, tension)
            lift += tension * 0.54
            crouch += tension * 0.112
            tilt -= tension * 0.13
            helm = 0.11 * tension
        &"pulse":
            pulse = 1.0 - smoothstep(0.16, 0.87, p)
            crouch += 0.145 * pulse
            tilt += 0.18 * pulse
            roll += (0.0 if _strike == 2 else 1.0 - 2.0 * _strike) * 0.10 * pulse
            close = 0.045
            lift = 0.34 - 0.10 * pulse
            speed = 30.0
        &"exposed":
            var rest := 1.0 - smoothstep(0.72, 1.0, p)
            crouch += rest * 0.12
            tilt += 0.095 * rest
            helm = 0.26 * rest
            close += 0.77 * rest
            lift -= 0.24 * rest
    tilt -= _recoil * 0.27
    roll += _recoil * 0.15
    _recoil *= exp(-22.0 * dt)
    var blend := 1.0 - exp(-speed * dt)
    _body.position.y = lerpf(_body.position.y, BODY_HOME.y - crouch, blend)
    _body.rotation = _body.rotation.lerp(Vector3(tilt, finesse * 0.022, roll), blend)
    _crown.rotation.x = lerpf(_crown.rotation.x, helm, blend)
    _core.scale = _core.scale.lerp(Vector3.ONE * (0.94 + 0.14 * clampf(close, 0.0, 1.0)), blend)
    for i in 2:
        var side := float(i * 2 - 1)
        var hammer := _arms[i]
        var swing := pulse if _strike == i or _strike == 2 else 0.0
        hammer.rotation = hammer.rotation.lerp(
            Vector3(lift - swing * 1.03, side * (0.08 + swing * 0.27), side * (0.11 + finesse * 0.032)), blend)
        _shields[i].rotation.y = lerpf(_shields[i].rotation.y, -side * close, blend)


func _neutral() -> void:
    _tick = 0.0
    _recoil = 0.0
    _strike = 0
    _body.position = BODY_HOME
    _body.rotation = Vector3.ZERO
    _crown.rotation = Vector3.ZERO
    _core.scale = Vector3.ONE
    for i in 2:
        var side := float(i * 2 - 1)
        _arms[i].rotation = Vector3(-0.074, side * 0.08, side * 0.11)
        _shields[i].rotation.y = -side * 0.32


func _fall() -> void:
    _falling = true
    var t := create_tween().set_parallel()
    t.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    t.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
    t.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
    t.tween_property(_body, "position", Vector3(0.04, 0.40, 0.08), 0.63)
    t.tween_property(_body, "scale", Vector3(0.91, 0.72, 0.94), 0.63)
    t.tween_property(_body, "rotation", Vector3(-0.24, 0.07, -0.24), 0.63)
    t.tween_property(_crown, "rotation:x", 0.47, 0.46).set_delay(0.09)
    t.tween_property(_core, "scale", Vector3(0.52, 0.54, 0.74), 0.48)
    for i in 2:
        var side := float(i * 2 - 1)
        t.tween_property(_arms[i], "rotation", Vector3(-0.22, side * 0.17, side * 0.44), 0.52).set_delay(0.06 * i)
        t.tween_property(_shields[i], "rotation:y", -side * 0.96, 0.47).set_delay(0.08 * i)
    t.tween_callback(fall_finished.emit).set_delay(FALL_SECONDS)


static func _part(parent: Node3D, label: StringName, at: Vector3, slot: int) -> MeshInstance3D:
    var view := MeshInstance3D.new()
    view.name = label
    view.position = at
    view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    view.mesh = _parts[slot]
    parent.add_child(view)
    return view


static func _build() -> void:
    var mat := StandardMaterial3D.new()
    mat.resource_name = "Ferrúm | magnetita e cobre foscos"
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    mat.roughness = 0.97
    mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    var s := _surface(mat)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.379, 0.095, -0.08), Vector3(0.48, 0.19, 0.68), CHARCOAL)
        _box(s, Vector3(side * 0.38, 0.25, 0.06), Vector3(0.38, 0.28, 0.49), MAGNETITE)
        _box(s, Vector3(side * 0.35, 0.15, -0.38), Vector3(0.34, 0.10, 0.101), RUST)
    _box(s, Vector3(0.0, 0.37, 0.04), Vector3(0.96, 0.29, 0.51), SLAG)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, 0.54, 0.025), Vector3(1.17, 0.99, 0.64), MAGNETITE)
    _box(s, Vector3(0.0, 0.20, 0.03), Vector3(1.23, 0.17, 0.60), CHARCOAL)
    _box(s, Vector3(0.0, 1.05, 0.043), Vector3(1.12, 0.24, 0.62), GRAY)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.53, 0.75, 0.036), Vector3(0.33, 0.34, 0.61), RUST)
        _box(s, Vector3(side * 0.43, 0.61, -0.30), Vector3(0.22, 0.58, 0.13), SLAG)
    _box(s, Vector3(0.0, 0.61, -0.30), Vector3(0.62, 0.59, 0.085), CHARCOAL)
    _box(s, Vector3(0.0, 0.34, -0.34), Vector3(0.68, 0.09, 0.09), COPPER)
    # Grelha fria rebitada nas costas; a frente guarda a leitura do núcleo.
    _box(s, Vector3(0.0, 0.771, 0.344), Vector3(0.56, 0.235, 0.047), PATINA)
    for vent in [-1, 0, 1]:
        _box(s, Vector3(vent * 0.141, 0.775, 0.370), Vector3(0.063, 0.155, 0.017), SCALE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, 0.12, 0.0), Vector3(0.76, 0.33, 0.58), MAGNETITE)
    _box(s, Vector3(0.0, 0.30, 0.01), Vector3(0.64, 0.16, 0.51), GRAY)
    _box(s, Vector3(0.0, 0.39, 0.043), Vector3(0.44, 0.08, 0.41), SLAG)
    _box(s, Vector3(0.0, 0.17, -0.281), Vector3(0.64, 0.093, 0.082), CHARCOAL)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.17, 0.17, -0.337), Vector3(0.175, 0.052, 0.035), BRONZE)
    _box(s, Vector3(0.0, 0.095, -0.328), Vector3(0.102, 0.17, 0.08), RUST)
    _box(s, Vector3(-0.195, 0.078, -0.294), Vector3(0.194, 0.027, 0.026), SCALE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3.ZERO, Vector3(0.51, 0.45, 0.12), RUST)
    _box(s, Vector3(0.0, 0.014, -0.086), Vector3(0.39, 0.32, 0.08), CORE)
    _box(s, Vector3(0.0, 0.015, -0.129), Vector3(0.32, 0.083, 0.04), CORE_EDGE)
    _box(s, Vector3(0.0, 0.015, -0.133), Vector3(0.086, 0.225, 0.047), CORE_EDGE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, -0.12, 0.0), Vector3(0.28, 0.33, 0.32), MAGNETITE)
    _box(s, Vector3(0.0, -0.37, -0.06), Vector3(0.34, 0.19, 0.37), COPPER)
    _box(s, Vector3(0.0, -0.58, -0.16), Vector3(0.54, 0.40, 0.53), CHARCOAL)
    _box(s, Vector3(0.0, -0.60, -0.382), Vector3(0.58, 0.285, 0.16), GRAY)
    _box(s, Vector3(0.0, -0.65, -0.414), Vector3(0.46, 0.056, 0.127), RUST)
    for x in [-0.16, 0.16]:
        _box(s, Vector3(x, -0.52, -0.46), Vector3(0.076, 0.11, 0.056), BRONZE)
    _box(s, Vector3(0.009, -0.601, -0.455), Vector3(0.151, 0.056, 0.029), SCALE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.19, 0.27, 0.0), Vector3(0.39, 0.56, 0.115), CHARCOAL)
    _box(s, Vector3(0.189, 0.27, -0.064), Vector3(0.35, 0.36, 0.086), RUST)
    _box(s, Vector3(0.31, 0.312, -0.118), Vector3(0.097, 0.31, 0.052), COPPER)
    _box(s, Vector3(0.095, 0.27, -0.127), Vector3(0.064, 0.085, 0.048), BRONZE)
    _box(s, Vector3(0.231, 0.137, -0.109), Vector3(0.174, 0.056, 0.023), PATINA)
    _cache(s)


static func _surface(mat: StandardMaterial3D) -> SurfaceTool:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(mat)
    return s


static func _cache(s: SurfaceTool) -> void:
    s.index()
    _parts.append(s.commit())


static func _box(s: SurfaceTool, at: Vector3, size: Vector3, tint: Color) -> void:
    var b := BoxMesh.new()
    b.size = size
    var arrays := b.get_mesh_arrays()
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    s.set_color(tint)
    for i in order:
        s.set_normal(normals[i])
        s.add_vertex(at + points[i])


## Uma geometria indexada reúne as três placas. Números e pontos não mudam.
## O próximo contorno e as placas gastas dependem do impacto, não do relógio.
class PatternVisual extends MeshInstance3D:
    const FLOOR_GAP := 0.031
    const SIDES := 40
    const CACHE_LIMIT := 3
    const IMPACT_SECONDS := 0.16
    const GROUND_INK := Color("#382629")
    const BORDER_INK := Color("#ca9675")
    const DIGIT_INK := Color("#fce7bc")
    const IMPACT_INK := Color("#ffc287")
    const LABELS := [
        ["010", "110", "010", "010", "111"],
        ["111", "001", "111", "100", "111"],
        ["111", "001", "111", "001", "111"],
    ]
    const PROGRAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform int impact_index = -1;
uniform int next_index = -1;
uniform int spent_mask = 0;
uniform float impact_fade = 0.0;
uniform vec4 ground_ink : source_color = vec4(0.22, 0.15, 0.16, 1.0);
uniform vec4 border_ink : source_color = vec4(0.79, 0.59, 0.46, 1.0);
uniform vec4 digit_ink : source_color = vec4(0.99, 0.91, 0.74, 1.0);
uniform vec4 impact_ink : source_color = vec4(1.00, 0.76, 0.53, 1.0);

void fragment() {
    int index = int(round(UV.x));
    int detail = int(round(UV.y));
    bool next = index == next_index;
    bool spent = (spent_mask & (1 << index)) != 0;
    float fading_hit = index == impact_index ? impact_fade : 0.0;

    // O duplo friso aparece apenas na próxima placa, mantendo o limiar real.
    float r = length(UV2);
    float inner_rim = 1.0 - smoothstep(0.027, 0.046, abs(r - 0.816));
    // Uma faixa escura protege os algarismos e os pontos por baixo.
    float hatch = smoothstep(0.27, 0.43, abs(fract((UV2.x + UV2.y) * 4.8) - 0.5));
    vec3 base = ground_ink.rgb;
    if (spent) {
        base = mix(base * 0.77, border_ink.rgb, hatch * 0.22);
    } else if (next) {
        base = mix(base, digit_ink.rgb, inner_rim * 0.88);
    }

    vec3 ink = base;
    if (detail == 1) {
        ink = spent ? border_ink.rgb * 0.78 : (next ? digit_ink.rgb : border_ink.rgb);
        ink = mix(ink, impact_ink.rgb, fading_hit * 0.54);
    } else if (detail == 2) {
        // Algarismos e quantidade de pontos são sempre legíveis.
        ink = digit_ink.rgb;
    } else if (detail == 3) {
        // Dentes breves do impacto real. O fim do fade não contrai o disco.
        if (fading_hit <= 0.0) {
            discard;
        }
        ink = mix(base, impact_ink.rgb, fading_hit);
    }
    ALBEDO = ink;
}
"""

    static var _shader: Shader
    static var _material: ShaderMaterial
    static var _circle := PackedVector2Array()
    var _ink: ShaderMaterial
    var _points := PackedVector3Array()
    var _radius := 0.0
    # Há três rotações cíclicas no duelo. Referências por instância, nunca
    # em cache global e nunca dependentes da passagem de quadros.
    var _mesh_cache: Array[ArrayMesh] = []
    var _order_cache: Array[PackedVector3Array] = []
    var _cache_family := PackedVector3Array()
    var _cache_radius := 0.0
    var _releasing := false
    var _current := -1
    var next_index := -1
    var impact_fade := 0.0
    var _spent := 0
    var _animation: Tween

    func _init() -> void:
        hide()
        top_level = true
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if _shader == null:
            _shader = Shader.new()
            _shader.code = PROGRAM
            _material = ShaderMaterial.new()
            _material.shader = _shader
            _material.set_shader_parameter("ground_ink", GROUND_INK)
            _material.set_shader_parameter("border_ink", BORDER_INK)
            _material.set_shader_parameter("digit_ink", DIGIT_INK)
            _material.set_shader_parameter("impact_ink", IMPACT_INK)
            for i in SIDES + 1:
                var angle := float(i % SIDES) * TAU / float(SIDES)
                _circle.append(Vector2(cos(angle), sin(angle)))
        _ink = _material.duplicate()
        material_override = _ink
        _set_indices(-1, -1, 0)
        _display_fade(0.0)

    func set_pattern(points: PackedVector3Array, radius: float, _duration: float = 0.0, _spacing: float = 0.0) -> void:
        if _releasing:
            return
        if points.size() != 3 or not is_finite(radius) or radius <= 0.0:
            clear()
            return
        for p in points:
            if not p.is_finite():
                clear()
                return
        if points == _points and radius == _radius and visible and mesh != null:
            return
        _stop_fade()
        if points != _points or radius != _radius or mesh == null:
            _points = points.duplicate()
            _radius = radius
            mesh = _lookup_mesh(points, radius)
            global_transform = Transform3D(Basis.IDENTITY, points[0] + Vector3.UP * FLOOR_GAP)
        _set_indices(-1, 0, 0)
        _display_fade(0.0)
        # Qualquer retirada síncrona no show encontra o estado já pronto.
        show()

    func impact(index: int, point: Vector3, radius: float) -> void:
        if not visible or next_index < 0 or index < next_index or index >= _points.size() \
                or not point.is_finite() or not is_finite(radius) or not is_equal_approx(radius, _radius) \
                or not point.is_equal_approx(_points[index]):
            return
        _stop_fade()
        # Uma placa cujo piso perdeu o apoio pode não emitir impacto.
        # Aceitamos o próximo índice confirmado, mas nunca marcamos o pulado.
        var following := index + 1 if index + 1 < _points.size() else -1
        _set_indices(index, following, _spent | (1 << index))
        _display_fade(1.0)
        if is_inside_tree() and not is_queued_for_deletion():
            _animation = create_tween()
            _animation.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
            _animation.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
            _animation.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
            _animation.tween_method(_display_fade, 1.0, 0.0, IMPACT_SECONDS)
            _animation.tween_callback(_finish_fade)

    func clear() -> void:
        _stop_fade()
        _set_indices(-1, -1, 0)
        _display_fade(0.0)
        hide()

    func _exit_tree() -> void:
        # hide() pode emitir visibility_changed e um observador tentar publicar
        # outro aviso. Não aceitamos um novo lote enquanto o nó está saindo.
        _releasing = true
        clear()
        mesh = null
        _points.clear()
        _radius = 0.0
        _drop_family()
        _releasing = false

    func _drop_family() -> void:
        _mesh_cache.clear()
        _order_cache.clear()
        _cache_family.clear()
        _cache_radius = 0.0

    func _lookup_mesh(points: PackedVector3Array, radius: float) -> ArrayMesh:
        if radius != _cache_radius or not _matches_family(points):
            _drop_family()
            _cache_family = points.duplicate()
            _cache_radius = radius
        # A numeração faz parte da malha: centros iguais em outra ordem
        # não podem apontar para a mesma entrada.
        for i in _order_cache.size():
            if _order_cache[i] == points:
                return _mesh_cache[i]
        if _mesh_cache.size() >= CACHE_LIMIT:
            _mesh_cache.pop_front()
            _order_cache.pop_front()
        var fresh := _draw(points, radius)
        _mesh_cache.append(fresh)
        _order_cache.append(points.duplicate())
        return fresh

    func _matches_family(points: PackedVector3Array) -> bool:
        if points.size() != _cache_family.size():
            return false
        var used := 0
        for point in points:
            var match_index := -1
            for i in _cache_family.size():
                if (used & (1 << i)) == 0 and _cache_family[i] == point:
                    match_index = i
                    break
            if match_index < 0:
                return false
            used |= 1 << match_index
        return true

    func _set_indices(current: int, next: int, spent: int) -> void:
        _current = current
        next_index = next
        _spent = spent
        _ink.set_shader_parameter("impact_index", current)
        _ink.set_shader_parameter("next_index", next)
        _ink.set_shader_parameter("spent_mask", spent)

    func _display_fade(amount: float) -> void:
        impact_fade = amount
        _ink.set_shader_parameter("impact_fade", amount)

    func _stop_fade() -> void:
        if _animation != null:
            _animation.kill()
            _animation = null

    func _finish_fade() -> void:
        _animation = null

    static func _draw(points: PackedVector3Array, radius: float) -> ArrayMesh:
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        s.set_material(_material)
        for i in points.size():
            var o := points[i] - points[0]
            for step in SIDES:
                var a := _circle[step] * radius
                var b := _circle[step + 1] * radius
                _tag(s, i, 0)
                _triangle(s, o, o + _at(a, 0.0), o + _at(b, 0.0), o, radius)
                _tag(s, i, 1)
                _quad(s, o + _at(a * 0.89, 0.004), o + _at(a, 0.004),
                    o + _at(b, 0.004), o + _at(b * 0.89, 0.004), o, radius)
            # Dentes extra aparecem no impacto; número e quantidade de pontos são
            # permanentes para a ordem continuar distinguível sem depender da cor.
            for point in 8:
                var center := _circle[point * 5]
                var sideways := Vector2(-center.y, center.x)
                _tag(s, i, 3)
                _triangle(s, o + _at((center * 0.64 + sideways * 0.07) * radius, 0.013),
                    o + _at((center * 0.64 - sideways * 0.07) * radius, 0.013),
                    o + _at(center * radius * 0.86, 0.013), o, radius)
            var glyph: Array = LABELS[i]
            _tag(s, i, 2)
            for y in 5:
                var row: String = glyph[y]
                for x in 3:
                    if row[x] == "1":
                        _pixel(s, o, Vector2(float(x) - 1.0, float(y) - 2.45) * radius * 0.21,
                            radius * 0.105, 0.023, radius)
            for pip in i + 1:
                var x := (float(pip) - float(i) * 0.5) * radius * 0.22
                _pixel(s, o, Vector2(x, radius * 0.70), radius * 0.059, 0.023, radius)
        s.index()
        return s.commit()

    static func _tag(s: SurfaceTool, index: int, kind: int) -> void:
        s.set_uv(Vector2(float(index) + 0.125, float(kind) + 0.125))

    static func _pixel(s: SurfaceTool, o: Vector3, pos: Vector2, r: float, y: float, plate_radius: float) -> void:
        _quad(s, o + _at(pos + Vector2(-r, -r), y), o + _at(pos + Vector2(r, -r), y),
            o + _at(pos + Vector2(r, r), y), o + _at(pos + Vector2(-r, r), y), o, plate_radius)

    static func _at(p: Vector2, y: float) -> Vector3:
        return Vector3(p.x, y, p.y)

    static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, o: Vector3, radius: float) -> void:
        _triangle(s, a, b, c, o, radius)
        _triangle(s, a, c, d, o, radius)

    static func _triangle(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, o: Vector3, radius: float) -> void:
        _point(s, a, o, radius)
        _point(s, b, o, radius)
        _point(s, c, o, radius)

    static func _point(s: SurfaceTool, a: Vector3, origin: Vector3, radius: float) -> void:
        var radial := a - origin
        s.set_uv2(Vector2(radial.x, radial.z) / radius)
        s.add_vertex(a)
