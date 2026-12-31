extends SceneTree
## Validates live energy/water contact plus visual settings without persistent saves.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Energy = preload("res://scripts/systems/energy_world.gd")
const Visual = preload("res://scripts/systems/energy_models.gd")
const Ids = preload("res://scripts/core/ids.gd")
const WHEEL := Vector3i(7,64,7)
var world: Node3D
var engine: Node
var n := 0
var failures := 0
func _initialize() -> void:
    run.call_deferred()
func check(ok: bool,label: String) -> void:
    n += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ",label)
func put(cell: Vector3i,id: int) -> bool:
    return world.set_block(cell.x,cell.y,cell.z,id)

func run() -> void:
    var settings := root.get_node("Settings")
    var old_wave: bool = settings.animate_water
    var old_sails: bool = settings.mill_sails
    var old_shader: int = settings.shader_quality
    settings.animate_water = true
    settings.mill_sails = true
    settings.shader_quality = 1
    settings.changed.emit()
    world = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(world)
    world.setup(121126,"",2,false)
    world.set_process(false)
    var ch := Chunk.new(0,0)
    ch.allocate()
    ch.state = 1
    ch.simulating = true
    world.chunks[Vector2i.ZERO] = ch
    engine = Energy.new()
    root.add_child(engine)
    engine.setup(world,{})
    check(world.mat_trans.get_shader_parameter("animate_water")==true,"water shader live option is on")
    check(put(WHEEL,Ids.ENERGY_MODULE) and engine.configure_device(WHEEL,Grid.HYDRO,0),"isolated hydro wheel (no electrical connection)")
    var models: Node = engine._models
    var intake := WHEEL+Vector3i(0,-1,1)
    var source := intake+Vector3i.BACK
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL),"dry wheel does not animate")
    check(put(intake,Ids.WATER),"still water at rotor")
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL),"nearby still water does not fake rotor motion")
    check(not models.water_moving.has(WHEEL),"still water does not emit splash")
    check(put(source+Vector3i.DOWN,Ids.STONE) and put(source,Ids.WATER) and put(intake,Ids.FLOW_FIRST),"genuine flowing water contact")
    await process_frame
    check(engine.output_at(WHEEL)==4 and models.moving.has(WHEEL),"real current turns even isolated wheel")
    check(models.water_moving.has(WHEEL),"water contact activates splash")
    var effect: MultiMeshInstance3D = models.views[WHEEL].water_fx
    check(is_instance_valid(effect) and effect.visible and effect.multimesh.instance_count>0,"bounded visible splash geometry")
    check(effect.multimesh.instance_count == Visual.FX_COUNT and Visual.CARRY_COUNT >= 24, "broad paired water packets on twelve real paddles plus spill")
    for sign_value: float in [-1.0,1.0]:
        var lower := 100.0
        var upper := -100.0
        var ascending := true
        var count := 0
        for i in Visual.PADDLE_COUNT:
            var angle := float(i)*Visual.PADDLE_STEP
            var travel := Visual.carry_travel(PI,angle,sign_value)
            if travel.x < travel.y:
                var y := cos(angle)*1.20
                lower = minf(lower,y)
                upper = maxf(upper,y)
                ascending = ascending and sin(angle)*sign_value <= .01
                count += 1
        check(count>0 and lower < -1.0 and upper > .9 and ascending, "bottom current climbs >1.9 units on only signed ascending arc %s" % sign_value)
        var crest_contact := -sign_value * .52 + sign_value * .08
        var crest_range := Visual.carry_travel(crest_contact,crest_contact,sign_value)
        check(crest_range.y <= 2.75, "crest contact cannot fill fictitious nearly complete ring %s" % sign_value)
    check(not engine.is_ticking(),"isolated rotor does not start electrical load timer")
    var old_phase: float = models.water_moving[WHEEL].phase
    var base: Basis = models.views[WHEEL].rotor.basis
    models._process(0.12)
    check(not base.is_equal_approx(models.views[WHEEL].rotor.basis),"rotor advances")
    check(models.water_moving[WHEEL].phase>old_phase,"water stream animation phase actually advances")
    var phase: float = models.water_moving[WHEEL].phase
    settings.animate_water = false
    settings.changed.emit()
    await process_frame
    check(world.mat_trans.get_shader_parameter("animate_water")==false,"setting updates visible water shader")
    check(not is_instance_valid(effect) or not effect.visible,"setting hides splash")
    models._process(0.12)
    check(models.water_moving[WHEEL].phase==phase,"disabled splash animation stops advancing")
    check(engine.output_at(WHEEL)==4 and models.moving.has(WHEEL),"water graphics option never cuts production or mechanical rotor")
    settings.animate_water = true
    settings.changed.emit()
    await process_frame
    check(models.water_moving.has(WHEEL) and models.views[WHEEL].water_fx.visible,"reenable restores active splash")
    settings.shader_quality = 0
    settings.changed.emit()
    await process_frame
    check(not models.views[WHEEL].water_fx.visible and engine.output_at(WHEEL)==4,"no shader effects suppress splash but not generation")
    settings.shader_quality = 1
    settings.mill_sails = false
    settings.changed.emit()
    await process_frame
    var still: Basis = models.views[WHEEL].rotor.basis
    models._process(0.12)
    check(still.is_equal_approx(models.views[WHEEL].rotor.basis),"mechanical animation toggle freezes the rotor")
    check(models.views[WHEEL].water_fx.visible and engine.output_at(WHEEL)==4,"water visual and power are independent of mechanical animation")
    settings.mill_sails = true
    settings.changed.emit()
    models._process(0.12)
    check(not still.is_equal_approx(models.views[WHEEL].rotor.basis),"mechanical animation resumes")
    var alternate := WHEEL+Vector3i(-1,0,1)
    check(put(alternate,Ids.FLOW_FALLING) and put(alternate+Vector3i.UP,Ids.WATER),"alternate flow at different wheel cell")
    check(put(source,Ids.STONE),"dam stops first supply")
    await process_frame
    check(engine.output_at(WHEEL)==4 and models.water_moving[WHEEL].flow==Vector3.DOWN,"splash follows new falling contact without changing electrical output")
    check(put(alternate+Vector3i.UP,Ids.STONE),"dam stops last supply")
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL) and not models.water_moving.has(WHEEL),"dam stops generation, rotation and splashes")
    settings.animate_water = old_wave
    settings.mill_sails = old_sails
    settings.shader_quality = old_shader
    settings.changed.emit()
    engine.queue_free()
    world.queue_free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.30,true,false,true).timeout
    print("Hydro water visuals: %d checks, %d failures" % [n,failures])
    quit(int(failures>0))
