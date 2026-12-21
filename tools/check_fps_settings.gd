extends SceneTree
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
    var panel: Control = load("res://scripts/ui/settings_panel.gd").new()
    root.add_child(panel)
    panel.tabs.current_tab = 1
    var action: String = settings.DEFAULT_KEYS.keys()[0]
    var button: Button = panel._key_buttons[action]
    panel._start_rebind(action, button)
    panel.tabs.current_tab = 0
    _check(panel._rebind_action == "" and button.text == settings.key_label(action), "trocar de aba cancela a captura e restaura a tecla")
    panel.tabs.current_tab = 1
    panel._start_rebind(action, button)
    panel.hide()
    _check(panel._rebind_action == "" and button.text == settings.key_label(action), "ocultar o painel cancela a captura de teclas")
    panel.show()
    _check(settings.fps_limit == 0 and Engine.max_fps == 0, "padrão legado sem limite extra")
    panel._on_fps_limit_selected(3)
    _check(settings.fps_limit == 60 and Engine.max_fps == 60, "escolha do painel aplica 60 FPS")
    settings.limit_background_fps = true
    settings.apply_and_save()
    settings._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    _check(Engine.max_fps == 15, "fora de foco aplica 15")
    settings._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    _check(Engine.max_fps == 60, "foco restaura o limite escolhido")
    settings.fps_limit = 0
    settings.limit_background_fps = false
    settings.load_settings()
    settings.apply_video()
    _check(settings.fps_limit == 60 and settings.limit_background_fps and Engine.max_fps == 60, "preferências sobrevivem à leitura do disco")
    settings.limit_background_fps = false
    settings._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    _check(Engine.max_fps == 60, "opção desligada conserva FPS fora da janela")
    _check(Engine.get_physics_ticks_per_second() == 60, "limite não reduz a frequência da física")
    var graphics := [settings.resolution, settings.render_distance, settings.quality, settings.fov, settings.shader_quality]
    _check(panel._effect_switches.size() == settings.EFFECT_DEFAULTS.size(), "um controle por efeito")
    for profile in [0, 2, 1]:
        panel._apply_effect_preset(profile)
        var matches := true
        for prop: String in settings.EFFECT_DEFAULTS:
            var expected: bool = settings.EFFECT_DEFAULTS[prop] if profile == 1 else profile == 2
            matches = matches and settings.get(prop) == expected and panel._effect_switches[prop].button_pressed == expected
        _check(matches, "perfil de efeitos %d" % profile)
    panel._effect_switches.transparent_leaves.button_pressed = true
    panel._effect_switches.animate_hands.button_pressed = false
    settings.transparent_leaves = false
    settings.animate_hands = true
    settings.load_settings()
    _check(settings.transparent_leaves and not settings.animate_hands and settings.show_clouds, "preferências individuais persistem")
    _check(graphics == [settings.resolution, settings.render_distance, settings.quality, settings.fov, settings.shader_quality]
        and settings.fps_limit == 60 and not settings.limit_background_fps, "perfis não alteram vídeo, FOV ou limite de FPS")
    print("FPS %d/%d" % [count - failed, count])
    quit(int(failed > 0))
