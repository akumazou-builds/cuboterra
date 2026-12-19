extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failed += int(not ok)


func _load(manager: Node, id: String) -> Node:
    if not manager.start_world(id):
        return null
    var until := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            return current_scene
        await process_frame
    return null


func _command(game: Node, text: String) -> String:
    var chat = game.chat
    chat.open(text)
    chat.input.text_submitted.emit(chat.input.text)
    return chat._entries.back()



func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("Game")
    root.get_node("Settings").set_language("en")
    var id: String = root.get_node("SaveManager").create_world("QA data query", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _load(manager, id)
    if game == null:
        quit(2)
        return
    var line := "/data get entity @s"
    var result := _command(game, line)
    _check(result.begins_with("Player data: {Health:20.000, foodLevel:20, XpLevel:0") and result.contains("Rotation:["), "root query displays real public player summary")
    _command(game, "/xp set @s 4 levels")
    _check(_command(game, line + " XpLevel") == "Data XpLevel: 4.", "XP query tracks existing experience system")
    _command(game, "/damage @s 1.5")
    _check(_command(game, line + " Health") == "Data Health: 18.500.", "health query tracks actual damage")
    _check(_command(game, line + " Health 2.5") == "Data Health (scaled): 46.", "scaled result floors like Java")
    var p: Vector3 = game.player.global_position
    _check(_command(game, line + " Pos[0]") == "Data Pos[0]: %.3f." % p.x, "indexed position reads the current body coordinate")
    _command(game, "/rotate @s 90 25")
    _check(_command(game, line + " Rotation") == "Data Rotation: [90.000, 25.000].", "rotation query follows camera")
    var manifest: Dictionary = game.meta.duplicate(true)
    var items: Array = game.inventory.serialize()
    _check(_command(game, line + " Inventory").contains("Path unavailable"), "rejects arbitrary data paths")
    _check(_command(game, line + " Rotation[2]").contains("Path unavailable"), "rejects out-of-range index")
    _check(_command(game, line + " Pos 3").begins_with("Usage:"), "list cannot be scaled")
    _check(_command(game, "/data modify entity @s Health set value 1").begins_with("Usage:"), "rejects write commands")
    _check(game.meta == manifest and game.inventory.serialize() == items and is_equal_approx(game.stats.health, 18.5), "reads and rejected writes leave state intact")
    game._lan_mode = true
    _check(not _command(game, line).begins_with("Player data:"), "does not query LAN")
    game._lan_mode = false
    print("DATA: %d PASS, %d FAIL" % [passed, failed])
    quit(int(failed > 0))
