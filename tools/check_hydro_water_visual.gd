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
    var source := intake+Vector3i.LEFT
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL),"dry wheel does not animate")
    check(put(intake,Ids.WATER),"still water at rotor")
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL),"nearby still water does not fake rotor motion")
    check(not models.water_moving.has(WHEEL),"still water does not emit splash")
    var outlet := intake+Vector3i.RIGHT
    for p: Vector3i in [source,intake,outlet]:
        check(put(p+Vector3i.DOWN,Ids.STONE),"river bed support %s"%str(p))
    check(put(source,Ids.WATER) and put(intake,Ids.FLOW_FIRST),"terminal flow")
    await process_frame
    check(engine.output_at(WHEEL)==0,"terminal contact without downstream water must not turn wheel")
    check(put(outlet,Ids.FLOW_FIRST+1),"genuine current exits other side of wheel")
    await process_frame
    check(engine.output_at(WHEEL)==4 and models.moving.has(WHEEL),"real current turns even isolated wheel")
    check(models.water_moving.has(WHEEL),"water contact activates splash")
    var effect: MultiMeshInstance3D = models.views[WHEEL].water_fx
    check(is_instance_valid(effect) and effect.visible and effect.multimesh.instance_count>0,"bounded visible splash geometry")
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
    var wet_run: Array = models.water_moving[WHEEL].run
    check(wet_run.size() >= 3 and effect.multimesh.instance_count==Visual.FX_COUNT,"wake samples actual upstream, contact and downstream wet cells")
    var upstream: Vector3 = Visual.undershot_sample(wet_run,Vector3.RIGHT,0.02)
    var downstream: Vector3 = Visual.undershot_sample(wet_run,Vector3.RIGHT,.98)
    check(upstream.x < -1.0 and downstream.x > 1.0,"surface stream travels from before wheel to downstream")
    var lower := true
    for i in 100:
        var q: Vector3 = Visual.undershot_sample(wet_run,Vector3.RIGHT,float(i)/100.0,.3)
        lower = lower and q.y < -.35
    check(lower,"no water sample climbs to hub or crest")
    check(Visual.WET_RISE_LIMIT<=.60 and Visual.WET_RISE_LIMIT>=.45,"small aesthetic lift is capped around half a block")
    for flow: Vector3 in [Vector3.RIGHT,Vector3.LEFT]:
        var side := flow.normalized()
        var waterline := -.8
        check(Visual.departure_wetness(side,flow,waterline+.40,waterline,0.0,.2)>0.0,"small visible damp strip follows departing paddle %s"%str(flow))
        check(Visual.departure_wetness(side,flow,waterline+.52,waterline,0.0,.2)>0.0,"dampness can briefly climb near half a block %s"%str(flow))
        check(Visual.departure_wetness(-side,flow,waterline+.40,waterline,0.0,.2)==0.0,"approaching paddle cannot carry exposed water %s"%str(flow))
        check(Visual.departure_wetness(side,flow,-.08,-.6,0.0,.2)==0.0,"lift cannot reach axle %s"%str(flow))
        check(Visual.departure_wetness(side,flow,waterline+.61,waterline,0.0,.2)==0.0,"lift above .60 is rejected %s"%str(flow))
        check(Visual.departure_wetness(side,flow,waterline+.40,waterline,0.0,.7)==0.0,"dry or distant paddle cannot carry wetness %s"%str(flow))
        check(Visual.departure_wetness(side,flow,waterline+.40,waterline,0.0,.2,false)==0.0,"mechanical animation OFF hides lifted wetness %s"%str(flow))

    var direction: Vector3 = models.water_moving[WHEEL].flow
    var speed: float = models.moving[WHEEL][2]
    check(direction.is_equal_approx(Vector3.RIGHT),"lower current travels left to right")
    var other_source := intake+Vector3i.RIGHT
    check(put(source,Ids.FLOW_FIRST+1) and put(other_source,Ids.WATER),"reverse source to right")
    await process_frame
    check(engine.output_at(WHEEL)==4 and models.water_moving[WHEEL].flow.is_equal_approx(Vector3.LEFT),"reversed lower current travels right to left")
    check(signf(speed) == -signf(float(models.moving[WHEEL][2])),"reversed horizontal flow reverses actual wheel rotation")
    wet_run = models.water_moving[WHEEL].run
    check(Visual.undershot_sample(wet_run,Vector3.LEFT,.02).x > 1.0 and Visual.undershot_sample(wet_run,Vector3.LEFT,.98).x < -1.0,"wake traverses and exits opposite side when reversed")
    check(put(other_source,Ids.AIR) and put(source,Ids.AIR),"transverse feed removed")
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL) and not models.water_moving.has(WHEEL),"water stopped; generation, rotation and wake stop")
    check(put(source,Ids.FLOW_FIRST) and put(intake,Ids.FLOW_FIRST+1) and put(outlet,Ids.FLOW_FIRST+2),"synthetic residual level ladder without real source")
    await process_frame
    check(engine.output_at(WHEEL)==0,"orphan monotonic ladder cannot produce undershot torque")
    var feeder := Vector3i(5,63,10)
    var bend1 := Vector3i(5,63,9)
    var bend2 := Vector3i(5,63,8)
    for p: Vector3i in [feeder,bend1,bend2]:
        check(put(p+Vector3i.DOWN,Ids.STONE),"bent feeder has solid support")
    check(put(feeder,Ids.WATER) and put(bend1,Ids.FLOW_FIRST) and put(bend2,Ids.FLOW_FIRST+1),"distant bent source started")
    check(put(source,Ids.FLOW_FIRST+2) and put(intake,Ids.FLOW_FIRST+3) and put(outlet,Ids.FLOW_FIRST+4),"supported monotonic levels from bent source")
    await process_frame
    check(engine.output_at(WHEEL)==4,"real bent source powers transverse wheel")
    check(put(feeder,Ids.AIR),"remove distant feeder before local water drains")
    await process_frame
    check(world.get_block(intake.x,intake.y,intake.z)==Ids.FLOW_FIRST+3 and engine.output_at(WHEEL)==0,"distant feeder event invalidates residual current immediately")
    check(put(feeder,Ids.WATER),"restore distant feeder")
    await process_frame
    check(engine.output_at(WHEEL)==4,"distant source restoration restarts wheel")
    for p: Vector3i in [feeder,bend1,bend2,source,outlet]:
        check(put(p,Ids.AIR),"clear bent feeder")
    check(put(intake,Ids.FLOW_FIRST),"reset isolated lower flow for axial fixture")
    await process_frame
    var axial := intake+Vector3i.BACK
    var axial_out := intake+Vector3i.FORWARD
    check(put(axial,Ids.WATER) and put(axial_out,Ids.FLOW_FIRST+1),"axial through-current supplied")
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL),"flow along axle does not turn wheel")
    check(put(axial,Ids.AIR) and put(axial_out,Ids.AIR) and put(intake,Ids.AIR),"remove axial water")
    var falling := WHEEL+Vector3i(-1,-1,1)
    check(put(falling,Ids.FLOW_FALLING) and put(falling+Vector3i.UP,Ids.WATER),"pure vertical current in the lower row")
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL),"vertical fall does not drive undershot wheel")
    check(put(falling,Ids.AIR) and put(falling+Vector3i.UP,Ids.AIR),"remove vertical current")
    var upper := WHEEL+Vector3i(0,1,1)
    check(put(upper,Ids.FLOW_FIRST) and put(upper+Vector3i.LEFT,Ids.WATER) and put(upper+Vector3i.RIGHT,Ids.FLOW_FIRST+1),"upper horizontal through-current")
    await process_frame
    check(engine.output_at(WHEEL)==0 and not models.moving.has(WHEEL),"upper current does not fake undershot wheel motion")
    await real_canal()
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

