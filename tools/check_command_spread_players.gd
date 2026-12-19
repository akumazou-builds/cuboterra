extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _expect(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _submit(game: Node, text: String) -> void:
    game.chat.open(text)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    print("CHAT ", game.chat._entries.back())


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA spread", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < until and (not is_instance_valid(current_scene) or not current_scene.get("started")):
        await process_frame
    var game := current_scene
    if game == null or not game.get("started"):
        quit(2)
        return
    var world = game.world
    var player = game.player
    var base := Vector3i(player.global_position.floor())
    base.y = 107
    var origin := Vector3(base) + Vector3(.5, .02, .5)
    var target := base + Vector3i(4, 0, 0)
    var safe := target + Vector3i.LEFT
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            var cell := target + Vector3i(dx, 0, dz)
            world.set_block(cell.x, cell.y - 1, cell.z, Ids.STONE)
            if cell != safe:
                world.set_block(cell.x, cell.y, cell.z, Ids.WATER)
    world.set_block(base.x, base.y - 1, base.z, Ids.STONE)
    player.teleport(origin)
    var expected := Vector3(safe) + Vector3(.5, .02, .5)
    var command := "/spreadplayers ~4 ~ 1 1 false @s"
    _submit(game, "/help spreadplayers")
    _expect("spreadplayers" in game.chat._entries.back(), "registrado na ajuda do chat")
    _submit(game, command)
    _expect(player.global_position.is_equal_approx(expected), "posição relativa chega na única coluna seca")
    player.teleport(origin)
    world.set_block(safe.x, safe.y, safe.z, Ids.WATER)
    _submit(game, command)
    _expect(player.global_position.is_equal_approx(origin), "raio alagado não move jogador")
    world.set_block(safe.x, safe.y, safe.z, Ids.AIR)
    _submit(game, "/spreadplayers ~4 ~ 1 1 true @s")
    _expect(player.global_position.is_equal_approx(origin), "times não suportados não movem jogador")
    _submit(game, "/spreadplayers ~4 ~ 1 33 false @s")
    _expect(player.global_position.is_equal_approx(origin), "raio acima do limite não move jogador")
    _submit(game, "/spreadplayers ~38000 ~ 1 32 false @s")
    _expect(player.global_position.is_equal_approx(origin) and not world.is_simulation_active(base.x + 38000, base.z), "área fora da simulação não é carregada")
    game.command_world_border_set_center(Vector2(origin.x, origin.z))
    game.command_world_border_set_diameter(2.0)
    _submit(game, command)
    _expect(player.global_position.is_equal_approx(origin), "destino fora da fronteira não move jogador")
    game.command_world_border_set_diameter(32.0)
    _submit(game, command)
    _expect(player.global_position.is_equal_approx(expected), "destino dentro da fronteira permitido")
    player.teleport(origin)
    var horse: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, expected)
    horse.set_physics_process(false)
    _submit(game, command)
    _expect(player.global_position.is_equal_approx(origin), "coluna ocupada por criatura não é usada")
    horse.queue_free()
    await process_frame
    player.teleport(origin)
    _submit(game, "/spreadplayers NaN ~ 1 1 false @s")
    _expect(player.global_position.is_equal_approx(origin), "coordenada não finita é rejeitada")
    _submit(game, "/spreadplayers ~4 ~ -1 1 false @s")
    _expect(player.global_position.is_equal_approx(origin), "separação negativa é rejeitada")
    print("SPREAD RESULTS failures=", failures)
    quit(int(failures > 0))
