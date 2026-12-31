extends SceneTree
## Teclas reais no fluxo de eventos de um mundo isolado.
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, what: String) -> void:
    print("PASS " if ok else "FAIL ",what)
    failures += int(not ok)


func enter(id: String):
    root.get_node("Game").start_world(id)
    await scene_changed
    while not current_scene.started:
        await physics_frame
    return current_scene


func run() -> void:
    var profile := OS.get_user_data_dir().replace("\\","/")
    if not ("/qa/perf/data-" in profile or profile.begins_with("/tmp/")):
        quit(2)
        return
    var saved=root.get_node("SaveManager")
    var id=saved.create_world("Visibilidade QA",121126,Ids.MODE_SURVIVAL,0,6)
    var game=await enter(id)
    var w=game.world
    var before=w.get_block(8,64,11)
    var f3=game.hud._debug.visible
    print("INICIO ",game.started," ",game.player.input_enabled," ",f3)
    for action in [[KEY_F3,true],[KEY_A,true],[KEY_A,false],[KEY_F3,false]]:
        var event=InputEventKey.new()
        event.keycode=action[0]
        event.physical_keycode=action[0]
        event.pressed=action[1]
        Input.parse_input_event(event)
        await process_frame
        await process_frame
        print("EVENTO ",action," ",Input.is_key_pressed(KEY_F3)," ",game.hud._debug.visible," ",w._reload_time)
    check(w._reload_time>=0 and game.hud._debug.visible==f3,"F3+A recarrega e preserva o painel")
    check(not w.refresh_terrain(),"ignora repetição imediata")
    check(w.get_block(8,64,11)==before,"colisão permanece durante a recarga")
    for i in 10: await physics_frame
    print("RELOAD failures=",failures)
    quit(int(failures>0))
