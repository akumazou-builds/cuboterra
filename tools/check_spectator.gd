extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
var passes := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(test: bool, description: String) -> bool:
    print("PASS " if test else "FAIL ", description)
    passes += int(test)
    failures += int(not test)
    return test


func _ready_game() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.started


func _wait_world() -> bool:
    var deadline := Time.get_ticks_msec() + 30000
    while not _ready_game() and Time.get_ticks_msec() < deadline:
        await process_frame
    return _ready_game()


func _input_action(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    Input.parse_input_event(event)
    event = event.duplicate()
    event.pressed = false
    Input.parse_input_event(event)


func _mouse(button: MouseButton) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = button
    event.pressed = true
    Input.parse_input_event(event)
    event = event.duplicate()
    event.pressed = false
    Input.parse_input_event(event)


func _move(action: StringName, frames: int) -> void:
    Input.action_press(action)
    for _frame in frames:
        await physics_frame
    Input.action_release(action)
    await physics_frame


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    print("ESPECTADOR %d/%d" % [passes, passes + failures])
    quit(int(failures > 0))


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    var session := root.get_node("Game")
    var saves := root.get_node("SaveManager")
    var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
    root.add_child(menu)
    current_scene = menu
    menu._show_screen("create")
    var options: OptionButton = menu._mode_opt
    _check(options.item_count == 4 and options.get_item_text(3) == "Spectator" and options.get_item_id(3) == 3,
        "seletor real expõe o novo modo no ID 3")
    _check(Ids.MODE_SURVIVAL == 0 and Ids.MODE_CREATIVE == 1 and Ids.MODE_HG == 2, "preserva IDs antigos")
    options.select(3)
    menu._name_edit.text = "QA Espectador"
    menu._seed_random.button_pressed = false
    menu._seed_edit.text = "121126"
    menu._rd_slider.value = 2
    menu._on_create_confirm()
    if not _check(await _wait_world(), "cria mundo pelo menu e termina carregamento"):
        await _finish()
        return
    var game: Node = current_scene
    var player: Node = game.player
    _check(game.solo_spectator and player.spectator and player.flying and not game.stats.enabled and not game.creative,
        "já nasce voando, sem vida/fome e sem permissões de Criativo")
    _check(game.hud._mode_label.text == "Espectador" and not game.hud._hotbar[0].is_visible_in_tree()
        and not player._first_person_arm.visible and not player._left_arm.visible and not player._avatar.visible, "HUD e mãos de jogador ocultos")
    var start := Vector3i(player.global_position.floor())
    start.y = 110
    for offset in range(1, 5):
        for y in range(3):
            game.world.set_block(start.x, start.y + y, start.z - offset, Ids.COBBLE)
    player.teleport(Vector3(start) + Vector3(0.5, 0.04, 0.5))
    player.rotation.y = 0.0
    player.head.rotation.x = 0.0
    _check(game.world.get_block(start.x, start.y, start.z - 2) == Ids.COBBLE, "parede sólida de controle")
    var initial: Vector3 = player.global_position
    await _move("move_forward", 30)
    var within := Vector3i(player.global_position.floor())
    _check(game.world.get_block(within.x, within.y, within.z) == Ids.COBBLE, "voo passa pelo interior de um bloco sólido")
    await _move("move_forward", 48)
    _check(player.global_position.z < initial.z - 4.5, "W atravessa parede sólida de quatro blocos")
    var before_y: float = player.global_position.y
    await _move("jump", 18)
    _check(player.global_position.y > before_y + 1.0, "espaço sobe")
    before_y = player.global_position.y
    await _move("crouch", 20)
    _check(player.global_position.y < before_y - 1.0, "agachar desce")
    var health: float = game.stats.health
    player.take_damage(100.0, player.global_position + Vector3.RIGHT, 9.0)
    _check(game.stats.health == health and not game.stats.dead, "nenhum dano ou morte")
    var stack_before: Array = game.inventory.serialize()
    var ground: Vector3 = Vector3(start) + Vector3(0.5, 0.04, 0.5)
    player.teleport(ground)
    game.drops.spawn(ground + Vector3.UP * 0.9, Ids.COBBLE, 3, -1, Vector3.UP)
    var dropped: Node = game.drops.get_child(game.drops.get_child_count() - 1)
    dropped.age = 10.0
    dropped._physics_process(0.01)
    _input_action("interact")
    _input_action("drop_item")
    _input_action("camera_view")
    _mouse(MOUSE_BUTTON_LEFT)
    _mouse(MOUSE_BUTTON_RIGHT)
    _mouse(MOUSE_BUTTON_MIDDLE)
    await physics_frame
    await process_frame
    _check(not game.inv_ui.visible and player.camera_view == 0 and game.inventory.serialize() == stack_before
        and not dropped.is_queued_for_deletion(), "não abre mochila, não coleta e mantém câmera fantasma")
    _check(game.world.get_block(start.x, start.y, start.z - 1) == Ids.COBBLE
        and game.world.get_block(start.x, start.y, start.z) == Ids.AIR, "cliques não modificam parede nem colocam bloco")
    game.chat._command("dar %d 3" % Ids.COBBLE)
    game.chat._command("modo criativo")
    _check(game.inventory.serialize() == stack_before and game.solo_spectator and not game.creative, "comandos de intervenção bloqueados")
    var world_id: String = game.world_id
    var location: Vector3 = player.global_position
    _check(game.save_game() and int(saves.load_meta(world_id).get("mode", -1)) == Ids.MODE_SPECTATOR, "grava modo no mundo")
    session.return_to_menu()
    for _frame in 3:
        await process_frame
    if not _check(session.start_world(world_id) and await _wait_world(), "reabre o mundo salvo"):
        await _finish()
        return
    game = current_scene
    _check(game.solo_spectator and game.player.flying and not game.stats.enabled
        and game.player.global_position.distance_to(location) < 0.06, "reabre sem cair e restaura posição")
    await _finish()
