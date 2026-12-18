extends SceneTree
## Execute com XDG_DATA_HOME descartável. Não sobrescreve um perfil existente.
const Profile = preload("res://scripts/player/appearance.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0

func _initialize() -> void:
    run.call_deferred()


func check(value: bool, description: String) -> void:
    print("PASS " if value else "FAIL ",description)
    failures += int(not value)


func run() -> void:
    if FileAccess.file_exists(Profile.PATH) or not root.get_node("SaveManager").list_worlds().is_empty():
        quit(2)
        return
    var invalid := ConfigFile.new()
    invalid.set_value("skin", "gloves", "true")
    invalid.set_value("skin", "cut", 5)
    check(invalid.save(Profile.PATH) == OK, "prepara perfil descartável com tipo de luvas inválido")
    var recovered := Profile.read_profile()
    check(recovered.get("gloves") == false and recovered.get("cut") == 5,
        "tipo inválido desliga luvas sem perder o restante do perfil")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.PATH))
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._edit_skin()
    await process_frame
    var e = current_scene._root.get_child(-1)
    check(e.sheet.get_size()==Vector2i(256,256),"prévia 256")
    e.locks[3].button_pressed = true
    var initial: String = e.draft.colors[3]
    var styles := {}
    for preset in Profile.PRESETS:
        e._preset(preset)
        styles[Profile.compose(e.draft).get_data().hex_encode().sha256_text()] = true
    check(styles.size()==12 and e.draft.colors[3]==initial,"12 estilos preservam cor fixada")
    e.mirror.button_pressed = true
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.position = Vector2(5,5)
    click.pressed = true
    e._draw_pixel(click)
    check(e.draft.paint.has(0) and e.draft.paint.has(31),"espelho")
    e._undo(e.history,e.future)
    check(e.draft.paint.is_empty(),"desfazer")
    e._undo(e.future,e.history)
    check(e.draft.paint.size()==2,"refazer")
    e.draft.cut = 5
    e.draft.gloves = true
    e._save()
    await process_frame
    var saved := Profile.read_profile()
    check(saved.cut==5 and saved.gloves and saved.paint.size()==2,"perfil em disco")
    current_scene._edit_skin()
    await process_frame
    e = current_scene._root.get_child(-1)
    e.dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
    e._selected("user://teste.png")
    e._reset()
    e.dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
    e._selected("user://teste.png")
    check(e.draft.paint.size()==8192,"PNG válido")
    e.cancel()
    await process_frame
    check(Profile.read_profile().paint.size()==2,"cancelar mantém perfil")
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "1557406479"
    current_scene._rd_slider.value = 3
    current_scene._on_create_confirm()
    await scene_changed
    var g = current_scene
    while not g.started:
        await physics_frame
    var p = g.player
    check(p._hair_parts[4].visible and p._palms.size()==4,"trança e mãos")
    check(p._skin_views.size()==4 and p._skin_views[0].get_shader_parameter("atlas")==p.skin_texture,"duas mangas e mãos na câmera")
    check(g.world.mat_opaque.get_shader_parameter("atlas")!=p.skin_texture,"atlas do mundo isolado")
    var preview = g.inv_ui._preview
    preview.sync(p)
    var inv = p.inventory
    var old = inv.slots[inv.ARMOR_START]
    inv.slots[inv.ARMOR_START] = Stack.new(Ids.ARMOR_FIRST,1,17,2)
    p.refresh_armor()
    preview.sync(p)
    check(not p._hair_parts[4].visible and not preview._hair[4].visible,"capacete esconde trança")
    inv.slots[inv.ARMOR_START] = old
    p.refresh_armor()
    g._pause()
    g.pause_menu._edit_skin()
    await process_frame
    e = g.pause_menu.editor
    e._reset()
    e._save()
    await process_frame
    g._resume()
    preview.sync(p)
    check(p.skin_revision==2 and preview._revision==2 and not p._hair_parts[4].visible,"pausa e mochila sincronizadas")
    var world_id: String = g.world_id
    g.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.18).timeout
    print("SKINS failures=",failures)
    quit(int(failures>0))
