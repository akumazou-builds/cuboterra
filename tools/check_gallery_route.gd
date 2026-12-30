extends SceneTree
## A trilha do Mundo Vivo usa controles e colisão reais em passos de 1/60 s.
const Book = preload("res://scripts/living/descent.gd")
const Ids = preload("res://scripts/core/ids.gd")
var game
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    failures += int(not ok)


static func walk(scene, home: bool) -> bool:
    var p = scene.player
    var trail = scene.lantern_trail
    var start: Vector3 = p.position
    var previous := Vector3.INF
    var key := Book.target(0,0)
    var path_length := 0.0
    Input.action_press("move_forward")
    for i in 11000:
        var pos: Vector3 = p.position
        var arrived: bool = trail._near(pos,trail.DATA.home) if home else pos.distance_to(key) <= 2.45
        if arrived:
            print("ARRIVAL ",home," feet=",pos," path=",path_length," ticks=",i)
            Input.action_release("move_forward")
            trail._update_guide(pos)
            return not p.flying and not p.in_water and path_length>85
        if i%12 == 0:
            trail._update_guide(pos)
            var to: Vector3 = trail._guide_target
            if to != previous:
                print("WAY ",i," ",pos," -> ",to)
                previous = to
            p.rotation.y = atan2(pos.x-to.x,pos.z-to.z)
            if i%180 == 0:
                if i>0 and pos.distance_to(start)<0.6:
                    print("STUCK ",pos," -> ",to)
                    break
                start = pos
            await scene.get_tree().process_frame
        p._physics_process(1.0/60.0)
        path_length += pos.distance_to(p.position)
    Input.action_release("move_forward")
    return false


func run() -> void:
    var dir := ProjectSettings.globalize_path("user://").simplify_path()
    if not (dir.begins_with("/tmp/") or dir.contains("/qa/perf/data-test015-")) or not dir.contains("-gallery_route/"):
        printerr("Use um perfil temporário próprio para esta rota.")
        quit(2)
        return
    var saves = root.get_node("SaveManager")
    var settings = root.get_node("Settings")
    settings.auto_jump = true
    var key: String = saves.create_world("Rota da galeria",121126,Ids.MODE_SURVIVAL,0,6)
    if not root.get_node("Game").start_world(key):
        quit(2)
        return
    await scene_changed
    game = current_scene
    while not game.started:
        await physics_frame
    var p = game.player
    var trail = game.lantern_trail
    check(game.world.living and p.position.distance_to(Vector3(8.5,65,11.5))<1.5,"partida na clareira do Mundo Vivo")
    p.set_physics_process(false)
    trail._toggle_guide()
    var reached := await walk(game,false)
    check(reached,"clareira até a chave sem teleporte")
    if reached:
        trail.open()
        var button = trail._journal.find_child("Village",true,false)
        button.pressed.emit()
        check(trail.following and trail.returning and not paused,"guia da vila pelo diário")
        var back := await walk(game,true)
        check(back and not trail.following and not trail._guide.visible,"subida até a vila e chegada automática")
        check(Book.read(game.meta)==[0,1,1,1,1,1,0],"caminho não concede chaves nem selos")
    game.queue_free()
    await process_frame
    await process_frame
    saves.delete_world(key)
    root.get_node("Sfx").stop_playback()
    print("GALLERY failures=",failures)
    quit(int(failures>0))
