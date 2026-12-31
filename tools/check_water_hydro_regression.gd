extends SceneTree
## Runtime regression for river refill and hydraulic generation.
## Real voxel/energy simulation in small stone fixtures, only disposable profiles.
const Ids := preload("res://scripts/core/ids.gd")
const Chunk := preload("res://scripts/voxel/voxel_chunk.gd")
const Volume := preload("res://scripts/living/volume.gd")
const Blocks := preload("res://scripts/voxel/block_database.gd")
const WorldEnergy := preload("res://scripts/systems/energy_world.gd")
const Grid := preload("res://scripts/systems/energy_grid.gd")
const Y := 64
const Z := 8
var checks := 0
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> bool:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)
    return ok


func fixture(cells: Dictionary, living := true, in_tree := false):
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    if in_tree:
        root.add_child(w)
        w.setup(121126, "user://hydro_fixture", 2, false)
        w.set_process(false)
    w.world_dir = "user://hydro_fixture"
    w.living = living
    w._solid_tbl = Blocks.SOLID
    for cx in [-1, 0]:
        var ch := Chunk.new(cx, 0)
        ch.allocate()
        ch.blocks.fill(Ids.STONE)
        if living:
            ch.living = Volume.new()
            ch.living.blocks.resize((Volume.HIGH - Volume.LOW + 1) * 256)
            ch.living.blocks.fill(Ids.STONE)
            ch.living.top.resize(256)
            ch.living.top.fill(Volume.HIGH)
            ch.living.highest = Volume.HIGH
        for pos: Vector3i in cells:
            if pos.x >> 4 != cx:
                continue
            var i := (pos.x & 15) + ((pos.z & 15) << 4) + (pos.y << 8)
            if pos.y >= 0 and pos.y < 128:
                ch.blocks[i] = cells[pos]
            if living:
                ch.living.blocks[Volume.OFFSET + i] = cells[pos]
        ch.compute_heights()
        ch.build_simulation_index(true)
        ch.state = 1
        ch.simulating = true
        w.chunks[Vector2i(cx, 0)] = ch
    return w


func edit(w, p: Vector3i, value: int) -> bool:
    return w.set_block(p.x, p.y, p.z, value)


func block(w, p: Vector3i) -> int:
    return w.get_block(p.x, p.y, p.z)


func settle(w, label: String) -> void:
    for tick in 100:
        w._resume_simulation()
        if w._resume_jobs.is_empty() and w._water_pending.is_empty():
            check(true, label + " settles")
            return
        w._update_water(w.WATER_TICK)
    check(false, label + " exceeded 100 simulation steps")


func deep_river(y: int, living: bool) -> void:
    var cells := {}
    for x in range(-2,3):
        for z in range(Z-1,Z+2):
            for h in [y-1,y]:
                cells[Vector3i(x,h,z)] = Ids.WATER
            cells[Vector3i(x,y+1,z)] = Ids.AIR
    var w = fixture(cells,living)
    var center := Vector3i(0,y,Z)
    var label := "natural 2-deep river y=%d living=%s" % [y,living]
    check(edit(w,center,Ids.STONE), label + " place solid on river")
    settle(w,label+" placement")
    check(block(w,center)==Ids.STONE,label+" solid preserved")
    check(edit(w,center,Ids.AIR),label+" remove solid at chunk edge")
    settle(w,label+" refill")
    check(block(w,center)==Ids.WATER,label+" full source restored")
    check(w.water_contains(Vector3(center)+Vector3(.5,.92,.5)),label+" full surface height restored")
    var bottom := center + Vector3i.DOWN
    check(edit(w,bottom,Ids.STONE),label+" place block below river surface")
    check(edit(w,bottom,Ids.AIR),label+" remove submerged block")
    settle(w,label+" submerged refill")
    check(block(w,bottom)==Ids.WATER,label+" submerged source restored")
    check(block(w,center+Vector3i.LEFT)==Ids.WATER and block(w,center+Vector3i.RIGHT)==Ids.WATER,label+" original adjacent sources preserved")
    w.free()


func sources() -> void:
    var center := Vector3i(0,Y,Z)
    var cells := {}
    for x in range(-1,2):
        cells[Vector3i(x,Y,Z)] = Ids.AIR
    var w = fixture(cells)
    check(edit(w,center+Vector3i.LEFT,Ids.WATER),"infinite source place first left")
    settle(w,"one source")
    check(Ids.is_flowing_water(block(w,center)),"one source creates finite lateral flow")
    check(block(w,center)!=Ids.WATER,"one source must not self-multiply")
    check(edit(w,center+Vector3i.RIGHT,Ids.WATER),"infinite source place second right")
    settle(w,"two sources")
    check(block(w,center)==Ids.WATER,"two supported sources create a full source")
    check(edit(w,center,Ids.AIR),"infinite source bucket removes center")
    settle(w,"infinite source refill")
    check(block(w,center)==Ids.WATER,"renewable source replenishes")
    w.free()


