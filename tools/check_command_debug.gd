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
    var id: String = saves.create_world("QA debug profile", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var metadata: Dictionary = game.meta.duplicate(true)
    _check("No terrain profile" in _submit(game, "/debug stop") and game.world.main_thread_probe == null, "sem trabalho padrão")
    _check("Usage" in _submit(game, "/debug function nope"), "subcomando não suportado recusado")
    _submit(game, "/debug start")
    var probe: Node = game.world.main_thread_probe
    _check(is_instance_valid(probe) and probe.end_usec > Time.get_ticks_usec(), "start registra instrumentação por prazo")
    await process_frame
    await process_frame
    _check(probe.frame_count > 0 and probe._peak[0] >= 0 and probe._total[0] > 0, "cena real mede trabalho principal")
    _check("already running" in _submit(game, "/debug start") and game.world.main_thread_probe == probe, "start duplicado não reinicia")
    var report := _submit(game, "/debug stop")
    _check(report.count("\n") == 4 and "Terrain simulation" in report and "main-thread frames" in report, "resumo contém quatro etapas reais")
    var frames: int = probe.frame_count
    await process_frame
    await process_frame
    _check(game.world.main_thread_probe == null and probe.frame_count == frames and metadata == game.meta, "stop desliga o custo e não grava dados do jogo")
    _submit(game, "/debug start")
    _press("pause")
    frames = probe.frame_count
    await create_timer(0.25, true).timeout
    _check(paused and frames == probe.frame_count, "pausa deixa de medir a simulação")
    game._resume()
    probe.end_usec = Time.get_ticks_usec()
    await process_frame
    await process_frame
    _check(game.world.main_thread_probe == null and "Terrain profile" in _submit(game, "/debug stop"), "fim automático preserva resultado para leitura")
    _submit(game, "/debug start")
    _submit(game, "/kill @s")
    _check(game.world.main_thread_probe == null and game._death.visible, "morte encerra amostragem")
    quit(int(failures != 0))
