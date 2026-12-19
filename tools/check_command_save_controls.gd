extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var failures := 0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _press(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    root.push_input(event)
    var released := event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, text: String) -> void:
    _press("command_chat")
    if not game.chat.visible:
        _check(false, "atalho abre chat")
        return
    game.chat.input.text = text
    game.chat.input.text_submitted.emit(game.chat.input.text)
    print("CHAT ", game.chat._entries.back())


func _idle(seconds: float) -> void:
    await create_timer(seconds, true).timeout


func _wait_writing(game: Node, state: bool) -> bool:
    var until := Time.get_ticks_msec() + 5000
    while game._autosave_running != state and Time.get_ticks_msec() < until:
        await process_frame
    return game._autosave_running == state


func _set_cell(game: Node, cell: Vector3i, id: int) -> void:
    game.world.set_block(cell.x, cell.y, cell.z, id)


func _get_cell(game: Node, cell: Vector3i) -> int:
    return game.world.get_block(cell.x, cell.y, cell.z)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA save controls", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var cell := Vector3i(game.player.position.floor()) + Vector3i(2, 0, 2)
    cell.y = 120
    var chunk_key := Vector2i(cell.x >> 4, cell.z >> 4)
    _set_cell(game, cell, Ids.COBBLE)
    game._autosave = game.AUTOSAVE_SECONDS
    _check(await _wait_writing(game, true), "checkpoint periódico real entra em andamento")
    _submit(game, "/save-off")
    _check(not game._periodic_save_paused and game._autosave_running, "save-off não cancela checkpoint em andamento")
    _check(await _wait_writing(game, false), "checkpoint termina pelo caminho nativo")
    _check(not game.world.modified_chunk_keys().has(chunk_key), "checkpoint escreveu alteração de chunk")

    _submit(game, "/save-off")
    _press("debug_info")
    await _idle(0.3)
    _check(game._periodic_save_paused and game.hud._debug.visible
        and TranslationServer.translate("Salvamentos periódicos: pausados nesta sessão.") in game.hud._debug.text,
        "pausa limitada à sessão e visível no F3")
    _set_cell(game, cell, Ids.PLANKS)
    game.inventory.slots[0] = Stack.new(Ids.APPLE, 3)
    _check(game.world.save_modified_chunk(chunk_key) and not game.world.modified_chunk_keys().has(chunk_key),
        "escrita direta nativa de chunk permanece disponível com save-off")
    _set_cell(game, cell, Ids.BRICKS)
    game._autosave = game.AUTOSAVE_SECONDS
    await _idle(0.25)
    _check(not game._autosave_running and game.world.modified_chunk_keys().has(chunk_key),
        "checkpoint periódico não inicia mesmo com intervalo vencido")
    _submit(game, "/save-all invalid")
    _submit(game, "/save flush")
    _check(game.world.modified_chunk_keys().has(chunk_key), "sufixo inválido e flush fora de save-all não escrevem")
    _submit(game, "/minecraft:save-all flush")
    var data: Dictionary = saves.load_meta(id)
    _check(not game.world.modified_chunk_keys().has(chunk_key) and game._periodic_save_paused
        and data.player.inventory[0][0] == Ids.APPLE and data.player.inventory[0][1] == 3,
        "flush escreve chunk e inventário antes de retornar sem reativar autosave")

    # Reopen directly without invoking the exit save to verify the flush itself.
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(_get_cell(game, cell) == Ids.BRICKS and game.inventory.count_of(Ids.APPLE) == 3
        and not game._periodic_save_paused, "flush persiste na reabertura e pausa não é gravada")
    _submit(game, "/save-off")
    game._autosave = game.AUTOSAVE_SECONDS
    _submit(game, "/save-on")
    _check(not game._periodic_save_paused and game._autosave < 0.01, "save-on reinicia o intervalo do zero")
    _set_cell(game, cell, Ids.STONE)
    game._autosave = game.AUTOSAVE_SECONDS
    _check(await _wait_writing(game, true) and await _wait_writing(game, false)
        and not game.world.modified_chunk_keys().has(chunk_key), "checkpoint volta a funcionar depois de save-on")
    _submit(game, "/save-off")
    _set_cell(game, cell, Ids.COBBLE)
    game.inventory.slots[0] = Stack.new(Ids.APPLE, 7)
    _press("pause")
    game.pause_menu.save_menu_requested.emit()
    await scene_changed
    _check(current_scene.scene_file_path == "res://scenes/main_menu.tscn",
        "sair pelo menu continua salvando com save-off")
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(_get_cell(game, cell) == Ids.COBBLE and game.inventory.count_of(Ids.APPLE) == 7
        and not game._periodic_save_paused, "saída persistiu chunk e inventário e nova sessão inicia padrão")
    root.get_node("Sfx").stop_playback()
    await _idle(0.2)
    quit(int(failures > 0))