func reopened_source() -> void:
    var center := Vector3i(0,Y,Z)
    var cells := {
        center:Ids.AIR,
        center+Vector3i.RIGHT:Ids.WATER,
        center+Vector3i.RIGHT+Vector3i.DOWN:Ids.WATER
    }
    var w = fixture(cells)
    w._queue_loaded_simulation(w.chunks[Vector2i(0,0)])
    settle(w,"source above source after loading/reindex")
    check(block(w,center)==Ids.FLOW_FIRST,"deep water beside open cell resumes lateral flow after reload")
    w.free()


func disk_reopen() -> void:
    # Never write through the player's profile. Use XDG build-specific fixture dirs.
    var user := OS.get_user_data_dir().replace("\\","/")
    var data := OS.get_environment("XDG_DATA_HOME").replace("\\","/")
    if not check(data.begins_with("/tmp/") and user.begins_with(data.trim_suffix("/")+"/"),"disk fixture profile under /tmp"):
        return
    var center := Vector3i(0,Y,Z)
    var cells := {}
    for x in range(-2,3):
        for z in range(Z-1,Z+2):
            for h in [Y-1,Y]:
                cells[Vector3i(x,h,z)] = Ids.WATER
            cells[Vector3i(x,Y+1,z)] = Ids.AIR
    var w = fixture(cells)
    var folder := "user://hydro_disk_fixture_%d" % Time.get_ticks_usec()
    w.world_dir = folder
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder+"/chunks"))==OK,"create isolated chunk folder")
    for ch in w.chunks.values():
        check(w._write_chunk(ch),"initial persisted chunk %d" % ch.cx)
    check(edit(w,center,Ids.STONE) and edit(w,center,Ids.AIR),"save river hole before simulation tick")
    check(w.save_modified_chunks()==1,"native autosave persists exactly edited chunk")
    w.free()
    var reopened = fixture({},true)
    reopened.world_dir = folder
    for key: Vector2i in reopened.chunks:
        var ch = reopened.chunks[key]
        check(ch.living.load_column(ch,121126,folder),"read actual native volume %d" % key.x)
        ch.compute_heights()
        ch.build_simulation_index(true)
        reopened._queue_loaded_simulation(ch)
    check(block(reopened,center)==Ids.AIR,"unsolved river hole recovered from save")
    settle(reopened,"actual disk reopen across chunk boundary")
    check(block(reopened,center)==Ids.WATER,"reopened river hole becomes full source")
    check(reopened.save_modified_chunks()==1,"refilled source marked and persisted")
    reopened.free()
    var reread := Chunk.new(0,0)
    reread.living = Volume.new()
    check(reread.living.load_column(reread,121126,folder),"read persisted refill")
    check(reread.living.blocks[Volume.OFFSET+(center.z<<4)+(center.y<<8)]==Ids.WATER,"full water survives the next disk reopen")


func finite_channel() -> void:
    var cells := {}
    for x in range(-4,5):
        cells[Vector3i(x,Y,Z)] = Ids.AIR
    var w = fixture(cells)
    var source := Vector3i(-4,Y,Z)
    check(edit(w,source,Ids.WATER),"finite channel source placed")
    settle(w,"finite seven steps")
    for distance in range(1,8):
        check(block(w,source+Vector3i.RIGHT*distance)==Ids.FLOW_FIRST+distance-1,"finite flow level %d" % distance)
    check(block(w,source+Vector3i.RIGHT*8)==Ids.AIR,"one source stops at seven steps")
    var gate := Vector3i(0,Y,Z)
    edit(w,gate,Ids.STONE)
    settle(w,"finite barrier")
    check(block(w,gate+Vector3i.RIGHT)==Ids.AIR,"barrier drains downstream")
    edit(w,gate,Ids.AIR)
    settle(w,"finite reopen")
    check(block(w,gate+Vector3i.RIGHT)==Ids.FLOW_FIRST+4,"flow returns through opened cross-chunk gate")
    edit(w,source,Ids.AIR)
    settle(w,"finite remove source")
    var dry := true
    for x in range(-4,5):
        dry = dry and block(w,Vector3i(x,Y,Z))==Ids.AIR
    check(dry,"finite flow drains completely after last source removed")
    w.free()


