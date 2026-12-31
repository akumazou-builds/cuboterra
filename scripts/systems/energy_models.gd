extends Node3D
## Um lote fixo por carcaça e outro apenas para o eixo em movimento.
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Model = preload("res://scripts/living/voxel_model.gd")
const Mounts = preload("res://scripts/living/cable_mounts.gd")
static var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/energy_models.json"))
var views := {}
var moving := {}
# The water effect follows the real, active intake only. It never controls output.
const NO_CONTACT := Vector3i(0, -9999, 0)
const STREAM_COUNT := 12
const SPLASH_COUNT := 8
const PADDLE_COUNT := 12
const CARRY_COUNT := PADDLE_COUNT * 2
const SPILL_COUNT := 10
const FX_COUNT := STREAM_COUNT + SPLASH_COUNT + CARRY_COUNT + SPILL_COUNT
const PADDLE_STEP := TAU / PADDLE_COUNT
var water_moving := {}
var _effects_enabled := true
var _mechanical_enabled := true
var _settings: Node
var _water_material: StandardMaterial3D
var _water_cube: BoxMesh
# Uma única geometria imutável por variante; instâncias compartilham seus buffers.
var _machine_mesh_cache := {}


func _ready() -> void:
    _settings = get_node_or_null("/root/Settings")
    if is_instance_valid(_settings):
        _effects_enabled = (bool(_settings.get("animate_water")) and int(_settings.get("shader_quality")) > 0)
        _mechanical_enabled = bool(_settings.get("mill_sails"))
        _settings.changed.connect(_on_effect_settings)
    set_process(false)


func remove(cell: Vector3i) -> void:
    if not views.has(cell):
        return
    var holder: Node3D = views[cell].holder
    holder.hide()
    holder.queue_free()
    views.erase(cell)
    moving.erase(cell)
    water_moving.erase(cell)
    _refresh_processing()


func update(cell: Vector3i, role: int, value: int, mask: int, output: int, hydro_intake: int = -1, blade_count: int = -1, assembly_face: int = -1, hydro_contact: Vector3i = NO_CONTACT, hydro_flow: Vector3 = Vector3.ZERO) -> void:
    if assembly_face >= 0 and assembly_face < 4 and ((role == Grid.GENERATOR and blade_count >= 0) or role == Grid.HYDRO):
        _update_machine(cell, role, output, blade_count, assembly_face)
        if role == Grid.HYDRO:
            _update_water_fx(cell, output, hydro_contact, hydro_flow)
        return
    var signature := Vector4i(role, value, mask, hydro_intake)
    var view: Dictionary = views.get(cell, {})
    if view.get("signature") != signature:
        remove(cell)
        var holder := Node3D.new()
        add_child(holder)
        holder.position = Vector3(cell) + Vector3.ONE*.5
        view = {"holder":holder, "signature":signature, "rotor":null}
        views[cell] = view
        var parts := []
        var front := -1
        for i in 4:
            if mask & (1 << i):
                continue
            if front < 0:
                front = i
            var face: Array = art.panels[role].duplicate()
            if role == Grid.WIRE:
                if value==2:
                    face.append_array(art.breaker)
                else:
                    face.append(art.wire[value])
                for side in [-1,1]:
                    if mask & (1 << posmod(i+side,4)):
                        _mirror(face, art.horizontal, 0, side)
                    if mask & (16 if side==1 else 32):
                        _mirror(face, art.vertical, 1, side)
            elif role == Grid.BATTERY:
                face.append_array(art.gauges[value])
            elif role == Grid.LAMP:
                face.append_array(art.light[value])
            for bit: Array in face:
                var p := bit.duplicate()
                for turn in i:
                    var old: float = p[0]
                    p[0] = p[2]
                    p[2] = -old
                    var width: float = p[3]
                    p[3] = p[5]
                    p[5] = width
                parts.append(p)
        if role != Grid.WIRE and not mask & 16:
            parts.append_array(art.cap)
            if role == Grid.BATTERY:
                parts.append_array(art.terminals)
            elif role == Grid.GENERATOR:
                view.rotor = Model.create(holder, Mounts.PLAN.turbine)
                view.rotor.position.y = .5
        if role == Grid.HYDRO and front >= 0:
            # A roda acompanha a face alimentada, não a primeira face livre
            # arbitrária (quando a queda é vertical, mantém a face livre).
            if hydro_intake >= 0 and hydro_intake < 4 and not mask & (1 << hydro_intake):
                front = hydro_intake
            view.rotor = Model.create(holder, art.wheel)
            view.rotor.position = Vector3.BACK.rotated(Vector3.UP, front*PI*.5)*.67
            view.rotor.rotation.y = (front-1)*PI*.5
        if view.rotor:
            view.rotor.show()
        if not parts.is_empty():
            Model.create(holder, parts, role==Grid.LAMP and value==1).show()
    if view.rotor and output>0:
        moving[cell] = [view.rotor, role==Grid.HYDRO, output*.64]
    else:
        moving.erase(cell)
    _refresh_processing()


