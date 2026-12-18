extends SceneTree
## Reproduz falha de metadata enquanto o jogador tenta fechar o mundo.
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use um XDG_DATA_HOME descartável.")
        quit(1)
        return
    # Este teste não usa áudio. Evita iniciar a música no driver Dummy.
    root.get_node("Sfx").stop_playback()
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA save e saída", 1557406479, 0, 2, 2)
    if id.is_empty() or not manager.start_world(id):
        check(false, "mundo descartável inicia")
        quit(1)
        return
    await scene_changed
    var game = current_scene
    for _step in range(1800):
        if game.started:
            break
        await physics_frame
    if not game.started:
        check(false, "mundo carregou")
        quit(1)
        return
    var temporary: String = saves.world_path(id) + "/world.json.tmp"
    check(DirAccess.make_dir_absolute(temporary) == OK, "bloqueio descartável preparado")
    game._autosave = game.AUTOSAVE_SECONDS
    game._process(0.0)
    var notices: Array = game.hud._msg_box.get_children()
    check(not notices.is_empty() and "Não foi possível salvar" in notices.back().text, "autosave não anuncia sucesso após falha")
    game._leave_to_menu()
    await process_frame
    check(current_scene == game and is_instance_valid(game._save_failure) and paused, "tentativa de sair mantém o mundo e abre escolha")
    if not is_instance_valid(game._save_failure):
        quit(1)
        return
    game._save_failure.canceled.emit()
    await process_frame
    check(current_scene == game and not paused and game.player.input_enabled, "voltar restaura os controles")
    check(DirAccess.remove_absolute(temporary) == OK, "bloqueio de teste removido")
    game._leave_to_menu()
    await scene_changed
    check(current_scene != game and not saves.load_meta(id).is_empty(), "nova tentativa salva e retorna ao menu")
    quit(int(failures != 0))
