extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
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



func _labels(node: Node) -> Array[String]:
    var result: Array[String] = []
    if node is Label:
        result.append(node.text)
    for child in node.get_children():
        result.append_array(_labels(child))
    return result


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("Game")
    root.get_node("Settings").set_language("en")
    var id: String = root.get_node("SaveManager").create_world("QA advancements", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _load(manager, id)
    if game == null:
        quit(2)
        return
    const State = preload("res://scripts/systems/command_advancement.gd")
    _check(State.read(game.meta).is_empty(), "fresh world starts without advancements")
    var grant := "/advancement grant @s "
    var revoke := "/advancement revoke @s "
    var old_count: int = game.inventory.count_of(Ids.APPLE)
    _check(_command(game, grant + "only cuboterra:first_craft") == "Granted advancements: 1.", "grant through actual chat")
    _check(_command(game, grant + "only cuboterra:first_craft") == "Granted advancements: 0.", "grant is idempotent")
    _check(_command(game, grant + "only cuboterra:odran").begins_with("Unknown advancement"), "rejects boss and quest ids")
    _check(game.experience.level == 0 and game.inventory.count_of(Ids.APPLE) == old_count, "grant does not mint items or XP")
    var feet: Vector3 = game.player.global_position
    game.drops.spawn(feet + Vector3.UP * .6, Ids.APPLE, 1, -1, Vector3(.001, 0.0, 0.0))
    var pickup: Node3D = game.drops.get_child(game.drops.get_child_count() - 1)
    pickup.age = 1.0
    for i in 6:
        await physics_frame
    _check(game.inventory.count_of(Ids.APPLE) == old_count + 1 and State.read(game.meta).has("cuboterra:first_pickup"), "real item pickup earns advancement without command")
    game.pause_menu.statistics_requested.emit()
    await process_frame
    var popup: AcceptDialog
    for node in game.get_children():
        if node is AcceptDialog and node.title == "Statistics":
            popup = node
    var labels: Array[String] = _labels(popup) if popup != null else []
    _check("Advancements  2/3" in labels and "First Pickup · Completed" in labels and "First Build · Pending" in labels, "statistics screen reflects real earned levels")
    if popup != null:
        popup.queue_free()
        await process_frame
    _check(_command(game, revoke + "only cuboterra:first_craft") == "Revoked advancements: 1." and not State.read(game.meta).has("cuboterra:first_craft"), "revocation changes stored progression")
    game._on_open_ui(0, Vector3i.ZERO)
    game.inv_ui._craft_slots[0] = Stack.new(Ids.LOG_OAK, 1)
    game.inv_ui._craft_output.slot_pressed.emit(game.inv_ui._craft_output, MOUSE_BUTTON_LEFT)
    _check(game.inv_ui.cursor != null and game.inv_ui.cursor.id == Ids.PLANKS and State.read(game.meta).has("cuboterra:first_craft"), "normal crafting output earns revoked milestone again")
    game.inv_ui.close()
    _check(_command(game, grant + "everything") == "Granted advancements: 1." and State.read(game.meta).size() == 3, "everything grants only registered advancements")
    _check(game.save_game(), "saves advancement state")
    manager.return_to_menu()
    await process_frame
    await process_frame
    game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    _check(State.read(game.meta).size() == 3, "reopen restores advancement records")
    _check(_command(game, revoke + "everything") == "Revoked advancements: 3." and not game.meta.has(State.SAVE_KEY), "clear removes optional save key")
    game._lan_mode = true
    _check(not _command(game, grant + "everything").begins_with("Granted"), "commands are not exposed in LAN")
    game._lan_mode = false
    print("ADVANCEMENT: %d PASS, %d FAIL" % [passed, failed])
    quit(int(failed > 0))
