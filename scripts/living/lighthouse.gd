extends Node3D
## O motor e o refletor compartilham a carga da lâmpada da lanterna.
## Os condutores e as baterias pertencem ao controlador elétrico normal.
const Ids = preload("res://scripts/core/ids.gd")
const Model = preload("res://scripts/living/voxel_model.gd")
const Mounts = preload("res://scripts/living/cable_mounts.gd")
static var PLAN: Dictionary = Mounts.PLAN
const CENTER := Vector3(78.5,83.5,35.5)
const SWITCH := Vector3i(75,63,33)
const LAMP := Vector3i(78,82,35)
const REGION := Mounts.REGION
var game
var turbines := {}
var cables: MultiMeshInstance3D
var head := Node3D.new()
var lens: MultiMeshInstance3D
var light: MultiMeshInstance3D
var panel: MultiMeshInstance3D
var handle: MultiMeshInstance3D
var beam := MeshInstance3D.new()
var powered := false
var opened := false
var timer := 0.
var reach := 0.
var nearby := false


func setup(session: Node) -> void:
    game = session
    add_child(head)
    head.position = CENTER
    head.rotation.y = PI*.5
    lens = Model.create(head,PLAN.lens)
    light = Model.create(head,PLAN.glow,true)
    panel = Model.create(self,PLAN.control)
    panel.position = Vector3(SWITCH)+Vector3.ONE*.5
    handle = Model.create(self,[[0,0,.17,.11,.12,.42,0,"#473440"],[0,0,.39,.56,.16,.16,0,"#ed6841"]])
    handle.position = panel.position + Vector3.BACK*.69
    for row: Array in PLAN.nodes:
        if row[3]!=game.energy.Grid.GENERATOR:
            continue
        var cell := Vector3i(row[0],row[1],row[2])
        var rotor := Model.create(self,PLAN.turbine)
        rotor.position = Vector3(cell)+Vector3(.5,1.,.5)
        turbines[cell] = rotor
    var cone := CylinderMesh.new()
    cone.top_radius = 4.65
    cone.bottom_radius = .34
    cone.height = 1.
    cone.radial_segments = 24
    cone.cap_top = false
    cone.cap_bottom = false
    var mat := ShaderMaterial.new()
    mat.shader = Shader.new()
    mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
varying vec3 radial;
void vertex(){
    radial = mat3(MODELVIEW_MATRIX)*vec3(VERTEX.x,0.,VERTEX.z);
}
void fragment(){
    float edge = abs(dot(normalize(radial),normalize(VERTEX)));
    ALBEDO = vec3(1.,.76,.36);
    ALPHA = (.035+.35*smoothstep(0.,.87,edge))*pow(clamp(UV.y,0.,1.),1.25);
}"""
    beam.mesh = cone
    beam.material_override = mat
    beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    head.add_child(beam)
    opened = game.meta.get("lighthouse_off",false)==true
    game.energy.open_contact(SWITCH,opened)
    game.world.simulation_activated.connect(_activate)
    game.world.simulation_deactivated.connect(_deactivate)
    game.world.block_changed.connect(_changed)
    _activate(REGION)


func _activate(key: Vector2i) -> void:
    if key!=REGION:
        return
    game.energy.register_layout(PLAN.nodes)
    _update_wires()
    set_process(game.world.is_simulation_active(SWITCH.x,SWITCH.z))
    _sync()


func _deactivate(key: Vector2i) -> void:
    if key==REGION:
        set_process(false)
        for rotor in turbines.values():
            rotor.hide()
        if cables:
            cables.hide()
        head.hide()
        panel.hide()
        handle.hide()
        _power(false)


func _changed(cell: Vector3i, _before: int, _now: int) -> void:
    if Mounts.walls.has(cell):
        _update_wires()
    if cell==SWITCH or cell==LAMP:
        _sync()


func _update_wires() -> void:
    if cables:
        cables.hide()
        cables.queue_free()
        cables = null
    if not game.world.is_simulation_active(SWITCH.x,SWITCH.z):
        return
    var pieces := []
    for row: Array in PLAN.wires:
        if game.world.get_block(row[0],row[1],row[2])==Ids.ENERGY_MODULE:
            pieces.append_array(row[4])
    if not pieces.is_empty():
        cables = Model.create(self,pieces)
        cables.show()


func support(cell: Vector3i) -> int:
    return Mounts.walls.get(cell,Ids.AIR)


func _module(at: Vector3i) -> int:
    return game.world.get_block(at.x,at.y,at.z)


func operate(at: Vector3i) -> bool:
    if at!=SWITCH and Mounts.walls.has(at) and _module(at)==Ids.ENERGY_MODULE:
        game.hud.add_message(tr("Condutor"),true)
        return true
    if at!=SWITCH or not Ids.is_energy_module(_module(at)):
        return false
    opened = not opened
    game.meta["lighthouse_off"] = opened
    game.energy.open_contact(at,opened)
    _sync()
    game.hud.add_message(tr("Farol da Sakura · circuito aberto") if opened else tr("Farol da Sakura · circuito fechado"),true)
    return true


func _sync() -> void:
    var active: bool = game.world.is_simulation_active(SWITCH.x,SWITCH.z)
    var present := Ids.is_energy_module(_module(SWITCH))
    panel.visible = active and present
    handle.visible = panel.visible
    handle.rotation.x = .7 if opened else -.7
    var lamp := _module(LAMP)
    head.visible = active and Ids.is_energy_module(lamp)
    lens.visible = head.visible
    _power(head.visible and lamp==Ids.ENERGY_LIT)


func _power(on: bool) -> void:
    powered = on
    light.visible = on
    beam.visible = on
    timer = 0.
    if not on:
        game.world.mat_opaque.set_shader_parameter("beacon",Vector4.ZERO)


func _process(delta: float) -> void:
    if not game.started:
        return
    var close: bool = game.player.global_position.distance_squared_to(panel.position)<42.
    if close and not nearby and panel.visible:
        game.hud.add_message(tr("Farol da Sakura · Use a alavanca de cobre na entrada."),true)
    nearby = close
    for cell: Vector3i in turbines:
        var rotor: MultiMeshInstance3D = turbines[cell]
        rotor.visible = game.energy.role_at(cell)==game.energy.Grid.GENERATOR and _module(cell+Vector3i.UP)==Ids.AIR
        if rotor.visible:
            rotor.rotation.y = fposmod(rotor.rotation.y+delta*game.energy.output_at(cell)*.64,TAU)
    if not powered:
        return
    head.rotation.y = fposmod(head.rotation.y+delta*TAU/float(PLAN.period),TAU)
    var dir := -head.basis.z
    timer -= delta
    if timer<=0.:
        timer = .065
        reach = float(PLAN.range)
        # A lente atravessa o vidro. Paredes, vedação e fachadas cortam o feixe.
        for i in range(2,int(PLAN.range)*2):
            var p := Vector3i((CENTER+dir*(i*.5)).floor())
            var id := _module(p)
            if id>0 and id!=Ids.GLASS and game.world.is_solid(p.x,p.y,p.z):
                reach = i*.5
                break
        beam.position.z = -(reach+.84)*.5
        var length := maxf(.02,reach-.84)
        beam.basis = Basis(Vector3.RIGHT,-PI*.5)*Basis.from_scale(Vector3(length/65.,length,length/65.))
        beam.visible = length>.3
    game.world.mat_opaque.set_shader_parameter("beacon",Vector4(dir.x,dir.y,dir.z,reach))