func _machine_piece(holder: Node3D, cache_key: String, parts: Array) -> MultiMeshInstance3D:
    if not _machine_mesh_cache.has(cache_key):
        var built := Model.create(holder, parts)
        _machine_mesh_cache[cache_key] = [built.multimesh, built.material_override]
        built.show()
        return built
    var inst := MultiMeshInstance3D.new()
    var resources: Array = _machine_mesh_cache[cache_key]
    inst.multimesh = resources[0]
    inst.material_override = resources[1]
    inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    holder.add_child(inst)
    return inst


func _update_machine(cell: Vector3i, role: int, output: int, blade_count: int, front: int) -> void:
    blade_count = clampi(blade_count, 0, 3) if role == Grid.GENERATOR else -1
    var signature := [role, blade_count, front]
    var view: Dictionary = views.get(cell, {})
    if view.get("signature") != signature:
        var old_angle: float = float(view.get("angle", 0.0)) if view.get("assembly_face", -1) == front else 0.0
        remove(cell)
        var holder := Node3D.new()
        add_child(holder)
        holder.position = Vector3(cell) + Vector3.ONE * .5
        var pivot := Vector3.BACK.rotated(Vector3.UP, front * PI * .5)
        var yaw := (front - 1) * PI * .5
        _machine_piece(holder, "body", art.machineBody)
        var axle := _machine_piece(holder, "axle", art.machineAxle)
        axle.position = pivot
        axle.rotation.y = yaw
        var rotor: MultiMeshInstance3D
        if role == Grid.GENERATOR:
            var parts: Array = art.windHub.duplicate()
            for i in blade_count:
                parts.append_array(art.windBlades[i])
            rotor = _machine_piece(holder, "wind_%d" % blade_count, parts)
        else:
            rotor = _machine_piece(holder, "hydro", art.hydroWheel)
        rotor.position = pivot
        rotor.rotation.y = yaw
        rotor.rotate_object_local(Vector3.RIGHT, old_angle)
        view = {"holder": holder, "signature": signature, "rotor": rotor,
            "assembly_face": front, "angle": old_angle, "water_fx": null}
        views[cell] = view
    if output > 0 and (role == Grid.HYDRO or blade_count == 3):
        moving[cell] = [view.rotor, true, output * .64]
    else:
        moving.erase(cell)
    _refresh_processing()


func _refresh_processing() -> void:
    set_process((_mechanical_enabled and not moving.is_empty()) or (_effects_enabled and not water_moving.is_empty()))


func _on_effect_settings() -> void:
    _effects_enabled = (bool(_settings.get("animate_water")) and int(_settings.get("shader_quality")) > 0) if is_instance_valid(_settings) else true
    _mechanical_enabled = bool(_settings.get("mill_sails")) if is_instance_valid(_settings) else true
    for cell: Vector3i in water_moving:
        _refresh_water_visibility(cell)
    _refresh_processing()


func _refresh_water_visibility(cell: Vector3i) -> void:
    var view: Dictionary = views[cell]
    if not _effects_enabled:
        if is_instance_valid(view.water_fx):
            view.water_fx.hide()
        return
    if not is_instance_valid(view.water_fx):
        view.water_fx = _make_water_fx(view.holder)
    # Initialize immediately: no one-frame flash at the holder origin.
    _draw_water(cell, 0.0)
    view.water_fx.show()


func _update_water_fx(cell: Vector3i, output: int, contact: Vector3i, flow: Vector3) -> void:
    var view: Dictionary = views[cell]
    if output <= 0 or contact == NO_CONTACT or flow.length_squared() < .001:
        water_moving.erase(cell)
        if is_instance_valid(view.water_fx):
            view.water_fx.hide()
        _refresh_processing()
        return
    var state: Dictionary = water_moving.get(cell, {})
    var delta_cell := Vector3(contact - cell)
    # Keep only the bounded, measured intake next to the rim. The effect is
    # decorative, never a water source or an additional terrain block.
    water_moving[cell] = {"contact": delta_cell, "flow": flow.normalized(),
        "phase": float(state.get("phase", 0.0)), "output": output}
    # Current strikes the rim with a signed turning force. Do not flip on a
    # perfectly centered/axial hit; keep the last visual direction.
    var shaft: Vector3 = view.rotor.basis.x.normalized()
    var torque := shaft.dot((delta_cell - Vector3(view.rotor.position)).cross(flow))
    var direction: float = float(view.get("flow_sign", 1.0))
    if absf(torque) > .001:
        direction = signf(torque)
    view.flow_sign = direction
    if moving.has(cell):
        moving[cell][2] = absf(float(moving[cell][2])) * direction
    _refresh_water_visibility(cell)
    _refresh_processing()


