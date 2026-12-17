extends SceneTree
## Executar com XDG_DATA_HOME descartável.
const Library = preload("res://scripts/player/skin_library.gd")
const Profile = preload("res://scripts/player/appearance.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    failures += int(not ok)
    print("PASS " if ok else "FAIL ",label)


func run() -> void:
    if FileAccess.file_exists(Library.PATH) or FileAccess.file_exists(Profile.PATH):
        quit(2)
        return
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._edit_skin()
    await process_frame
    var editor = current_scene._root.get_child(-1)
    editor.draft.paint[8191] = Color.RED
    editor.draft.cut = 4
    editor.profile_name.text = "  Viajante  "
    editor._store_profile(false)
    check(editor._profile_selected()=="Viajante","cópia com nome normalizado")
    editor.draft.paint.clear()
    editor.draft.cut = 1
    editor.profile_name.text = "viajante"
    editor._store_profile(false)
    check(editor.library.entries.size()==1,"sem duplicata")
    editor.profile_name.text = "Caçador"
    editor._store_profile(true)
    var saved := Library.new().copy_of("Caçador")
    check(saved.get("cut")==4 and saved.paint.get(8191)==Color.RED,"renomear mantém pintura e corte originais")
    editor._load_profile()
    check(editor.draft==saved and not FileAccess.file_exists(Profile.PATH),"carregar só altera rascunho")
    editor.cancel()
    await process_frame
    check(not FileAccess.file_exists(Profile.PATH) and Library.new().entries.size()==1,"cancelar preserva cópia sem aplicar")
    current_scene._edit_skin()
    await process_frame
    editor = current_scene._root.get_child(-1)
    editor.profile_list.select(0)
    editor._load_profile()
    editor._confirm_delete()
    check(editor.deletion.visible and Library.new().entries.size()==1,"confirmação antes da exclusão")
    editor.deletion.get_cancel_button().pressed.emit()
    await process_frame
    check(not editor.deletion.visible and Library.new().entries.size()==1,"cancelar exclusão")
    editor._confirm_delete()
    editor.deletion.get_ok_button().pressed.emit()
    await process_frame
    check(Library.new().entries.is_empty() and editor.draft==saved,"excluir mantém rascunho")
    editor._save()
    await process_frame
    check(Profile.read_profile()==saved,"aplicar persiste perfil completo")
    var invalid := Profile.defaults()
    invalid.paint[8192] = Color.GREEN
    check(not Library.new().store("Inválido",invalid).is_empty(),"validação de pintura")
    root.get_node("Sfx").stop_playback()
    await create_timer(.18).timeout
    print("SKIN_LIBRARY failures=",failures)
    quit(int(failures>0))
