extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Perf = preload("res://scripts/systems/command_perf.gd")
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


func _frames(count: int) -> void:
    for i in count:
        await process_frame


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA perf", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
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
    _check("/perf <start|stop>" in _submit(game, "/help perf"), "ajuda exibe apenas a sintaxe implementada")
    _submit(game, "/perf stop")
    _check(game.get_node_or_null(Perf.NODE_NAME) == null, "parar sem gravação não cria sampler ocioso")
    _submit(game, "/perf start")
    var capture := game.get_node_or_null(Perf.NODE_NAME)
    if capture == null:
        quit(2)
        return
    _check(capture.recording and capture.is_processing(), "chat ativa sampler real")
    var first_start: int = capture._started_usec
    _submit(game, "/perf start")
    _check(capture._started_usec == first_start, "start duplicado não reinicia ou perde contadores")
    await _frames(3)
    var initial_total: int = capture._count
    paused = true
    await _frames(4)
    _check(capture._count == initial_total, "menu pausado não conta como travamento")
    paused = false
    await _frames(3)
    OS.delay_msec(80)
    await _frames(3)
    var reply := _submit(game, "/perf stop")
    _check(Perf.REPORT_PATH in reply and not capture.recording and not capture.is_processing(), "stop cria relatório e desliga processamento")
    var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(Perf.REPORT_PATH))
    var numeric := raw is Dictionary
    if numeric:
        for value in raw.values():
            numeric = numeric and (value is int or value is float)
    _check(numeric and raw.size() == 10 and not raw.has("world") and not raw.has("path"), "arquivo só contém métricas numéricas, sem identidade ou caminho")
    _check(numeric and raw.get("main_loop_interval_peak_ms", 0) >= 70.0 and raw.get("main_loop_intervals_at_least_50_ms", 0) >= 1 and raw.get("sampled_interval_count", 0) > 0, "atraso de teste aparece no pico e contador de engasgos")
    var saved_before := FileAccess.get_file_as_string(Perf.REPORT_PATH)
    _submit(game, "/perf start")
    game.spectator = true
    await _frames(2)
    game.spectator = false
    _check(not capture.is_processing() and FileAccess.get_file_as_string(Perf.REPORT_PATH) == saved_before, "troca para espectador cancela sem substituir relatório")
    _submit(game, "/perf start")
    until = Time.get_ticks_msec() + 14000
    while capture.recording and Time.get_ticks_msec() < until:
        await process_frame
    raw = JSON.parse_string(FileAccess.get_file_as_string(Perf.REPORT_PATH))
    _check(not capture.recording and not capture.is_processing() and raw is Dictionary and raw.get("capture_wall_seconds", 0) >= 9.99, "10 s encerram automaticamente e substituem o relatório anterior")
    game._lan_mode = true
    _submit(game, "/perf start")
    _check(not capture.is_processing(), "LAN não pode iniciar medição pelo chat")
    game._lan_mode = false
    print("PERF RESULT failures=", failures)
    quit(int(failures > 0))
