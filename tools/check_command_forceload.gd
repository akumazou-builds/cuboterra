extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _submit(game: Node, input: String) -> String:
    game.chat.open(input)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    var result: String = game.chat._entries.back()
    print("CHAT ", result)
    if game.chat.visible:
        game.chat.close()
    return result


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _wait_for_focus(world, key: Vector2i) -> bool:
    var until := Time.get_ticks_msec() + 10000
    while world._last_focus_chunk != key and Time.get_ticks_msec() < until:
        await process_frame
    return world._last_focus_chunk == key


func _block(key: Vector2i) -> Vector3i:
    return Vector3i(16 * key.x + 2, 108, 16 * key.y + 2)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA chunk pins", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var player = game.player
    var world = game.world
    var origin: Vector3 = player.global_position
    var center := Vector2i(floori(origin.x) >> 4, floori(origin.z) >> 4)
    var first := _block(center)
    var last := _block(center + Vector2i.ONE)
    var extra := _block(center + Vector2i.LEFT)
    var distant := _block(center + Vector2i(50, 0))
    _check("/forceload" in _submit(game, "/help forceload"), "ajuda mostra a sintaxe do subset")
    var jobs: int = world._pending_gen.size()
    _submit(game, "/forceload add %d %d" % [distant.x, distant.z])
    _check(world.chunk_pins().is_empty() and world._pending_gen.size() == jobs, "área não carregada não cria geração nem retenção")
    _submit(game, "/forceload add %d %d %d %d" % [first.x, first.z, last.x, last.z])
    _check(world.chunk_pins().size() == 4 and world.has_chunk_pin(center), "retém quatro chunks da seleção carregada")
    _submit(game, "/forceload add %d %d" % [extra.x, extra.z])
    _check(world.chunk_pins().size() == 4 and not world.has_chunk_pin(center + Vector2i.LEFT), "quinta retenção é rejeitada sem alterar seleção")
    var old_chunk_id: int = world.chunks[center].get_instance_id()
    _check(world.set_block(first.x, first.y, first.z, Ids.STONE), "edição real no chunk a reter")
    var player_away := Vector3(distant) + Vector3(.5, .02, .5)
    var away_chunk := Vector2i(distant.x >> 4, distant.z >> 4)
    player.teleport(player_away)
    _check(await _wait_for_focus(world, away_chunk), "streaming real mudou para posição distante")
    var cold = world._parked_chunk_data.get(center)
    _check(cold != null and not world.chunks.has(center) and not world.chunks.has(center + Vector2i.LEFT)
        and world.get_block(first.x, first.y, first.z) < 0, "chunk retido sai da janela ativa e não libera leitura/teleporte remoto; vizinho não retido expira")
    _check(cold != null and not cold.simulating and cold.root == null and not world.has_surface_uploaded(center)
        and not world.is_simulation_active(first.x, first.z) and world._parked_chunk_data.size() == 4
        and not world._mesh_queue.has(center) and not world._mesh_uploads.has(center),
        "retenção distante é apenas dados, sem malhas, simulação ou horizonte")
    cold = null
    var accounted: int = (world._ready_count + 4) * (Chunk.VOLUME + 4 * Chunk.SIZE * Chunk.SIZE) + world._pending_bytes
    _check(world.tracked_bytes() == accounted, "contabilidade inclui exatamente os quatro buffers de dados")
    _check("[%d, %d]" % [center.x, center.y] in _submit(game, "/forceload query %d %d" % [first.x, first.z]), "consulta informa o chunk distante por índice")
    var listed := _submit(game, "/forceload query")
    _check(listed.count("[") == 4, "lista de consulta mostra apenas as quatro retenções ativas")
    _submit(game, "/forceload remove %d %d" % [last.x, last.z])
    _check(world._parked_chunk_data.size() == 3 and not world.has_chunk_pin(center + Vector2i.ONE), "remover uma retenção libera imediatamente os dados frios")
    player.teleport(origin)
    _check(await _wait_for_focus(world, center), "streaming retorno sem gerar novamente o dado retido")
    _check(world.chunks.has(center) and world.chunks[center].get_instance_id() != old_chunk_id and not world.chunk_pin_parked(center)
        and not world._pending_gen.has(center) and world.get_block(first.x, first.y, first.z) == Ids.STONE, "dados editados voltam em nova instância sem enfileirar geração")
    _submit(game, "/forceload remove all")
    _check(world.chunk_pins().is_empty() and world._parked_chunk_data.is_empty(), "remove all libera todas as retenções")
    _submit(game, "/forceload add %d %d" % [first.x, first.z])
    _check(game.save_game() and world.has_chunk_pin(center), "save normal funciona com lease presente")
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(game.world.chunk_pins().is_empty() and game.world.get_block(first.x, first.y, first.z) == Ids.STONE, "reabrir preserva bloco salvo mas não força retenção nova")
    manager.return_to_menu()
    await scene_changed
    await process_frame
    print("FORCELOAD RESULT failures=", failures)
    quit(int(failures > 0))
