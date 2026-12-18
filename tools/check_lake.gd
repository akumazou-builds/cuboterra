extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
func _initialize(): run.call_deferred()
func verify(value, title):
    print(("PASS " if value else "FAIL "), title)
    failures += int(not value)
func run():
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    verify(current_scene.GAME_VERSION == str(ProjectSettings.get_setting("application/config/version")),"release")
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "12345"
    current_scene._on_create_confirm()
    await scene_changed
    var game = current_scene
    while not game.started: await physics_frame
    var p = game.player
    var w = game.world
    var x := floori(p.position.x)
    var z := floori(p.position.z)
    for dx in range(-7,8):
        for dz in range(-10,5):
            w.set_block(x+dx,106,z+dz,Ids.STONE)
            for y in range(107,116):
                var id := Ids.AIR
                if dz <= -5:
                    if y < 111: id = Ids.STONE
                elif y < 110: id = Ids.WATER
                w.set_block(x+dx,y,z+dz,id)
    p.teleport(Vector3(x+0.5,111.001,z-4.4))
    p.rotation.y = PI
    p.head.rotation.x = -0.85
    game.inventory.slots[0] = load("res://scripts/player/item_stack.gd").new(Ids.EGG_FIRST + 9,1)
    game.inventory.changed.emit()
    var cap := AudioEffectCapture.new()
    cap.buffer_length = 3
    AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"),true)
    AudioServer.add_bus_effect(0,cap)
    for n in range(30): await physics_frame
    cap.clear_buffer()
    Input.action_press("use")
    for n in range(4): await physics_frame
    Input.action_release("use")
    var ness
    for animal in game.mobs.animals:
        if animal.kind == 9: ness = animal
    verify(ness != null,"Ness egg activation")
    var rabbit = game.mobs.spawn_animal(6,Vector3(x,111.01,z-8))
    var hops := 0
    var above := false
    var traveled := 0.0
    var wet := true
    var previous: Vector3 = ness.position if ness else Vector3.ZERO
    for n in range(150):
        await physics_frame
        if ness:
            traveled += previous.distance_to(ness.position)
            previous = ness.position
            wet = wet and w.water_contains(ness.position + Vector3.UP*0.12)
        if rabbit._velocity.y > 2.0 and not above: hops += 1
        above = rabbit._velocity.y > 2.0
    var frames = cap.get_buffer(cap.get_frames_available())
    var peak := 0.0
    for f in frames: peak = maxf(peak, absf(f.x))
    print("Mixer frames ",frames.size()," peak ",peak," Ness distance ",traveled," rabbit jumps ",hops)
    verify(peak > 0.005,"master PCM")
    verify(traveled > 0.8 and wet,"aquatic movement")
    verify(hops>=2,"repeated unprompted hops")
    p.rotation.y = 0.0
    p.head.rotation.x = 0.0
    p.teleport(Vector3(x+3.5,107.2,z-2))
    Input.action_press("move_forward")
    Input.action_press("jump")
    for n in range(125): await physics_frame
    Input.action_release("jump")
    Input.action_release("move_forward")
    print("shore ",p.position)
    verify(p.position.y>=110.99 and p.position.z<z-4.25,"one-block raised bank")
    AudioServer.remove_bus_effect(0,0)
    current_scene.queue_free()
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures>0))