func hydro() -> void:
    var turbine := Vector3i(-1,Y,Z)
    var intake := turbine+Vector3i.RIGHT
    var gate := intake+Vector3i.RIGHT
    var source := intake+Vector3i.RIGHT*3
    var lamp := turbine+Vector3i.LEFT
    var cells := {}
    for p in [lamp,turbine,intake,gate,gate+Vector3i.RIGHT,source]:
        cells[p] = Ids.AIR
    var w = fixture(cells,true,true)
    var grid := WorldEnergy.new()
    root.add_child(grid)
    grid.setup(w,{})
    edit(w,turbine,Ids.ENERGY_MODULE)
    edit(w,lamp,Ids.ENERGY_MODULE)
    for n in Grid.HYDRO:
        grid.cycle(turbine)
    for n in Grid.LAMP:
        grid.cycle(lamp)
    await process_frame
    check(grid.role_at(turbine)==Grid.HYDRO and grid.role_at(lamp)==Grid.LAMP,"hydro and lamp roles installed")
    check(grid.output_at(turbine)==0,"dry hydro produces nothing")
    edit(w,gate,Ids.STONE)
    edit(w,intake,Ids.WATER)
    settle(w,"static water in sealed intake")
    await process_frame
    check(grid.output_at(turbine)==0 and block(w,lamp)==Ids.ENERGY_MODULE,"static water does not power lamp")
    # The intake keeps its WATER id; only the neighboring gradient changes.
    edit(w,gate,Ids.AIR)
    settle(w,"source on turbine face feeding a canal")
    await process_frame
    check(block(w,intake)==Ids.WATER and w.water_current(Vector3(intake)+Vector3(.5,.1,.5)).length_squared()>0.01,"source face is now genuinely moving")
    check(grid.output_at(turbine)>0 and block(w,lamp)==Ids.ENERGY_LIT,"moving water on source face generates despite unchanged WATER id")
    edit(w,gate,Ids.STONE)
    settle(w,"stop flow beside unchanged source face")
    await process_frame
    check(block(w,intake)==Ids.WATER and grid.output_at(turbine)==0 and block(w,lamp)==Ids.ENERGY_MODULE,"neighbor stop deenergizes unchanged source face")
    edit(w,intake,Ids.FLOW_FIRST)
    await process_frame
    check(grid.output_at(turbine)==0 and block(w,lamp)==Ids.ENERGY_MODULE,"isolated orphan flow id does not generate")
    edit(w,intake,Ids.AIR)
    edit(w,gate,Ids.AIR)
    edit(w,source,Ids.WATER)
    settle(w,"natural finite flow through boundary into intake")
    await process_frame
    check(Ids.is_flowing_water(block(w,intake)) and w.water_current(Vector3(intake)+Vector3(.5,.1,.5)).x<0,"actual intake flow direction toward turbine")
    check(grid.output_at(turbine)>0 and block(w,lamp)==Ids.ENERGY_LIT,"actual current powers lamp across chunk boundary")
    edit(w,gate,Ids.STONE)
    settle(w,"close intake gate")
    await process_frame
    check(block(w,intake)==Ids.AIR and grid.output_at(turbine)==0 and block(w,lamp)==Ids.ENERGY_MODULE,"gate cuts intake current and electricity")
    edit(w,gate,Ids.AIR)
    settle(w,"reopen intake gate")
    await process_frame
    check(Ids.is_flowing_water(block(w,intake)) and grid.output_at(turbine)>0 and block(w,lamp)==Ids.ENERGY_LIT,"reopened gate restores flow and electricity")
    w.chunks[Vector2i(0,0)].simulating = false
    w.simulation_deactivated.emit(Vector2i(0,0))
    await process_frame
    check(grid.output_at(turbine)==0,"inactive water chunk does not energize")
    w.chunks[Vector2i(0,0)].simulating = true
    w.simulation_activated.emit(Vector2i(0,0))
    await process_frame
    check(grid.output_at(turbine)>0,"reactivated water restores output")
    edit(w,source,Ids.AIR)
    settle(w,"remove water source")
    await process_frame
    check(grid.output_at(turbine)==0 and block(w,lamp)==Ids.ENERGY_MODULE,"source removed, flow and electricity stop")
    grid.queue_free()
    w.queue_free()


func run() -> void:
    deep_river(64,false)
    deep_river(64,true)
    deep_river(-12,true)
    deep_river(160,true)
    sources()
    reopened_source()
    disk_reopen()
    finite_channel()
    await hydro()
    root.get_node("Sfx").stop_playback()
    await create_timer(.15,true,false,true).timeout
    print("HYDRO_NATIVE_REGRESSION checks=",checks," failures=",failures)
    quit(int(failures>0))
