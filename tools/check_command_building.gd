extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    passed += int(ok)
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var id: String = root.get_node("SaveManager").create_world("QA building commands", 121126, Ids.MODE_CREATIVE, 0, 3)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var stop := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < stop:
        await process_frame
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            break
    var game = current_scene
    if game.scene_file_path != "res://scenes/game_world.tscn" or not game.started:
        quit(2)
        return
    game.set_gameplay(false)
    var actor = game.player
    var chat = game.chat
    var p: Vector3 = actor.global_position
    chat._command("rotate @s 0 0")
    check((-actor.head.global_basis.z).is_equal_approx(Vector3.BACK), "Java angle zero looks south in actual Godot camera")
    chat._command("rotate @p ~90 ~30")
    var view: Vector3 = -actor.head.global_basis.z
    check(is_equal_approx(view.x, -sqrt(3) / 2) and is_equal_approx(view.y, -0.5) and absf(view.z) < 0.00001, "relative angles turn left and down")
    chat._command("rotate @a facing ~3 ~ ~0")
    check((-actor.head.global_basis.z).is_equal_approx(Vector3.RIGHT), "facing coordinates align actual view")
    chat._command("rotate @s facing ~ ~ ~")
    chat._command("rotate @s ~90 nan")
    chat._command("rotate @r 0 0")
    check((-actor.head.global_basis.z).is_equal_approx(Vector3.RIGHT), "degenerate and invalid inputs leave orientation unchanged")
    actor.seated = true
    chat._command("rotate @s 0 90")
    actor.seated = false
    game._lan_mode = true
    chat._command("rotate @s 0 90")
    game._lan_mode = false
    check((-actor.head.global_basis.z).is_equal_approx(Vector3.RIGHT) and actor.global_position.is_equal_approx(p), "no seat or LAN bypass and no teleport")
    chat._command("rotate @s 180 0")
    check((-actor.head.global_basis.z).is_equal_approx(Vector3.FORWARD), "bounded yaw aligns north")

    var lo := Vector3i(floori(p.x) + 4, 105, floori(p.z) + 4)
    var hi := lo + Vector3i.ONE * 2
    chat._command("fill %d %d %d %d %d %d bricks outline" % [hi.x, hi.y, hi.z, lo.x, lo.y, lo.z])
    var bricks := 0
    for x in range(lo.x, hi.x + 1):
        for y in range(lo.y, hi.y + 1):
            for z in range(lo.z, hi.z + 1):
                bricks += int(game.world.get_block(x,y,z) == Ids.BRICKS)
    check(bricks == 26 and game.world.get_block(lo.x+1,lo.y+1,lo.z+1) == Ids.AIR, "fill outline places 26 shell blocks and leaves the 3x3x3 center empty")
    var begin := lo + Vector3i(-2, 0, 0)
    chat._command("fill %d %d %d %d %d %d stone outline" % [begin.x,begin.y,begin.z,lo.x,lo.y,lo.z])
    check(game.world.get_block(begin.x, begin.y, begin.z) == Ids.AIR and game.world.get_block(lo.x,lo.y,lo.z) == Ids.BRICKS,
        "one occupied destination rejects the entire outline with no partial writes")
    var future := begin + Vector3i.UP
    var interfere := func(changed: Vector3i, _old: int, new_id: int) -> void:
        if changed == begin and new_id == Ids.STONE:
            game.world.set_block(future.x, future.y, future.z, Ids.GLASS)
    game.world.block_changed.connect(interfere)
    chat._command("fill %d %d %d %d %d %d stone" % [begin.x,begin.y,begin.z,future.x,future.y,future.z])
    game.world.block_changed.disconnect(interfere)
    check(game.world.get_block(begin.x,begin.y,begin.z) == Ids.AIR and game.world.get_block(future.x,future.y,future.z) == Ids.GLASS,
        "synchronous edit aborts the fill and rollback preserves the other writer's block")
    chat._command("gamemode survival")
    chat._command("fill %d %d %d %d %d %d stone outline" % [begin.x,begin.y,begin.z,begin.x,begin.y,begin.z])
    check(game.world.get_block(begin.x,begin.y,begin.z) == Ids.AIR, "outline stays scoped to Creative")
    print("BUILDING COMMANDS: ", passed, " PASS, ", failed, " FAIL")
    quit(int(failed > 0))
