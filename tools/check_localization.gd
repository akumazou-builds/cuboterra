extends SceneTree
const UI = preload("res://scripts/ui/ui_theme.gd")
const Localization = preload("res://scripts/core/localization.gd")
const ChineseFont = preload("res://assets/i18n/CuboterraCJKInterface.otf")

var count := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, note: String) -> void:
    print("PASS " if ok else "FAIL ", note)
    count += 1
    failed += int(not ok)


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    var settings := root.get_node("Settings")
    var saved := ConfigFile.new()
    if OS.get_cmdline_user_args().has("reopen"):
        _check(settings.locale == "es" and TranslationServer.translate("Jogar") == "Jugar", "novo processo restaura espanhol")
        _check(settings.bindings["jump"] == KEY_J and settings.fps_limit == 60, "atalho e limite de quadros mantidos")
        quit(int(failed > 0))
        return
    _check(settings.locale == "en" and TranslationServer.translate("Jogar") == "Play", "perfil novo começa em inglês")
    var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
    root.add_child(menu)
    var panel: Node = menu._screens["settings"]
    var picker: OptionButton = panel.find_child("Language", true, false)
    _check(picker.item_count == 4 and picker.selected == 0 and picker.get_item_text(3) == "简体中文", "quatro idiomas no menu real")
    var sample: Dictionary = {"id": "test", "name": "Jogar", "seed": 121126, "mode": 0, "difficulty": 0}
    var titles := ["Graphics", "Gráficos", "Gráficos", "图形"]
    var survival := ["Survival", "Supervivencia", "Sobrevivência", "生存"]
    var saved_modes := ["Seed: 121126 · Survival · Peaceful", "Semilla: 121126 · Supervivencia · Pacífico", "Semente: 121126 · Sobrevivência · Pacífico", "种子：121126 · 生存 · 和平"]
    var pause: Control = load("res://scripts/ui/pause_menu.gd").new()
    root.add_child(pause)
    picker.select(1)
    picker.item_selected.emit(1)
    picker.select(0)
    picker.item_selected.emit(0)
    for index in 4:
        picker.select(index)
        picker.item_selected.emit(index)
        await process_frame
        _check(TranslationServer.get_locale() == Localization.LOCALES[index], "seletor aplica " + Localization.LOCALES[index])
        _check(panel.tabs.get_tab_title(0) == titles[index] and menu._mode_opt.get_item_text(0) == survival[index], "abas e opções " + Localization.LOCALES[index])
        _check(pause.difficulty_option.get_item_text(0) == String(TranslationServer.translate("Pacífico")), "alteração chega à pausa " + Localization.LOCALES[index])
        var card: Control = menu._world_card(sample)
        var label: Label = card.get_child(0).get_child(0).get_child(0)
        var mode: Label = label.get_parent().get_child(1)
        _check(label.text == "Jogar" and not label.can_auto_translate() and mode.text == saved_modes[index], "texto formatado e nome literal " + Localization.LOCALES[index])
        card.free()
    var chars := {}
    var missing := []
    var catalog := FileAccess.open(Localization.CATALOG, FileAccess.READ)
    while not catalog.eof_reached():
        var line := catalog.get_line()
        if line.is_empty():
            continue
        var text := line.get_slice("\t", 3)
        for character in text:
            var code: int = character.unicode_at(0)
            if code >= 0x3000 or code == 0xff1a:
                chars[code] = true
    for code in chars:
        if not ChineseFont.has_char(code):
            missing.append(code)
    _check(chars.size() > 250 and missing.is_empty(), "fonte empacotada cobre %d glifos chineses (faltantes: %s)" % [chars.size(), str(missing)])
    _check(UI.get_theme().default_font.has_char(0x754c), "tema usa a fonte para texto chinês")
    saved.set_value("interface", "locale", "desconhecido")
    _check(saved.save("user://settings.cfg") == OK, "fixture inválida gravada apenas no perfil descartável")
    settings.load_settings()
    _check(settings.locale == "en", "idioma inválido volta a inglês")
    settings.set_language("es")
    settings.rebind("jump", KEY_J)
    settings.fps_limit = 60
    settings.apply_and_save()
    _check(saved.load("user://settings.cfg") == OK and saved.get_value("interface", "locale") == "es", "escolha persistida")
    root.remove_child(pause)
    pause.free()
    root.remove_child(menu)
    menu.free()
    print("LOCALIZATION %d/%d" % [count - failed, count])
    quit(int(failed > 0))
