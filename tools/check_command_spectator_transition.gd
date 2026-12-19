extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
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
    var id: String = saves.create_world("QA spectator transition", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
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
    for x in range(-3, 4):
        for z in range(-10, 4):
            game.world.set_block(start.x + x, start.y - 1, start.z + z, Ids.STONE)
            for y in range(3):
                game.world.set_block(start.x + x, start.y + y, start.z + z, Ids.STONE if z >= -3 and z <= -1 else Ids.AIR)
    var anchor := Vector3(start) + Vector3(0.5, 0.001, 0.5)
    player.teleport(anchor + Vector3.UP * 4.0)
    _submit(game, "/gamemode spectator @s")
    _check(not player.spectator and not player.flying, "entrada sem piso firme é recusada")
    player.teleport(anchor)
    player.rotation.y = 0.0
    player.head.rotation.x = 0.0
    game.stats.health = 12.0
    game.stats.hunger = 14.0
    game.inventory.slots[0] = Stack.new(Ids.COBBLE, 9)
    game.inventory.slots[9] = Stack.new(Ids.ARMOR_FIRST, 1, 17, 2)
    game.stats.give_effect("speed", 100.0, 2)
    for frame in 4:
        await physics_frame
    anchor = player.position
    var inv: Array = game.inventory.serialize()
    var practice := Node3D.new()
    game.mobs.practice_actor = practice
    _submit(game, "/gamemode spectator @s")
    _check(not player.spectator, "ensaio de chefe ativo impede entrar em espectador")
    game.mobs.practice_actor = null
    practice.free()
    _submit(game, "/gamemode spectator @s")
    if not player.spectator:
        _check(false, "chat ativa espectador no mundo Sobrevivência")
        quit(1)
        return
    _check(player.flying and not game.creative and not game.stats.enabled, "chat ativa voo sem permissões criativas")
    _check(not game.hud._hotbar[0].is_visible_in_tree() and not player._first_person_arm.visible,
        "hotbar e mão ficam ocultas em espectador")
    await _move("move_forward", 54)
    _check(player.position.z < anchor.z - 3.8, "W atravessa parede sólida no modo temporário")
    var flight_pos: Vector3 = player.position
    game.drops.spawn(flight_pos + Vector3.UP * 0.9, Ids.COBBLE, 3, -1, Vector3.UP)
    var dropped: Node = game.drops.get_child(game.drops.get_child_count() - 1)
    dropped.age = 10.0
    dropped._physics_process(0.01)
    player.take_damage(100.0, player.position + Vector3.RIGHT, 9.0)
    _press("interact")
    _press("drop_item")
    _press("use")
    _press("attack")
    _submit(game, "/give @s %d 2" % Ids.COBBLE)
    await physics_frame
    _check(not game.inv_ui.visible and game.inventory.serialize() == inv and is_instance_valid(dropped)
        and not dropped.is_queued_for_deletion(), "não coleta, descarta, abre inventário nem aceita /give")
    _check(game.stats.health == 12.0 and game.stats.hunger == 14.0 and game.stats.effect_level("speed") == 2,
        "espectador não sofre dano e conserva vida, fome e efeito")
    game.world.set_block(start.x, start.y, start.z, Ids.STONE)
    _submit(game, "/gamemode survival @s")
    _check(player.spectator and player.position.distance_to(anchor) > 3.0,
        "âncora obstruída não solta jogador dentro de bloco")
    game.world.set_block(start.x, start.y, start.z, Ids.AIR)
    _submit(game, "/gamemode survival @s")
    _check(not player.spectator and not player.flying and not game.creative and game.stats.enabled
        and player.position.distance_to(anchor) < 0.1 and not player.body.overlaps(game.world, player.position),
        "saída retorna à âncora seca e livre, reativando sobrevivência")
    _check(game.inventory.serialize() == inv and game.stats.health == 12.0 and game.stats.hunger == 14.0
        and game.stats.effect_level("speed") == 2, "vida, fome, inventário e buff sobrevivem à transição")
    _check(game.hud._hotbar[0].is_visible_in_tree(), "hotbar reaparece ao voltar à sobrevivência")

    for frame in 4:
        await physics_frame
    _submit(game, "/gamemode spectator @s")
    await _move("move_forward", 54)
    _check(player.spectator and player.position.distance_to(anchor) > 3.0 and game.save_game(),
        "salva de uma posição diferente enquanto espectador")
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    player = game.player
    _check(not player.spectator and not player.flying and game.stats.enabled
        and player.position.distance_to(anchor) < 0.1, "ao reabrir, restaura Sobrevivência na âncora em vez da câmera")
    _check(game.inventory.serialize() == inv and game.stats.health == 12.0 and game.stats.hunger == 14.0
        and game.stats.effect_level("speed") == 2, "vida, fome, inventário e buff sobrevivem à reabertura")

    var dedicated_id: String = saves.create_world("QA spectator dedicado", 1557406479, Ids.MODE_SPECTATOR, 0, 3)
    if not manager.start_world(dedicated_id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _submit(game, "/gamemode survival @s")
    _check(game.player.spectator and game.solo_spectator and not game.stats.enabled,
        "mundo criado como espectador não pode virar sobrevivência pelo chat")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    quit(int(failures > 0))
