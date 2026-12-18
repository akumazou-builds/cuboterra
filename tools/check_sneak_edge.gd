extends SceneTree
## Plataforma isolada no mundo real. Usa eventos físicos, sem usar perfil real.
const Ids = preload("res://scripts/core/ids.gd")
var fails := 0
var pass_count := 0


func _initialize() -> void:
    _run.call_deferred()


func _key(code: Key, on: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = on
    Input.parse_input_event(event)
    Input.flush_buffered_events()


func _frames(n: int) -> void:
    for i in n:
        await physics_frame


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    fails += int(not ok)
    pass_count += int(ok)


func _run() -> void:
    var root_dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not (root_dir.begins_with("/tmp/") or root_dir.begins_with("/workspace/scratch/")) or not ProjectSettings.globalize_path("user://").begins_with(root_dir + "/"):
        quit(2)
        return
    var settings := root.get_node("Settings")
    var save := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = save.create_world("QA borda agachada", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if not session.start_world(id):
        quit(2)
        return
    await scene_changed
    var game: Node3D = current_scene
    while not bool(game.get("started")):
        await physics_frame
    settings.auto_jump = false
    var player: Node3D = game.player
    var w: Node3D = game.world
    var origin := Vector3(2.5, 107.001, -4.5)
    for x in range(0, 4):
        for z in range(-6, -2):
            w.set_block(x, 106, z, Ids.STONE)
    player.teleport(origin)
    player.rotation.y = -PI / 2.0
    await _frames(3)
    _key(KEY_SHIFT, true)
    _key(KEY_W, true)
    await _frames(95)
    _check(player.position.x > 4.05 and player.position.x < 4.305 and player.body.on_floor,
        "Shift+W deixa olhar para fora sem cair: %s" % player.position)
    _key(KEY_W, false)
    player.teleport(Vector3(4.28, 107.001, origin.z))
    await _frames(4)
    _check(player.body.on_floor,"a posição inicial da deriva ainda está apoiada")
    player.velocity.x = 1.45
    await _frames(18)
    _check(player.body.on_floor and player.position.x < 4.305,
        "soltar W junto à beirada protege da deriva se Shift continua pressionado")
    _key(KEY_W, true)
    _key(KEY_D, true)
    await _frames(58)
    _check(player.position.z > origin.z + 0.55 and player.body.on_floor and player.position.x < 4.305,
        "contorna a borda na diagonal, ainda apoiado")
    _key(KEY_D, false)
    _key(KEY_SHIFT, false)
    await _frames(30)
    _check(player.position.x > 4.45 and player.position.y < 106.9,
        "soltar Shift permite caminhar para fora da beirada")
    _key(KEY_W, false)
    settings.rebind("crouch", KEY_J)
    player.teleport(origin)
    await _frames(3)
    _key(KEY_J, true)
    _key(KEY_W, true)
    await _frames(95)
    _check(player.body.on_floor and player.position.x > 4.05 and player.position.x < 4.305,
        "a proteção usa a tecla de agachar remapeada")
    _key(KEY_J, false)
    _key(KEY_W, false)
    w.set_block(4, 106, -5, Ids.SLAB)
    w.set_block(4, 106, -4, Ids.SLAB)
    player.teleport(origin)
    await _frames(3)
    _key(KEY_J, true)
    _key(KEY_W, true)
    await _frames(116)
    _key(KEY_J, false)
    _key(KEY_W, false)
    _check(player.body.on_floor and player.position.x > 4.3 and absf(player.position.y - 106.5) < .08,
        "agachado ainda pode descer o meio degrau de uma laje")
    for x in range(-4, 15):
        w.set_block(x, 106, -5, Ids.STONE)
        w.set_block(x, 106, -4, Ids.STONE)
    player.teleport(origin)
    await _frames(3)
    _key(KEY_W, true)
    _key(KEY_CTRL, true)
    await _frames(22)
    _check(player.sprinting and player.velocity.x > 4.85,
        "Ctrl+W usa o ritmo de corrida")
    _key(KEY_W, false)
    _key(KEY_CTRL, false)
    _key(KEY_F5, true)
    await _frames(2)
    _key(KEY_F5, false)
    _check(player.camera_view == 1, "F5 alterna a câmera")
    _key(KEY_ESCAPE, true)
    await _frames(2)
    _key(KEY_ESCAPE, false)
    _check(game.pause_menu.visible and not player.input_enabled, "Esc abre a pausa e desativa o controle do mundo")
    _key(KEY_ESCAPE, true)
    await _frames(2)
    _key(KEY_ESCAPE, false)
    _check(not game.pause_menu.visible and player.input_enabled, "segundo Esc retoma o controle")
    root.get_node("Sfx").stop_playback()
    await create_timer(.2).timeout
    print("BORDA %d/%d" % [pass_count, pass_count + fails])
    quit(int(fails != 0))
