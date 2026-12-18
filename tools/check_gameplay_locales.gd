extends SceneTree
## Quatro idiomas na mesma sessão, no HUD e na interface de jogo reais.
const Ids = preload("res://scripts/core/ids.gd")
const Locale = preload("res://scripts/core/localization.gd")
const Items = preload("res://scripts/systems/item_database.gd")
var tests := 0
var failures := 0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, note: String) -> void:
    tests += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", note)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    var settings = root.get_node("Settings")
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("Planície", 121126, Ids.MODE_CREATIVE, 0, 3)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var stop := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < stop:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            break
        await process_frame
    var game = current_scene
    if not is_instance_valid(game) or not game.get("started"):
        quit(2)
        return
    _check(settings.locale == "en", "o mundo de um perfil novo usa inglês")
    var keys := InputEventKey.new()
    keys.keycode = KEY_F3
    keys.physical_keycode = KEY_F3
    keys.pressed = true
    root.push_input(keys, true)
    _check(game.hud._debug.visible, "F3 abre o HUD de diagnóstico")
    game._on_open_ui(game.inv_ui.MODE_INVENTORY, Vector3i.ZERO)
    var view = game.inv_ui
    var debug_prefix := ["Biome: ", "Bioma: ", "Bioma: ", "生物群系："]
    var terrain := ["Rendering: ", "Renderizado: ", "Renderização: ", "渲染："]
    var plain := ["Plains", "Llanura", "Planície", "平原"]
    var snapshots := "--snapshots" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
    for j in range(4):
        settings.set_language(Locale.LOCALES[j])
        await process_frame
        var debug: String = game.debug_text()
        _check(debug.contains(debug_prefix[j]) and debug.contains(terrain[j]), "campos compostos do F3 em " + Locale.LOCALES[j])
        _check(str(TranslationServer.translate(Ids.BIOME_NAMES[0])) == plain[j], "nome de bioma em " + Locale.LOCALES[j])
        _check(game.meta.name == "Planície", "nome literal do mundo preservado em " + Locale.LOCALES[j])
        _check(view.visible and view._category.get_item_text(0) == str(TranslationServer.translate("Todos")), "catálogo criativo atualizado em " + Locale.LOCALES[j])
        _check(Items.item_name(Ids.SHIELD) != Items.raw_item_name(Ids.SHIELD) if j != 2 else Items.item_name(Ids.SHIELD) == Items.raw_item_name(Ids.SHIELD), "nome de item segue o idioma " + Locale.LOCALES[j])
        if snapshots:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("user://inventory_" + Locale.LOCALES[j] + ".png")
    view.close()
    if snapshots:
        for j in [0, 3]:
            settings.set_language(Locale.LOCALES[j])
            await create_timer(.5).timeout
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png("user://debug_" + Locale.LOCALES[j] + ".png")
    root.get_node("Sfx").stop_playback()
    await create_timer(.2).timeout
    print("GAMEPLAY LOCALES %d/%d" % [tests - failures, tests])
    quit(int(failures > 0))
