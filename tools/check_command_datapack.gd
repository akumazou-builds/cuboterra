extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const DataPack = preload("res://scripts/systems/command_datapack.gd")
const PACK := "cuboterra:routines"
const DAWN := "cuboterra:camp_dawn"
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> void:
    print("PASS " if ok else "FAIL ", message)
    failures += int(not ok)


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _submit(game: Node, text: String) -> String:
    game.chat.open(text)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    var result: String = game.chat._entries.back()
    print("CHAT ", result)
    if game.chat.visible:
        game.chat.close()
    return result


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA datapack", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    _check(not game.meta.has(DataPack.SAVE_KEY) and PACK in _submit(game, "/datapack list enabled"), "mundo sem chave usa pacote padrão")
    _check(PACK not in _submit(game, "/datapack list available"), "pacote ativo não aparece na lista de disponíveis")
    var combined := _submit(game, "/datapack list")
    _check(combined.count(PACK) == 1 and combined.split("\n").size() == 2, "lista completa mostra as duas categorias")
    _check("/datapack list" in _submit(game, "/help datapack"), "ajuda descreve o subset")
    _submit(game, "/weather rain")
    _submit(game, "/function " + DAWN)
    _check(game.weather.kind == game.weather.Kind.CLEAR, "rotina padrão ainda executa alterações reais")
    _submit(game, "/schedule function " + DAWN + " 40s")
    var queued: Array = game._command_schedule.save_state()
    _submit(game, "/datapack disable " + PACK)
    _check(DataPack.routines_enabled(game.meta) and queued.size() == 1 and game._command_schedule.save_state() == queued, "desativar enquanto há rotina programada não perde ou altera fila")
    _submit(game, "/schedule clear " + DAWN)
    _submit(game, "/datapack disable " + PACK)
    _check(game.meta.get(DataPack.SAVE_KEY) == false and PACK not in _submit(game, "/datapack list enabled")
        and PACK in _submit(game, "/datapack list available"), "estado desligado muda as listas e é explícito")
    _submit(game, "/weather rain")
    _submit(game, "/function " + DAWN)
    _submit(game, "/schedule function " + DAWN + " 1s")
    _check(game.weather.kind == game.weather.Kind.RAIN and not game._command_schedule.has_pending(), "desligado bloqueia efeito direto e agendamento")
    _submit(game, "/datapack enable ../../arbitrary")
    _submit(game, "/datapack create unsupported test")
    _submit(game, "/datapack enable " + PACK + " first")
    _check(game.meta.get(DataPack.SAVE_KEY) == false, "IDs arbitrários, criação e regras de ordem não são aceitos")
    _check(game.save_game(), "save armazena a desativação")
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(game.meta.get(DataPack.SAVE_KEY) == false and not game._command_schedule.has_pending(), "reabertura preserva pacote desativado e não restaura fila")
    _submit(game, "/weather rain")
    _submit(game, "/function " + DAWN)
    _check(game.weather.kind == game.weather.Kind.RAIN, "a função continua sem efeito depois de reabrir")
    game._lan_mode = true
    _submit(game, "/datapack enable " + PACK)
    game._lan_mode = false
    game.hunger_games = true
    game.spectator = true
    _submit(game, "/datapack enable " + PACK)
    game.hunger_games = false
    _submit(game, "/datapack enable " + PACK)
    game.spectator = false
    _check(game.meta.get(DataPack.SAVE_KEY) == false, "LAN, Hunger Games e espectador não ativam pacote")
    _submit(game, "/datapack enable " + PACK)
    _submit(game, "/function " + DAWN)
    _submit(game, "/schedule function " + DAWN + " 20s")
    _check(game.meta.get(DataPack.SAVE_KEY) == true and game.weather.kind == game.weather.Kind.CLEAR
        and game._command_schedule.has_pending(), "reativar restaura rotina e agendamento")
    print("DATAPACK RESULT failures=", failures)
    quit(int(failures > 0))