func _make_water_fx(holder: Node3D) -> MultiMeshInstance3D:
    if _water_cube == null:
        _water_cube = BoxMesh.new()
        _water_material = StandardMaterial3D.new()
        _water_material.vertex_color_use_as_albedo = true
        _water_material.vertex_color_is_srgb = true
        _water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _water_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        # Particles are deliberately transparent, do not cast shadows or lights.
        _water_material.no_depth_test = false
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_colors = true
    mm.mesh = _water_cube
    mm.instance_count = FX_COUNT
    var inst := MultiMeshInstance3D.new()
    inst.multimesh = mm
    inst.material_override = _water_material
    inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    inst.hide()
    holder.add_child(inst)
    return inst


func _draw_water(cell: Vector3i, delta: float) -> void:
    var state: Dictionary = water_moving[cell]
    var view: Dictionary = views[cell]
    var fx: MultiMeshInstance3D = view.water_fx
    if not is_instance_valid(fx):
        return
    var mesh: MultiMesh = fx.multimesh
    var step := delta * clampf(float(state.output) * .20, .65, 1.5)
    state.phase = fposmod(float(state.phase) + step, 60.0)
    var time: float = state.phase
    var direction: Vector3 = state.flow
    var contact: Vector3 = state.contact
    var shaft := Vector3.BACK.rotated(Vector3.UP, float(view.assembly_face)*PI*.5)
    var pivot: Vector3 = view.rotor.position
    var near_rim := contact - pivot
    near_rim -= shaft * near_rim.dot(shaft)
    if near_rim.length_squared() < .05:
        near_rim = Vector3.DOWN
    near_rim = near_rim.normalized()
    var lateral := direction.cross(Vector3.UP)
    if lateral.length_squared() < .05:
        lateral = shaft
    lateral = lateral.normalized()
    var cross := direction.cross(lateral).normalized()
    var falling := absf(direction.y) > .65
    # Each streak is a little voxel ribbon traveling through the real contact
    # voxel; its width and cross-section vary in ranks for a less uniform sheet.
    var stream_center := contact + (Vector3.ZERO if falling else Vector3.UP * .24)
    for i in STREAM_COUNT:
        var t := fposmod(time * 1.75 + i * .161, 1.0)
        var band := (float(i % 4) - 1.5) * .145
        var rise := (float(i / 4) - 1.0) * .09
        var pos := stream_center + direction * ((t - .5) * .74) + lateral * band + cross * rise
        var width := .055 + .025 * float(i % 3)
        var basis := Basis(lateral, cross, direction).scaled_local(Vector3(width, .040 if not falling else .075, .17 + .06 * float(i % 2)))
        mesh.set_instance_transform(i, Transform3D(basis, pos))
        var alpha := .53 * sin(t*PI) + .20
        mesh.set_instance_color(i, Color(0.36, .80, .84, alpha) if i % 3 else Color(.81,.99,.98, alpha))
    # Sparkling splash pixels rise and fall at the stocked paddle, from the
    # real contact voxel toward the wheel surface. They fade before landing.
    var target := pivot + near_rim * 1.29
    var impact := stream_center.lerp(target, .32)
    for i in SPLASH_COUNT:
        var t := fposmod(time * 1.08 + float(i) / SPLASH_COUNT, 1.0)
        var spread := (float(i % 4) - 1.5) * .12
        var toss := direction * (.12 + .28 * t) + lateral * spread * t
        var pos := impact + toss * t + Vector3.UP * (.48 * sin(t*PI))
        var size := .045 + .024 * float(i % 3)
        var basis := Basis.from_scale(Vector3(size, size * (1.3 if t < .5 else 1.0), size))
        mesh.set_instance_transform(STREAM_COUNT+i, Transform3D(basis, pos))
        mesh.set_instance_color(STREAM_COUNT+i, Color(.91,.99,1.0, .90 * sin(t*PI)))
    _draw_carried_water(mesh, view, shaft, pivot, near_rim)


## Signed angular travel from the genuine contact to just before the crest.
## Positive values are paddle travel in the actual rotation direction.
static func carry_travel(contact_angle: float, paddle_angle: float, rotation_sign: float) -> Vector2:
    var release_angle := -rotation_sign * .52
    var arc := fposmod((release_angle - contact_angle) * rotation_sign, TAU)
    # A contact almost at the crest spills immediately, instead of wrapping
    # an entire fictitious ring of water around the wheel.
    if arc > PI and cos(contact_angle) > .5:
        arc = .16
    # A genuine lower-side intake can include a short descent before lifting
    # the water, but never fills more than a little over half of the wheel.
    arc = clampf(arc, .16, 4.10)
    return Vector2(fposmod((paddle_angle - contact_angle) * rotation_sign, TAU), arc)


