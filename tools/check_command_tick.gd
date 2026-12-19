extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> void:
    print("PASS " if ok else "FAIL ", message)
    failures += int(not ok)


func _submit(game: Node, text: String) -> String:
    game.chat.open(text)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    var reply: String = game.chat._entries.back()
    print("CHAT ", reply)
    if game.chat.visible:
        game.chat.close()
    return reply


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA tick", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < until and (not is_instance_valid(current_scene) or not current_scene.get("started")):
        await process_frame
    var game := current_scene
    if game == null or not game.get("started"):
        quit(2)
        return
    var rate := Engine.physics_ticks_per_second
    var clock: float = game.play_time
    var scale := Engine.time_scale
    var schedules: Array = game._command_schedule.save_state()
    var original_pause := paused
    var target := "%d ticks/s" % rate
    var budget := "%.2f ms" % (1000.0 / float(rate))
    var snapshot := _submit(game, "/tick query")
    _check(target in snapshot and budget in snapshot, "consulta reporta taxa configurada e intervalo calculado")
    _check(" FPS" in snapshot and snapshot.split("\n").size() == 3, "consulta reporta medições do motor e contadores do mundo")
    var physics_before := Engine.physics_ticks_per_second
    _check("/tick query" in _submit(game, "/help tick"), "consulta aparece na ajuda interativa")
    _check("/tick query" in _submit(game, "/tick freeze") and "/tick query" in _submit(game, "/tick rate 10"), "alterações globais são rejeitadas explicitamente")
    _check(Engine.physics_ticks_per_second == physics_before and Engine.time_scale == scale and paused == original_pause and game.play_time == clock and game._command_schedule.save_state() == schedules, "consulta não altera relógio, pausa, física ou fila do mundo")
    await physics_frame
    await process_frame
    _check(game.play_time > clock, "mundo continua ativo depois da consulta")
    game.hunger_games = true
    game.spectator = true
    _check(" FPS" not in _submit(game, "/tick query"), "Hunger Games não ganha acesso ao diagnóstico")
    game.hunger_games = false
    game.spectator = false
    game._lan_mode = true
    _check(" FPS" not in _submit(game, "/tick query"), "LAN continua sem comandos de mundo")
    game._lan_mode = false
    quit(int(failures > 0))
