extends SceneTree
const I=preload("res://scripts/core/ids.gd")
var g:Node3D
var failures:=0
func _initialize()->void:
    run.call_deferred()
func ok(value:bool, label:String)->bool:
    print("PASS " if value else "FAIL ",label)
    failures+=int(not value)
    return value
func scene_ready()->bool:
    for i in range(1800):
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.started:
            g=current_scene
            return true
        await process_frame
    return false
func boat_record(save:Node,id:String)->Dictionary:
    for entry:Variant in save.load_entities(id).values():
        if entry is Dictionary and entry.get("kind",-1)==10:
            return entry
    return {}
func cleanup()->void:
    root.get_node("Sfx").stop_playback()
    print("EDGE failed=",failures)
    quit(int(failures>0))
func run()->void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Sfx").stop_playback()
    var save:=root.get_node("SaveManager")
    var menu:=root.get_node("Game")
    var id:String=save.create_world("Cobertura over boat QA",1557406479,I.MODE_CREATIVE,0,3)
    if not ok(menu.start_world(id), "start fixture") or not ok(await scene_ready(),"scene ready"):
        cleanup()
        return
    g.set_gameplay(false)
    g.player.set_physics_process(false)
    g.world.set_process(false)
    var start:=Vector3(6.45,110.20,-3.60)
    g.player.teleport(Vector3(3.5,110.2,-3.5))
    for x in range(4,10):
        for z in range(-6,-1):
            g.world.set_block(x,109,z,I.STONE)
            g.world.set_block(x,110,z,I.WATER)
            for y in [111,112,113]:
                g.world.set_block(x,y,z,I.AIR)
    var boat:Node3D=g.mobs.spawn_animal(10,start,{"persistent":true})
    var horse:Node3D=g.mobs.spawn_animal(3,start+Vector3(.84,.1,0),{"persistent":true,"saddle":true,"cargo":[[I.COBBLE,7,0,0]]})
    boat.set_physics_process(false)
    if not ok(boat.try_board_passenger(horse),"saddled horse boards in open water"):
        cleanup()
        return
    if not ok(g.save_game() and boat_record(save,id).get("passenger",{}).get("kind",-1)==3, "horse duly saved in boat"):
        cleanup()
        return
    for x in range(5,8):
        for z in range(-5,-2):
            g.world.set_block(x,112,z,I.STONE)
    if not ok(horse.body.overlaps(g.world,boat._boat_passenger_point()),"new low roof intersects horse but not hull"):
        cleanup()
        return
    ok(g.save_game(),"edited roof and original horse checkpoint")
    menu.return_to_menu()
    await scene_changed
    ok(menu.start_world(id),"restart world")
    if not ok(await scene_ready(),"scene ready after restart"):
        cleanup()
        return
    g.set_gameplay(false)
    g.player.set_physics_process(false)
    g.world.set_process(false)
    boat=null
    for i in range(300):
        for actor:Node3D in g.mobs.animals:
            if actor.kind==10:
                boat=actor
                break
        if is_instance_valid(boat):
            break
        await process_frame
    if not ok(is_instance_valid(boat),"restored boat"):
        cleanup()
        return
    boat.set_physics_process(false)
    if not ok(not is_instance_valid(boat.boat_passenger) and boat.get_meta(&"pending_boat_passenger",{}).get("kind",-1)==3,"blocked horse kept as pending passenger"):
        cleanup()
        return
    var rabbit:Node3D=g.mobs.spawn_animal(6,boat.global_position + Vector3(.69,.10,0))
    rabbit.set_physics_process(false)
    if not ok(boat._boat_passenger_clear(rabbit,boat._boat_passenger_point()),"small rabbit fits under the same roof"):
        cleanup()
        return
    var accepted:bool=boat.try_board_passenger(rabbit)
    print("EDGE pending horse still present=",boat.has_meta(&"pending_boat_passenger"),"; nearby rabbit boarded=",accepted)
    ok(not accepted,"pending passenger keeps the seat reserved")
    ok(g.save_game(),"save after encounter")
    var record:=boat_record(save,id)
    var present:bool=record.get("passenger",{}).get("kind",-1)==3
    for d:Variant in save.load_entities(id).values():
        if d is Dictionary and d.get("kind",-1)==3:
            present=true
    ok(present,"pending persistent horse not overwritten by a new rabbit boarding")
    var previous: Dictionary = record.get("passenger", {})
    var cargo: Array = previous.get("cargo", [])
    ok(previous.get("saddle", false) and not cargo.is_empty() and cargo[0] is Array
        and int(cargo[0][0]) == I.COBBLE and int(cargo[0][1]) == 7, "horse keeps saddle and all seven items")
    print("EDGE saved boat passenger type=",record.get("passenger",{}).get("kind",-1),"; expected horse=",3)
    cleanup()