static func _put_fx(mesh: MultiMesh, i: int, pos: Vector3, basis: Basis, color: Color) -> void:
    mesh.set_instance_transform(i, Transform3D(basis, pos))
    mesh.set_instance_color(i, color)


func _draw_carried_water(mesh: MultiMesh, view: Dictionary, shaft: Vector3, pivot: Vector3, near_rim: Vector3) -> void:
    var sign_of_rotation: float = float(view.get("flow_sign", 1.0))
    var side := shaft.cross(Vector3.UP).normalized()
    var contact_angle := atan2(near_rim.dot(side), near_rim.y)
    var phase: float = float(view.angle)
    var first := STREAM_COUNT + SPLASH_COUNT
    # Each of the twelve real wooden paddles has a broad cyan packet between
    # its rim boards and a slightly smaller bright crest on the outer side.
    # Positions are evaluated from the actual rotor angle, never a second
    # independent moving timer, so water stays in the moving paddle.
    for i in PADDLE_COUNT:
        var a := phase + (float(i) * PADDLE_STEP)
        var travel := carry_travel(contact_angle, a, sign_of_rotation)
        var amount := 0.0
        if travel.x < travel.y:
            amount = minf(1.0, minf(.35 + travel.x / .22, .22 + (travel.y-travel.x) / .35))
        var radial := Vector3.UP * cos(a) + side * sin(a)
        var tangent := -Vector3.UP * sin(a) + side * cos(a)
        var room := maxf(.05, amount)
        var fill := Basis(shaft, radial, tangent).scaled_local(Vector3(.62, .17*room, .29*room))
        var lip := Basis(shaft, radial, tangent).scaled_local(Vector3(.72, .085*room, .19*room))
        var fill_pos := pivot + radial*1.20 + tangent*(sign_of_rotation * .13)
        var lip_pos := pivot + radial*1.33 + tangent*(sign_of_rotation * .16)
        _put_fx(mesh,first+i*2,fill_pos,fill,Color(.06,.66,.83,amount*.90))
        _put_fx(mesh,first+i*2+1,lip_pos,lip,Color(.40,.96,1.0,amount*.87))
    # Every time a paddle reaches the upper quarter the payload overflows.
    # Use its signed angular crossing phase so the dripping is synchronous.
    var release_angle := -sign_of_rotation * .52
    var release_radial := Vector3.UP * cos(release_angle) + side * sin(release_angle)
    var release_tangent := (-Vector3.UP * sin(release_angle) + side * cos(release_angle)) * sign_of_rotation
    var crest := pivot + release_radial * 1.32
    var cycle := fposmod((phase-release_angle) * sign_of_rotation, PADDLE_STEP) / PADDLE_STEP
    for i in SPILL_COUNT:
        var t := fposmod(cycle + float(i) / SPILL_COUNT, 1.0)
        var trail := Vector3.DOWN * (1.06*t*t) + release_tangent * (.28*t)
        var width := ((float(i % 5) - 2.0) * .12) if i < 8 else (.36 if i == 8 else -.36)
        var pos := crest + trail + shaft * width
        var size := .085 + float(i%3)*.025
        var basis := Basis.from_scale(Vector3(size, size * (1.6 + t * 1.6), size))
        # Current and local splash may remain after mechanical animations
        # are disabled, but water must not appear to rise/spill statically.
        var alpha := (.90 * sin(t*PI)) if _mechanical_enabled else 0.0
        _put_fx(mesh,first+CARRY_COUNT+i,pos,basis,Color(.81,1.0,1.0,alpha) if i >= 8 else Color(.29,.88,.99,alpha))



static func _mirror(face: Array, pieces: Array, axis: int, sign_value: int) -> void:
    for piece: Array in pieces:
        var bit := piece.duplicate()
        bit[axis] *= sign_value
        face.append(bit)


func _process(delta: float) -> void:
    if _mechanical_enabled:
        for cell: Vector3i in moving:
            var entry: Array = moving[cell]
            var rotor: Node3D = entry[0]
            var step: float = delta * float(entry[2])
            rotor.rotate_object_local(Vector3.RIGHT if entry[1] else Vector3.UP, step)
            if views[cell].has("angle"):
                views[cell].angle = fposmod(float(views[cell].angle) + step, TAU)
    if _effects_enabled:
        for cell: Vector3i in water_moving:
            _draw_water(cell, delta)
