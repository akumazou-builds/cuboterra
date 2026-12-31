extends SceneTree
## Real block mutations, callbacks and serialization in a disposable world.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const WorldEnergy = preload("res://scripts/systems/energy_world.gd")
const Ids = preload("res://scripts/core/ids.gd")
const DB = preload("res://scripts/systems/item_database.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const WIND := Vector3i(15,64,4)
const LAMP := Vector3i(15,64,3)
const HYDRO := Vector3i(5,64,10)
const HYDRO_LAMP := Vector3i(5,64,9)
const LEGACY := Vector3i(2,64,2)
const BODY := 440
const BLADE := 439
const WHEEL := 442
const LIGHT := 443

class Weather extends Node:
    signal energy_wind_changed
    var setting := 3
    func wind_output_at(_x: int, _z: int) -> int:
        return setting
    func change(value: int) -> void:
        setting = value
        energy_wind_changed.emit()

var w: Node3D
var e: Node
var weather: Weather
var checks := 0
var fails := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    checks += 1
    fails += int(not ok)
    print("PASS " if ok else "FAIL ",label)

func put(p: Vector3i, id: int) -> bool:
    return w.set_block(p.x,p.y,p.z,id)

func block(p: Vector3i) -> int:
    return w.get_block(p.x,p.y,p.z)

func mount(p: Vector3i, role: int, face: int) -> bool:
    return put(p,Ids.ENERGY_MODULE) and e.configure_device(p,role,face)

func run() -> void:
    for item_id: int in [BODY,BLADE,WHEEL,LIGHT]:
        check(DB.ITEMS.has(item_id) and item_id in DB.creative_list(),"registered creative part %d" % item_id)
        var recipe: Dictionary = {}
        for row: Dictionary in Craft.RECIPES:
            if row.id == item_id:
                recipe = row
                break
        check(not recipe.is_empty() and not recipe.get("need",{}).is_empty(),"craftable distinct part %d" % item_id)
        if recipe.has("pattern"):
            var slots: Array = []
            slots.resize(9)
            for y: int in range(recipe.pattern.size()):
                for x: int in range(recipe.pattern[y].size()):
                    var id: int = recipe.pattern[y][x]
                    if id > 0:
                        slots[y*3+x] = Stack.new(id,1)
            check(Craft.match_grid(slots,3).get("id",-1) == item_id,"recipe produces intended part %d" % item_id)

    var old_blade: Dictionary = Craft.RECIPES.filter(func(r: Dictionary) -> bool: return r.id == BLADE)[0]
    check(old_blade.get("pattern",[])==[[Ids.PLANKS,Ids.PLANKS],[Ids.STICK,Ids.PLANKS],[Ids.COPPER_INGOT,0]],"original blade recipe unchanged")

    w = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    w.setup(121126,"",2,false)
    w.set_process(false)
    for x in range(2):
        var ch := Chunk.new(x,0)
        ch.allocate()
        ch.state = 1
        ch.simulating = true
        w.chunks[Vector2i(x,0)] = ch
    weather = Weather.new()
    root.add_child(weather)
    e = WorldEnergy.new()
    root.add_child(e)
    e.setup(w,{},weather)

    check(mount(WIND,Grid.GENERATOR,0),"wind generator body")
    check(mount(LAMP,Grid.LAMP,0),"dedicated lamp")
    check(e.device_item(WIND)==BODY and e.device_item(LAMP)==LIGHT,"item identities survive placement")
    check(put(LEGACY,Ids.ENERGY_MODULE),"legacy node block")
    e.cycle(LEGACY)
    await process_frame
    check(e.output_at(LEGACY)==3,"legacy layout still runs")
    check(e.blade_count(WIND)==0 and e.output_at(WIND)==0 and block(LAMP)==Ids.ENERGY_MODULE,"empty body emits zero")
    for blade in range(3):
        check(e.install_blade(WIND,blade==1),"connect blade %d" % (blade+1))
        await process_frame
        check(e.blade_count(WIND)==blade+1 and e.output_at(WIND)==(3 if blade==2 else 0),"only three blades produce power")
        check(block(LAMP)==(Ids.ENERGY_LIT if blade==2 else Ids.ENERGY_MODULE),"connected lamp follows output")
    check(not e.install_blade(WIND,false) and e.paid_blades(WIND)==2,"fourth installation rejected; creative blade unpaid")
    check(e.detach_blade(WIND)==0,"creative blade detaches without refund")
    await process_frame
    check(e.output_at(WIND)==0,"detached blade cuts production")
    check(e.install_blade(WIND,true),"creative blade reinstalled")
    await process_frame
    check(e.output_at(WIND)==3,"reinstall restores output")

    # All 49 cells, including the corner a model may not occupy, are checked.
    # The plane must stay empty in actual terrain; no hidden collision blocks.
    for dx in range(-3,4):
        for dy in range(-3,4):
            var p := WIND+Vector3i(dx,dy,1)
            check(block(p)==Ids.AIR and put(p,Ids.STONE),"rotor cell clear and obstructable %s"%str(p))
            await process_frame
            check(e.output_at(WIND)==0,"block disables rotor %s"%str(p))
            check(put(p,Ids.AIR),"remove obstruction %s"%str(p))
            await process_frame
            check(e.output_at(WIND)==3,"clearance restores %s"%str(p))
    w.chunks[Vector2i(1,0)].simulating = false
    w.simulation_deactivated.emit(Vector2i(1,0))
    await process_frame
    check(e.output_at(WIND)==0,"inactive neighbor chunk obstructs")
    w.chunks[Vector2i(1,0)].simulating = true
    w.simulation_activated.emit(Vector2i(1,0))
    await process_frame
    check(e.output_at(WIND)==3,"reactivation restores")
    weather.change(0)
    await process_frame
    check(e.output_at(WIND)==0,"calm wind emits zero")
    weather.change(5)
    await process_frame
    check(e.output_at(WIND)==5,"wind changed output")
    check(put(WIND+Vector3i.UP*4,Ids.STONE),"roof installed")
    await process_frame
    check(e.output_at(WIND)==0,"roof blocks wind")
    check(put(WIND+Vector3i.UP*4,Ids.AIR),"roof cleared")
    await process_frame

    check(mount(HYDRO,Grid.HYDRO,0) and mount(HYDRO_LAMP,Grid.LAMP,0),"hydro and lamp mounted")
    var intake := HYDRO+Vector3i(0,-1,1)
    var source := intake+Vector3i.LEFT
    await process_frame
    check(e.device_item(HYDRO)==WHEEL and e.output_at(HYDRO)==0,"dry medieval wheel idle")
    check(put(intake,Ids.WATER),"stagnant water")
    await process_frame
    check(e.output_at(HYDRO)==0,"stagnant water emits zero")
    check(put(intake,Ids.FLOW_FIRST),"orphan flow")
    await process_frame
    check(e.output_at(HYDRO)==0,"orphan residual flow emits zero")
    var axial := intake+Vector3i.BACK
    var axial_out := intake+Vector3i.FORWARD
    check(put(axial+Vector3i.DOWN,Ids.STONE) and put(axial,Ids.WATER) and put(axial_out,Ids.FLOW_FIRST+1),"axial current through wheel bottom")
    await process_frame
    check(e.output_at(HYDRO)==0,"axial current does not generate undershot torque")
    check(put(axial,Ids.AIR) and put(axial_out,Ids.AIR),"axial current removed")
    var outlet := intake+Vector3i.RIGHT
    for p: Vector3i in [source,intake,outlet]:
        check(put(p+Vector3i.DOWN,Ids.STONE),"river-bed support %s"%str(p))
    check(put(source,Ids.WATER) and put(outlet,Ids.FLOW_FIRST+1),"transverse source feeds and exits underneath wheel")
    await process_frame
    check(e.output_at(HYDRO)==4 and block(HYDRO_LAMP)==Ids.ENERGY_LIT,"real water powers lamp")
    var corner := HYDRO+Vector3i(1,1,1)
    check(put(corner,Ids.STONE),"wheel 3x3 corner obstructed")
    await process_frame
    check(e.output_at(HYDRO)==0,"blocked wheel emits zero")
    check(put(corner,Ids.AIR),"wheel corner cleared")
    await process_frame
    check(e.output_at(HYDRO)==4,"clearance restores wheel")
    check(put(source,Ids.AIR),"water feed removed from lower channel")
    await process_frame
    check(e.output_at(HYDRO)==0,"dam stops residual water")
    check(put(source,Ids.WATER),"dam removed")
    await process_frame
    check(e.output_at(HYDRO)==4,"source restoration powers wheel")

    var obstructed := Vector3i(5,64,4)
    var obstacle := obstructed+Vector3i(3,3,1)
    check(put(obstacle,Ids.STONE),"pre-existing rotor obstruction")
    check(mount(obstructed,Grid.GENERATOR,0),"body can be placed despite pre-existing obstruction")
    for i in 3:
        check(e.install_blade(obstructed,false),"blade fits even while obstructed")
    await process_frame
    check(e.blade_count(obstructed)==3 and e.output_at(obstructed)==0,"assembly complete obstruction merely stops rotor")
    check(put(obstacle,Ids.AIR),"pre-existing obstruction removed")
    await process_frame
    check(e.output_at(obstructed)==5,"complete rotor resumes after clearance")
    check(put(obstructed,Ids.AIR),"physical body removable")
    await process_frame

    var saved: Dictionary = JSON.parse_string(JSON.stringify(e.save_state()))
    check(saved.get("assemblies",[]).size()==4,"save contains dedicated devices but not legacy generator")
    e.free()
    e = WorldEnergy.new()
    root.add_child(e)
    e.setup(w,saved,weather)
    await process_frame
    check(e.assembly_face(WIND)==0 and e.blade_count(WIND)==3 and e.paid_blades(WIND)==2,"face/count/paid state survives serialization")
    check(e.output_at(WIND)==5 and e.output_at(HYDRO)==4 and e.output_at(LEGACY)==5,"new and legacy generation restores")
    check(e.detach_blade(WIND)==0 and e.detach_blade(WIND)==1 and e.detach_blade(WIND)==1 and e.detach_blade(WIND)==-1,"detach cannot mint creative blade or drain below zero")
    e.queue_free()
    weather.queue_free()
    w.queue_free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.30,true,false,true).timeout
    print("Energy assembly: %d checks, %d failures" % [checks,fails])
    quit(int(fails>0))
