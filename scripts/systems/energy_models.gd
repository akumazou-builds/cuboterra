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
const STREAM_COUNT := 24
const SPLASH_COUNT := 8
const PADDLE_COUNT := 12
const DRIP_COUNT := PADDLE_COUNT
const WET_STRIP_COUNT := PADDLE_COUNT
const FX_COUNT := STREAM_COUNT + SPLASH_COUNT + WET_STRIP_COUNT + DRIP_COUNT
const WET_RISE_LIMIT := .58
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


func update(cell: Vector3i, role: int, value: int, mask: int, output: int, hydro_intake: int = -1, blade_count: int = -1, assembly_face: int = -1, hydro_contact: Vector3i = NO_CONTACT, hydro_flow: Vector3 = Vector3.ZERO, hydro_run: Array = []) -> void:
    if assembly_face >= 0 and assembly_face < 4 and ((role == Grid.GENERATOR and blade_count >= 0) or role == Grid.HYDRO):
        _update_machine(cell, role, output, blade_count, assembly_face)
        if role == Grid.HYDRO:
            _update_water_fx(cell, output, hydro_contact, hydro_flow, hydro_run)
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


func _update_water_fx(cell: Vector3i, output: int, contact: Vector3i, flow: Vector3, wet_cells: Array) -> void:
    var view: Dictionary = views[cell]
    var shaft: Vector3 = view.rotor.basis.x.normalized()
    var transverse := shaft.cross(Vector3.DOWN).normalized()
    var signed_flow := flow.dot(transverse)
    if output <= 0 or contact == NO_CONTACT or contact.y != cell.y-1 or absf(signed_flow) < .001:
        water_moving.erase(cell)
        if is_instance_valid(view.water_fx):
            view.water_fx.hide()
        _refresh_processing()
        return
    var state: Dictionary = water_moving.get(cell, {})
    var delta_cell := Vector3(contact - cell)
    var direction := transverse * signf(signed_flow)
    # Keep only the measured, contiguous water along the lower wheel row.
    # Row entries carry actual surface height from the existing liquid mesh.
    var run: Array[Vector4] = []
    for wet: Variant in wet_cells:
        var at: Vector3i = wet[0] if wet is Array else wet
        if at.y != contact.y:
            continue
        var height := float(wet[1]) if wet is Array and wet.size() > 1 else .82
        var local := Vector3(at-cell)
        run.append(Vector4(local.x,local.y,local.z,clampf(height,.125,1.0)))
    if run.is_empty():
        run.append(Vector4(delta_cell.x,delta_cell.y,delta_cell.z,.82))
    run.sort_custom(func(a: Vector4, b: Vector4) -> bool: return Vector3(a.x,a.y,a.z).dot(direction) < Vector3(b.x,b.y,b.z).dot(direction))
    water_moving[cell] = {"contact": delta_cell, "flow": direction, "run": run,
        "phase": float(state.get("phase", 0.0)), "output": output}
    view.flow_sign = signf(signed_flow)
    if moving.has(cell):
        moving[cell][2] = absf(float(moving[cell][2])) * float(view.flow_sign)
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


## Sample one confirmed wet cell, from upstream to downstream, never an air gap.
## Vector4.xyz is its center relative to the module; w is local water height.
static func undershot_sample(run: Array, direction: Vector3, progress: float, across: float = 0.0) -> Vector3:
    var at := clampf(progress,0.0,.99999) * run.size()
    var index := mini(floori(at), run.size()-1)
    var wet: Vector4 = run[index]
    var offset := (at - index - .5) * .92
    var sideways := direction.cross(Vector3.UP).normalized()
    return Vector3(wet.x,wet.y + wet.w-.5+.025,wet.z) + direction * offset + sideways * clampf(across,-.37,.37)


static func _put_fx(mesh: MultiMesh, i: int, pos: Vector3, basis: Basis, color: Color) -> void:
    mesh.set_instance_transform(i, Transform3D(basis, pos))
    mesh.set_instance_color(i, color)


## A thin wet strip sticks briefly to a real departing paddle, but never
## climbs to the axle. The fade function is shared by its falling droplet.
static func departure_wetness(radial: Vector3, flow: Vector3, pos_y: float, waterline: float, axle_y: float, nearest: float, mechanical: bool = true) -> float:
    var rise := pos_y-waterline
    if not mechanical or radial.dot(flow) <= .12 or nearest >= .55 or rise <= 0.0 or rise >= WET_RISE_LIMIT or pos_y >= axle_y-.16:
        return 0.0
    return pow(1.0-rise/WET_RISE_LIMIT,.48) * minf(1.0,rise/.045)


