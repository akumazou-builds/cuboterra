extends SceneTree
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const WorldEnergy = preload("res://scripts/systems/energy_world.gd")
const Volume = preload("res://scripts/living/volume.gd")
const Ids = preload("res://scripts/core/ids.gd")
var w: Node3D
var e: Node
var n := 0
var failures := 0
func _initialize() -> void:
    run.call_deferred()
func check(ok: bool, label: String) -> void:
    n += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ",label)
func put(p: Vector3i, id: int) -> bool:
    return w.set_block(p.x,p.y,p.z,id)
func mount(p: Vector3i) -> bool:
    if not put(p,Ids.ENERGY_MODULE) or not e.configure_device(p,Grid.GENERATOR,0):
        return false
    for i in 3:
        if not e.install_blade(p,false):
            return false
    return true
func run() -> void:
    w = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    w.living = true
    w.setup(121126,"",2,false)
    w.set_process(false)
    var ch := Chunk.new(0,0)
    ch.allocate()
    ch.living = Volume.new()
    ch.living.blocks.resize((Volume.HIGH-Volume.LOW+1)*256)
    ch.living.blocks.fill(Ids.AIR)
    ch.living.top.resize(256)
    ch.living.top.fill(Volume.LOW)
    ch.living.highest = Volume.LOW
    ch.state = 1
    ch.simulating = true
    w.chunks[Vector2i.ZERO] = ch
    e = WorldEnergy.new()
    root.add_child(e)
    e.setup(w,{})
    var upper := Vector3i(4,508,5)
    var too_high := Vector3i(12,509,5)
    var lower := Vector3i(4,-252,12)
    var too_low := Vector3i(12,-254,12)
    check(mount(upper),"Living max safe wing")
    check(mount(too_high),"Living mount near max")
    check(mount(lower),"Living min safe wing")
    check(mount(too_low),"Living mount near min")
    await process_frame
    check(e.output_at(upper)==3,"upper emits at y508")
    check(e.output_at(too_high)==0,"upper plane beyond ceiling")
    check(e.output_at(lower)==3,"lower emits at y-252")
    check(e.output_at(too_low)==0,"lower plane below world blocked")
    check(put(upper+Vector3i(3,3,1),Ids.STONE),"corner at y511 blocked")
    await process_frame
    check(e.output_at(upper)==0,"max plane corner watches edits")
    check(put(upper+Vector3i(3,3,1),Ids.AIR),"corner clears")
    await process_frame
    check(e.output_at(upper)==3,"corner event restores")
    check(put(upper+Vector3i(0,3,0),Ids.STONE),"roof at y511")
    await process_frame
    check(e.output_at(upper)==0,"Living indexed sky detects roof")
    check(put(upper+Vector3i(0,3,0),Ids.AIR),"roof removed")
    await process_frame
    check(e.output_at(upper)==3,"sky event restores")
    var saved: Dictionary = JSON.parse_string(JSON.stringify(e.save_state()))
    e.free()
    e = WorldEnergy.new()
    root.add_child(e)
    e.setup(w,saved)
    await process_frame
    check(e.blade_count(upper)==3 and e.blade_count(lower)==3 and e.paid_blades(upper)==3,"Living assembly save high and low")
    check(e.output_at(upper)==3 and e.output_at(lower)==3 and e.output_at(too_high)==0 and e.output_at(too_low)==0,"Living selected boundary states restored")
    e.free()
    w.free()
    print("Living core checks ",n," failures ",failures)
    quit(int(failures>0))
