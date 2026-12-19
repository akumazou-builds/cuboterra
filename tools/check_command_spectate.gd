extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _press(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    root.push_input(event)
    var released := event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, text: String) -> void:
    _press("command_chat")
    if not game.chat.visible:
        _check(false, "atalho abre chat")
        return
    game.chat.input.text = text
    game.chat.input.text_submitted.emit(game.chat.input.text)
    print("CHAT ", game.chat._entries.back())


func _move(action: StringName, frames: int) -> void:
    Input.action_press(action)
    for _frame in frames:
        await physics_frame
    Input.action_release(action)
    await physics_frame


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA spectate", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var player: Node3D = game.player
    var start := Vector3i(player.position.floor())
    start.y = 110
    for x in range(-6, 14):
        for z in range(-6, 8):
            game.world.set_block(start.x + x, start.y - 1, start.z + z, Ids.STONE)
            for y in range(3):
                game.world.set_block(start.x + x, start.y + y, start.z + z, Ids.AIR)
    var anchor := Vector3(start) + Vector3(0.5, 0.001, 0.5)
    player.teleport(anchor)
    player.rotation.y = 0.0
    player.head.rotation.x = 0.0
    for frame in 4:
        await physics_frame
    anchor = player.position
    var inv: Array = game.inventory.serialize()
    var animal: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, anchor + Vector3.RIGHT * 3.0)
    var follow := "/spectate @e[type=horse,limit=1,sort=nearest]"
    _submit(game, follow)
    _check(not player.spectator and player.position.distance_to(anchor) < 0.1, "seguir não ativa espectador na sobrevivência")
    _submit(game, "/gamemode spectator @s")
    for y in range(3):
        game.world.set_block(start.x + 1, start.y + y, start.z, Ids.STONE)
    _submit(game, follow)
    _check(player.command_spectate_target == null, "parede impede selecionar alvo sem linha de visão")
    for y in range(3):
        game.world.set_block(start.x + 1, start.y + y, start.z, Ids.AIR)
    _submit(game, follow)
    for frame in 3:
        await physics_frame
    var follow_camera: Vector3 = player.camera.global_position
    var animal_start := animal.global_position
    _check(player.command_spectate_target == animal and follow_camera.distance_to(animal_start) < 5.0
        and player.mount == null and animal.rider == null and player.position.distance_to(anchor) < 0.1,
        "câmera real acompanha sem vínculo de montaria")
    _press("interact")
    _press("use")
    await _move("move_left", 10)
    _check(not game.inv_ui.visible and player.position.distance_to(anchor) < 0.1 and animal.rider == null,
        "controles não movem observador, não controlam alvo nem abrem inventário")
    follow_camera = player.camera.global_position
    animal_start = animal.global_position
    animal.hurt(1.0, animal_start + Vector3.LEFT * 2.0)
    for frame in 30:
        await physics_frame
    var animal_delta: Vector3 = animal.global_position - animal_start
    var camera_delta: Vector3 = player.camera.global_position - follow_camera
    _check(player.command_spectate_target == animal and animal_delta.length() > 0.35 and camera_delta.length() > 0.35
        and player.camera.global_position.distance_to(animal.global_position) < 5.0
        and player.position.distance_to(anchor) < 0.1,
        "câmera segue o deslocamento do cavalo real em fuga")
    animal.hurt(100.0, animal.global_position + Vector3.LEFT)
    for frame in 5:
        await physics_frame
    var detached: Vector3 = player.camera.global_position
    await _move("move_forward", 25)
    _check(player.spectator and player.command_spectate_target == null and player.camera.global_position.is_finite()
        and detached.distance_to(anchor) < 2.5 and player.camera.global_position.distance_to(detached) > 0.5, "morte do alvo solta câmera para voo livre")
    _check(not player.body.overlaps(game.world, player.position) and game.inventory.serialize() == inv,
        "desanexação mantém posição livre e inventário intacto")
    player.teleport(anchor)
    var second: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, anchor + Vector3.RIGHT * 3.0)
    second.set_physics_process(false)
    _submit(game, follow)
    _check(player.command_spectate_target == second, "novo cavalo pode ser seguido após a morte do primeiro")
    _submit(game, "/spectate")
    _check(player.command_spectate_target == null and player.position.distance_to(anchor) < 0.1,
        "comando sem alvo solta a câmera sem mover o observador")
    _submit(game, follow)
    second.body.pos = anchor + Vector3.RIGHT * 25.0
    second._sync_position()
    for frame in 5:
        await physics_frame
    _check(player.command_spectate_target == null and player.position.distance_to(anchor) < 0.1,
        "alvo sai do alcance e a câmera volta ao observador")
    _submit(game, "/gamemode survival @s")
    _check(not player.spectator and not player.flying and game.stats.enabled
        and player.position.distance_to(anchor) < 0.1, "retorno à sobrevivência usa âncora em vez do alvo")
    var dedicated: String = saves.create_world("QA spectate dedicado", 1557406479, Ids.MODE_SPECTATOR, 2, 3)
    if not manager.start_world(dedicated):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    player = game.player
    _submit(game, follow)
    _check(player.command_spectate_target == null and player.spectator and not game.command_spectator,
        "mundo Espectador dedicado não adquire vínculo de câmera temporário")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    quit(int(failures > 0))
