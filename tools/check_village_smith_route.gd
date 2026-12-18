extends SceneTree
## Vila natural da semente 1, sem editar terreno, rota ou estoque.
const Ids = preload("res://scripts/core/ids.gd")
const Village = preload("res://scripts/voxel/villages.gd")


func _initialize() -> void:
    _run.call_deferred()


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var key: String = saves.create_world("QA ferreiro natural", 1, Ids.MODE_SURVIVAL, 0, 4)
    if not manager.start_world(key):
        quit(2)
        return
    await scene_changed
    var game = current_scene
    var boot_deadline := Time.get_ticks_msec() + 20000
    while not game.started and Time.get_ticks_msec() < boot_deadline:
        await physics_frame
    if not game.started:
        quit(2)
        return
    var town = game.residents
    var work = town.production
    var world = game.world
    var plan := Village.plan(world.generator, Vector2i.ZERO)
    game.player.teleport(Vector3(plan.center) + Vector3(.5, 3, .5))
    game.sky.time_of_day = .60
    var deadline := Time.get_ticks_msec() + 10000
    while not town.people.has(3) and Time.get_ticks_msec() < deadline:
        await physics_frame
    if not town.people.has(3):
        quit(2)
        return
    var smith: Node3D = town.people[3]
    print("FERREIRO semente 1 posição ", smith.position, " ferraria ", work.forges.get(3))
    var begin := game.play_time as float
    for i in 8:
        await create_timer(5.0).timeout
        print("t=", game.play_time - begin, " fase=", smith.phase, " pos=", smith.position, " goal=", smith.goal,
            " rota=", smith.route.slice(0, 4), " stalls=", smith._stalls, " busy=", smith.busy,
            " tesouras=", work.amount(smith, Ids.SHEARS), " forja=", work.at_forge(smith))
        if work.at_forge(smith) and work.amount(smith, Ids.SHEARS) == 1 and work.amount(smith, Ids.IRON_INGOT) == 2:
            print("PASS ferreiro alcançou fornalha e forjou estoque sem fixture")
            await _finish(0)
            return
    var at: Vector3i = Vector3i(smith.position.floor())
    for x in range(at.x-1, at.x+4):
        print("CELLS x=", x, " floor=", world.get_block(x,at.y-1,at.z), " low=", world.get_block(x,at.y,at.z), " upper=", world.get_block(x,at.y+1,at.z))
    print("FAIL 40s de turno natural sem forjar")
    await _finish(1)


func _finish(code: int) -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25, true).timeout
    quit(code)