func _draw_water(cell: Vector3i, delta: float) -> void:
    var state: Dictionary = water_moving[cell]
    var view: Dictionary = views[cell]
    var fx: MultiMeshInstance3D = view.water_fx
    if not is_instance_valid(fx):
        return
    var mesh: MultiMesh = fx.multimesh
    var run: Array = state.run
    var direction: Vector3 = state.flow
    var pivot: Vector3 = view.rotor.position
    var shaft: Vector3 = view.rotor.basis.x.normalized()
    var lateral := Vector3.UP.cross(direction).normalized()
    var step := delta * clampf(float(state.output) * .20, .65, 1.5)
    state.phase = fposmod(float(state.phase) + step, 60.0)
    var time: float = state.phase
    # Shallow muted-blue waves sweep towards and beneath the paddles, and
    # continue downstream. Every ribbon stays in an actual wet voxel.
    for i in STREAM_COUNT:
        var t := fposmod(time * .76 / float(run.size()) + float(i) / STREAM_COUNT,1.0)
        var band := (float(i % 6) - 2.5) * .121
        var pos := undershot_sample(run,direction,t,band)
        var width := .035 + .018 * float(i % 3)
        var local_t := fposmod(t*run.size(),1.0)
        var length := minf(.29 + .07 * float(i%2),.07 + minf(local_t,1.0-local_t)*1.32)
        var basis := Basis(lateral,Vector3.UP,direction).scaled_local(Vector3(width,.023,length))
        var alpha := .42 + .24*sin(t*PI)
        _put_fx(mesh,i,pos,basis,Color(.52,.72,.76,alpha) if i%3 else Color(.72,.84,.84,alpha))
    # Wake starts under the hub and is carried downstream through the same
    # measured water. Foam is intermittent, low and much smaller than a block.
    var wake_index := 0
    var best := INF
    for i in run.size():
        var wet: Vector4 = run[i]
        var distance := absf((Vector3(wet.x,wet.y,wet.z)-pivot).dot(direction))
        if distance < best:
            best = distance
            wake_index = i
    var wake_at := float(wake_index)/run.size()
    for i in SPLASH_COUNT:
        var t := fposmod(time*1.17 + float(i)/SPLASH_COUNT,1.0)
        var progress := lerpf(wake_at,1.0,t)
        var band := (float(i%4)-1.5)*.18
        var pos := undershot_sample(run,direction,progress,band)
        pos.y += .042*sin(t*PI)
        var local_t := fposmod(progress*run.size(),1.0)
        var length := minf(.11+.10*(1.0-t),.07+minf(local_t,1.0-local_t)*1.32)
        var basis := Basis(lateral,Vector3.UP,direction).scaled_local(Vector3(.075,.027,length))
        _put_fx(mesh,STREAM_COUNT+i,pos,basis,Color(.78,.87,.87,.68*(1.0-t)))
    # The historically correct undershot wheel retains its lower stream.
    # Only the real departing paddles carry a thin, short wet strip up to
    # .58 blocks above the local waterline, and always below the axle.
    var side := shaft.cross(Vector3.UP).normalized()
    var phase: float = view.angle
    var sign_of_rotation: float = float(view.get("flow_sign",1.0))
    var first := STREAM_COUNT+SPLASH_COUNT
    for i in PADDLE_COUNT:
        var a := phase + i*PADDLE_STEP
        var radial := Vector3.UP*cos(a) + side*sin(a)
        var tangent := shaft.cross(radial).normalized() * sign_of_rotation
        var pos := pivot + radial*1.22 + tangent*.08
        var nearest := INF
        var waterline := pivot.y-1.0
        for wet: Vector4 in run:
            var distance := absf((pos-Vector3(wet.x,wet.y,wet.z)).dot(direction))
            if distance < nearest:
                nearest = distance
                waterline = wet.y+wet.w-.5
        var rise := pos.y-waterline
        var amount := departure_wetness(radial,direction,pos.y,waterline,pivot.y,nearest,_mechanical_enabled)
        # A small muted strip sits on the exposed wooden paddle face, not
        # a free-floating bright sheet. Both edges fade before mid-height.
        var strip_basis := Basis(shaft,radial,tangent * sign_of_rotation).scaled_local(Vector3(.54,.082+.052*amount,.065))
        _put_fx(mesh,first+i,pos,strip_basis,Color(.42,.70,.74,.84*amount))
        # Tiny drips trail directly downward under that same wet paddle.
        var drop := pos + shaft*((float(i%3)-1.0)*.15)
        drop.y -= minf(.15,maxf(0.0,rise*.28))
        var drop_alpha := .90*amount * (.65+.35*sin(time*3.0+i))
        var height := .045+.11*amount
        _put_fx(mesh,first+WET_STRIP_COUNT+i,drop,Basis.from_scale(Vector3(.065,height,.065)),Color(.65,.81,.82,drop_alpha))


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
