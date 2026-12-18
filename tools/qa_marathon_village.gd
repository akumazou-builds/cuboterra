extends SceneTree
## Jogador 3: vila natural e comandos reais no viewport, em perfil descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Village = preload("res://scripts/voxel/villages.gd")
const Work = preload("res://scripts/systems/village_work.gd")
const SEED := 1
var game
var passed := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> bool:
    print("PASS " if ok else "FAIL ", title)
    passed += int(ok)
    failures += int(not ok)
    return ok


func _wait(ready: Callable, seconds: float) -> bool:
    var until := Time.get_ticks_msec() + int(seconds * 1000)
    while not ready.call() and Time.get_ticks_msec() < until:
        await physics_frame
    return ready.call()


func _aim(at: Vector3) -> void:
    var offset: Vector3 = at - game.player.eye_position()
    game.player.rotation.y = atan2(-offset.x, -offset.z)
    game.player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())


func _mouse(button: MouseButton, point := Vector2(640, 360)) -> void:
    var event := InputEventMouseButton.new()
    event.position = point
    event.global_position = point
    event.button_index = button
    event.pressed = true
    root.push_input(event, true)
    event = event.duplicate()
    event.pressed = false
    root.push_input(event, true)
    await physics_frame
    await physics_frame


func _key(code: Key, press: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = press
    root.push_input(event, true)


func _room_approach(mark: Vector3i, height: float) -> Vector3:
    var origin := Vector3(mark) + Vector3(.5, height, .5)
    for dx in range(-3, 4):
        for dz in range(-3, 4):
            if dx == 0 and dz == 0:
                continue
            for dy in [0, 1, -1]:
                var pos := Vector3(mark + Vector3i(dx, dy, dz)) + Vector3(.5, .001, .5)
                if game.player.body.overlaps(game.world, pos) or not game.player.body.overlaps(game.world, pos - Vector3.UP * .03):
                    continue
                var eye: Vector3 = pos + Vector3.UP * game.player.EYE_STAND
                var direction := origin - eye
                if direction.length() > 4.6:
                    continue
                var hit: Dictionary = game.world.raycast(eye, direction, direction.length() + .10)
                if hit.get("pos", Vector3i.ZERO) == mark:
                    return pos
    return Vector3.INF


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var key: String = saves.create_world("QA maratona vila", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if not _check(manager.start_world(key) and await _wait(_ready_game, 25), "mundo Sobrevivência/Pacífico abre"):
        await _done()
        return
    game = current_scene
    var town = game.residents
    var world = game.world
    var village := Village.plan(world.generator, Vector2i.ZERO)
    var center: Vector3i = village.center
    print("VILA seed=", SEED, " centro=", center, " partida=", game.player.global_position)
    # Posicionamento inicial para a vila natural; dali em diante as interações
    # usam eventos físicos. Sem aceleração do relógio do motor.
    game.player.teleport(Vector3(center) + Vector3(.5, 3, .5))
    game.sky.time_of_day = .57
    if not _check(await _wait(func() -> bool: return town.people.has(1) and town.production.plots.has(1), 30), "vila e lavrador carregam na área ativa"):
        await _done()
        return
    var farm: Dictionary = town.production.plots[1]
    var worker: Node3D = town.people[1]
    var crop: Vector3i = farm.tasks[0][0]
    print("LAVOURA ", crop)
    _check(Work.has_irrigation(world, crop), "plantio natural tem fonte de água próxima")
    var grew: bool = await _wait(func() -> bool: return town.production.amount(worker, Ids.WHEAT) > 0, 28)
    _check(grew, "lavrador colhe no fluxo normal sem chamar a rotina de trabalho")
    var rooms: Array[Vector3i] = []
    for actor: Node3D in town.people.values():
        if not actor.room.is_empty():
            rooms.append(actor.room.head)
    var bed := Vector3i.ZERO
    var spot := Vector3.INF
    for candidate in rooms:
        spot = _room_approach(candidate, .33)
        if spot.is_finite():
            bed = candidate
            break
    if _check(spot.is_finite(), "cama natural acessível pela mira no quarto"):
        print("CAMA ", bed, " clique em ", spot)
        game.player.teleport(spot)
        _aim(Vector3(bed) + Vector3(.5, .33, .5))
        game.sky.time_of_day = .84
        await physics_frame
        await physics_frame
        await _mouse(MOUSE_BUTTON_RIGHT)
        _check(game.interaction.resting_head == bed, "clique direito deita no travesseiro da vila")
        _check(await _wait(func() -> bool: return not game.player.frozen, 4.0), "levanta da cama mantendo controles")
    var chosen := Vector3i.ZERO
    spot = Vector3.INF
    var positions: Array[Vector3i] = []
    for plot: Array in village.plots.values():
        var anchor: Vector3i = plot[0]
        for dx in range(-5, 6):
            for dz in range(-5, 6):
                for dy in range(0, 6):
                    var cell := anchor + Vector3i(dx, dy, dz)
                    if world.get_block(cell.x, cell.y, cell.z) == Ids.CHEST:
                        positions.append(cell)
    for cell: Vector3i in positions:
        spot = _room_approach(cell, .5)
        if spot.is_finite():
            chosen = cell
            break
    if _check(spot.is_finite(), "baú natural encontrado em casa da vila"):
        print("BAU ", chosen, " clique em ", spot)
        game.player.teleport(spot)
        _aim(Vector3(chosen) + Vector3(.5, .5, .5))
        await physics_frame
        await physics_frame
        await _mouse(MOUSE_BUTTON_RIGHT)
        var ui = game.inv_ui
        if _check(ui.visible and ui.mode == ui.MODE_CHEST, "abre baú por clique no jogo"):
            await process_frame
            var before: int = game.inventory.count_of(Ids.COBBLE)
            # Um item no cursor passa pelo slot real de armazenamento.
            game.inventory.add_item(Ids.COBBLE, 3)
            await process_frame
            var moved := false
            for node: Control in ui._views:
                if is_same(node.container, game.inventory.slots) and node.stack != null and node.stack.id == Ids.COBBLE:
                    await _mouse(MOUSE_BUTTON_LEFT, node.get_global_rect().get_center())
                    break
            if ui.cursor != null and ui.cursor.id == Ids.COBBLE:
                for view: Control in ui._extra_views:
                    await _mouse(MOUSE_BUTTON_LEFT, view.get_global_rect().get_center())
                    if ui.cursor == null:
                        moved = true
                        break
            _check(moved and game.inventory.count_of(Ids.COBBLE) == before, "movimenta três pedregulhos da mochila ao baú pela UI")
            _key(KEY_E, true)
            _key(KEY_E, false)
            await process_frame
            if ui.visible:
                ui.close()
            var saved: Array = game.get_chest_slots(chosen).duplicate_deep()
            var inventory_saved: Array = game.inventory.serialize()
            game._leave_to_menu()
            if _check(await _wait(func() -> bool: return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main_menu.tscn", 6), "fecha pela saída normal do jogo"):
                if not _check(manager.start_world(key) and await _wait(_ready_game, 25), "mesmo mundo reabre do disco"):
                    await _done()
                    return
                game = current_scene
                var restored: Array = game.get_chest_slots(chosen)
                var same := true
                for i in saved.size():
                    same = same and game.inventory.pack_slot(saved[i]) == game.inventory.pack_slot(restored[i])
                _check(same, "mesmo conteúdo do baú reaparece")
                _check(game.inventory.serialize() == inventory_saved, "mesmo conteúdo da mochila reaparece")
    await _done()


func _ready_game() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.started


func _done() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("VILA MARATONA ", passed, "/", passed + failures, " | relógio padrão, setup assistido, sem janela")
    quit(int(failures > 0))
