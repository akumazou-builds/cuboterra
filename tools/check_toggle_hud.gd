extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0

func _initialize() -> void:
    _run.call_deferred()

func _key(code: Key) -> void:
    var e := InputEventKey.new()
    e.physical_keycode = code
    e.pressed = true
    root.push_input(e, true)
    var release := e.duplicate() as InputEventKey
    release.pressed = false
    root.push_input(release, true)

func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)

func _run() -> void:
    var path := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not path.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(path + "/"):
        quit(2)
        return
    var settings := root.get_node("Settings")
    var old := ConfigFile.new()
    old.set_value("controls", "bindings", {"jump": KEY_F1})
    old.save("user://settings.cfg")
    settings.load_settings()
    settings.register_inputs()
    _check(InputMap.action_get_events("toggle_hud").is_empty()
        and (InputMap.action_get_events("jump")[0] as InputEventKey).physical_keycode == KEY_F1,
        "não toma F1 de um perfil já remapeado")
    settings.reset_bindings()
    var id: String = root.get_node("SaveManager").create_world("QA HUD", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene) or current_scene.get("started") != true) and Time.get_ticks_msec() < until:
        await process_frame
    if not is_instance_valid(current_scene) or current_scene.get("started") != true:
        quit(2)
        return
    var game: Node = current_scene
    _check(game.hud.visible and game.player._first_person_arm.visible, "HUD e braço visíveis inicialmente")
    _key(KEY_F1)
    _check(not game.hud.visible and not game.player._first_person_arm.visible and not game.player._left_arm.visible and game.player.input_enabled, "F1 oculta interface e braços sem parar o jogador")
    _key(KEY_F5)
    _key(KEY_F5)
    _key(KEY_F5)
    _check(game.player.camera_view == 0 and not game.player._first_person_arm.visible, "trocar câmera não restaura braço oculto")
    _key(KEY_F1)
    _check(game.hud.visible and game.player._first_person_arm.visible, "F1 restaura a interface e a mão")
    root.get_node("Sfx").stop_playback()
    print("HUD failures=", failures)
    quit(int(failures > 0))