## Exercise the actual voxel liquid queue (not synthetic gradient injection)
## inside a sealed bed. Only the two source positions are edited manually.
func real_canal() -> void:
    var w: Node3D = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    w.setup(121126,"",2,false)
    w.world_dir = "user://undershot_qa_fixture"
    w.set_process(false)
    var chunk := Chunk.new(0,0)
    chunk.allocate()
    chunk.blocks.fill(Ids.STONE)
    for x in range(4,11):
        chunk.blocks[x+(8<<4)+(63<<8)] = Ids.AIR
    for x in range(6,9):
        for y in range(64,66):
            chunk.blocks[x+(8<<4)+(y<<8)] = Ids.AIR
    chunk.blocks[7+(7<<4)+(64<<8)] = Ids.AIR
    chunk.compute_heights()
    chunk.build_simulation_index(true)
    chunk.state = 1
    chunk.simulating = true
    w.chunks[Vector2i.ZERO] = chunk
    var e := Energy.new()
    root.add_child(e)
    e.setup(w,{})
    check(w.set_block(7,64,7,Ids.ENERGY_MODULE) and e.configure_device(WHEEL,Grid.HYDRO,0),"voxel canal wheel on bank")
    check(w.set_block(4,63,8,Ids.WATER),"only upstream source edited")
    check(flush_water(w),"actual first-direction liquid queue settles")
    await process_frame
    check(Ids.is_flowing_water(w.get_block(7,63,8)) and e.output_at(WHEEL)==4,"simulated horizontal stream turns native wheel")
    if not e._models.moving.has(WHEEL):
        e.queue_free()
        w.queue_free()
        return
    var first: float = e._models.moving[WHEEL][2]
    check(w.set_block(4,63,8,Ids.AIR),"upstream source removed")
    check(flush_water(w),"actual liquid queue drains")
    await process_frame
    check(w.get_block(7,63,8)==Ids.AIR and e.output_at(WHEEL)==0,"drained channel shuts hydro")
    check(w.set_block(10,63,8,Ids.WATER),"only opposite source edited")
    check(flush_water(w),"actual reverse-direction liquid queue settles")
    await process_frame
    check(Ids.is_flowing_water(w.get_block(7,63,8)) and e.output_at(WHEEL)==4 and first*float(e._models.moving[WHEEL][2])<0.0,"native simulated reverse current reverses actual rotor")
    e.queue_free()
    w.queue_free()


func flush_water(w: Node3D) -> bool:
    for i in 100:
        w._resume_simulation()
        if w._resume_jobs.is_empty() and w._water_pending.is_empty():
            return true
        w._update_water(w.WATER_TICK)
    return false
