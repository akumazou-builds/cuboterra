extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _press(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    root.push_input(event)
    var released := event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, text: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    if not game.chat.visible:
        _check(false, "atalho abre chat")
        return ""
    game.chat.input.text = text
    game.chat.input.text_submitted.emit(game.chat.input.text)
    return game.chat._entries.back()


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA dialog", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var dialog: Control = game.command_dialog
    var version := _submit(game, "/version")
    _check(version.contains(str(ProjectSettings.get_setting("application/config/version"))) and version.contains(str(Engine.get_version_info().string)), "versões reais do projeto e engine")
    _check("/version" in _submit(game, "/version unexpected"), "sem argumentos inventados")
    _check("Unknown dialog" in _submit(game, "/dialog show @s cuboterra:unknown") and not dialog.visible, "IDs não nativos recusados")
    _check("Usage" in _submit(game, "/dialog show @a cuboterra:field_guide") and not dialog.visible, "outros alvos não aceitos")
    _submit(game, "/dialog show @s cuboterra:field_guide")
    await process_frame
    _check(dialog.is_visible_in_tree() and dialog.heading.text == "Field guide" and "workbench" in dialog.body.text, "guia real renderizado")
    _check(not game.chat.visible and not game.player.input_enabled and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "painel segura os controles após enviar")
    var seconds: float = game.play_time
    _press("interact")
    await process_frame
    _check(not game.inv_ui.visible and game.play_time > seconds, "inventário bloqueado e simulação continua")
    _submit(game, "/dialog show @s cuboterra:world_status")
    var p: Vector3 = game.player.global_position
    var coords := "%d, %d, %d" % [floori(p.x), floori(p.y), floori(p.z)]
    _check(dialog.visible and dialog.heading.text == "World snapshot" and coords in dialog.body.text, "substitui guia por dados reais do mundo")
    _submit(game, "/dialog clear @s")
    _check(not dialog.visible and game.player.input_enabled and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED), "clear devolve controle")
    _submit(game, "/dialog show @s cuboterra:world_status")
    _press("pause")
    _check(not dialog.visible and not game.pause_menu.visible and game.player.input_enabled, "Escape fecha o cartão sem pausar")
    _submit(game, "/dialog show @s cuboterra:field_guide")
    await process_frame
    _check(dialog.close_button.is_visible_in_tree(), "botão de fechar aparece no cartão")
    var at: Vector2 = dialog.close_button.get_global_rect().get_center()
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.position = at
    click.global_position = at
    click.pressed = true
    root.push_input(click, true)
    var release := click.duplicate() as InputEventMouseButton
    release.pressed = false
    root.push_input(release, true)
    await process_frame
    _check(not dialog.visible and game.player.input_enabled, "clique no botão real fecha e devolve controle")
    _submit(game, "/dialog show @s cuboterra:world_status")
    _submit(game, "/kill @s")
    _check(not dialog.visible and game._death.visible and not game.player.input_enabled, "morte dispensa o diálogo sem reabilitar input")
    game._respawn()
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(not dialog.visible and dialog.dialog_id.is_empty() and game.player.input_enabled, "renasce sem reabrir o diálogo")
    _submit(game, "/dialog show @s cuboterra:field_guide")
    _check(game.save_game(), "salva com diálogo aberto")
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    _check(game != null and not game.command_dialog.visible and game.player.input_enabled, "reabrir mundo não restaura diálogo")
    game._leave_to_menu()
    await scene_changed
    await process_frame
    await process_frame
    quit(int(failures != 0))
