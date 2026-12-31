extends SceneTree
## Real Godot chunk fixture: four orientations, actual water source provenance,
## signed current and contact surface. Never writes a save or personal profile.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Energy = preload("res://scripts/systems/energy_world.gd")
const Ids = preload("res://scripts/core/ids.gd")
const H := Vector3i(8,64,8)
const NORMALS := [Vector3i.BACK,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.LEFT]
var w: Node3D
var e: Node
var checked := 0
var faults := 0
func _initialize() -> void:
    run.call_deferred()
func check(ok: bool, label: String) -> void:
    checked += 1
    faults += int(not ok)
    print("PASS " if ok else "FAIL ",label)
func put(p: Vector3i,id: int) -> void:
    w.set_block(p.x,p.y,p.z,id)
func lane(p: Vector3i,side: Vector3i,levels: Array) -> void:
    for i in range(levels.size()):
        put(p+side*(i-2),levels[i])
func run() -> void:
    w = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    w.setup(121126,"",2,false)
    w.set_process(false)
    var ch := Chunk.new(0,0)
    ch.allocate()
    ch.state = 1
    ch.simulating = true
    w.chunks[Vector2i.ZERO] = ch
    e = Energy.new()
    root.add_child(e)
    e.setup(w,{})
    for face in range(4):
        put(H,Ids.ENERGY_MODULE)
        check(e.configure_device(H,Grid.HYDRO,face),"placed face %d"%face)
        var normal: Vector3i = NORMALS[face]
        var tangent := Vector3i(normal.z,0,-normal.x)
        var bottom := H + normal + Vector3i.DOWN
        for i in range(-2,3):
            put(bottom+tangent*i+Vector3i.DOWN,Ids.STONE)
        await process_frame
        check(e.output_at(H)==0,"dry")
        lane(bottom,tangent,[Ids.WATER,Ids.WATER,Ids.WATER,Ids.WATER,Ids.WATER])
        await process_frame
        check(e.output_at(H)==0,"flat river sources no current")
        lane(bottom,tangent,[Ids.AIR,Ids.WATER,Ids.FLOW_FIRST,Ids.AIR,Ids.AIR])
        await process_frame
        check(e.output_at(H)==0,"terminal lower flow no continued water")
        lane(bottom,tangent,[Ids.FLOW_FIRST,Ids.FLOW_FIRST+1,Ids.FLOW_FIRST+2,Ids.FLOW_FIRST+3,Ids.FLOW_FIRST+4])
        await process_frame
        check(e.output_at(H)==0,"orphan gradient lacks actual source")
        put(bottom-tangent*2-normal,Ids.WATER)
        put(bottom-tangent*2-normal+Vector3i.DOWN,Ids.STONE)
        await process_frame
        check(e.output_at(H)==4,"feed can turn into lower row")
        put(bottom-tangent*2-normal,Ids.AIR)
        await process_frame
        check(e.output_at(H)==0,"removed bend source invalidates residual")
        lane(bottom,tangent,[Ids.WATER,Ids.FLOW_FIRST,Ids.FLOW_FIRST+1,Ids.FLOW_FIRST+2,Ids.FLOW_FIRST+3])
        await process_frame
        check(e.output_at(H)==4 and e._active[H].hydro_flow.dot(Vector3(tangent))>0,"lower transverse flow generates forward")
        check(e._active[H].hydro_contact.y==bottom.y and e._active[H].hydro_run.size()==5,"actual contact and five wetted cells")
        var row: Array = e._active[H].hydro_run
        check(row[0][0]==bottom-tangent*2 and row[4][0]==bottom+tangent*2,"actual water run ordered downstream")
        check(row[0][1]>row[4][1],"actual surface heights")
        # Remove far downstream visual reach outside the rotor plane:
        put(bottom+tangent*2,Ids.AIR)
        await process_frame
        check(e.output_at(H)==4 and e._active[H].hydro_run.size()==4,"visual reach event refresh with steady output")
        lane(bottom,tangent,[Ids.FLOW_FIRST+3,Ids.FLOW_FIRST+2,Ids.FLOW_FIRST+1,Ids.FLOW_FIRST,Ids.WATER])
        await process_frame
        check(e.output_at(H)==4 and e._active[H].hydro_flow.dot(Vector3(tangent))<0,"reversed transverse flow generates")
        row=e._active[H].hydro_run
        check(row[0][0]==bottom+tangent*2 and row[4][0]==bottom-tangent*2,"reverse actual run ordering")
        lane(bottom,tangent,[Ids.WATER,Ids.FLOW_FIRST,Ids.FLOW_FIRST+1,Ids.FLOW_FIRST,Ids.WATER])
        await process_frame
        check(e.output_at(H)==0,"opposed currents cancel")
        lane(bottom,tangent,[Ids.AIR,Ids.AIR,Ids.AIR,Ids.AIR,Ids.AIR])
        lane(bottom+Vector3i.UP*2,tangent,[Ids.WATER,Ids.FLOW_FIRST,Ids.FLOW_FIRST+1,Ids.FLOW_FIRST+2,Ids.FLOW_FIRST+3])
        await process_frame
        check(e.output_at(H)==0,"crest horizontal flow cannot power")
        lane(bottom+Vector3i.UP*2,tangent,[Ids.AIR,Ids.AIR,Ids.AIR,Ids.AIR,Ids.AIR])
        put(bottom,Ids.FLOW_FALLING)
        put(bottom+Vector3i.UP,Ids.WATER)
        await process_frame
        check(e.output_at(H)==0,"vertical water cannot power")
        put(bottom+Vector3i.UP,Ids.AIR)
        put(bottom-normal,Ids.WATER)
        put(bottom,Ids.FLOW_FIRST)
        put(bottom+normal,Ids.FLOW_FIRST+1)
        await process_frame
        check(e.output_at(H)==0,"axial water cannot power")
        put(bottom-normal,Ids.AIR)
        put(bottom+normal,Ids.AIR)
        lane(bottom,tangent,[Ids.AIR,Ids.WATER,Ids.FLOW_FIRST,Ids.FLOW_FIRST+1,Ids.AIR])
        await process_frame
        check(e.output_at(H)==4,"channel under wheel")
        var obstruction := H+normal+tangent+Vector3i.UP
        put(obstruction,Ids.STONE)
        await process_frame
        check(e.output_at(H)==0,"solid obstruction stops")
        put(obstruction,Ids.AIR)
        put(H,Ids.AIR)
        lane(bottom,tangent,[Ids.AIR,Ids.AIR,Ids.AIR,Ids.AIR,Ids.AIR])
        for i in range(-2,3):
            put(bottom+tangent*i+Vector3i.DOWN,Ids.AIR)
        put(bottom-tangent*2-normal+Vector3i.DOWN,Ids.AIR)
        await process_frame
    e.free()
    w.free()
    print("Undershot core ",checked," checks; ",faults," failures")
    quit(int(faults>0))
