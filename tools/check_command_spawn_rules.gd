extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _press(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    root.push_input(event)
    var released := event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, text: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    if not game.chat.visible:
        _check(false, "atalho abre chat")
        return ""
    game.chat.input.text = text
    game.chat.input.text_submitted.emit(game.chat.input.text)
    return game.chat._entries.back()


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _summon_nearby_hostile(game: Node) -> String:
    var p: Vector3 = game.player.global_position
    var result := ""
    for dx in range(6, 13):
        for dz in range(-7, 8):
            var x := floori(p.x) + dx
            var z := floori(p.z) + dz
            var y: int = game.world.hostile_spawn_y(x, z)
            if y < 1 or not game.world.is_simulation_active(x, z):
                continue
            result = _submit(game, "/summon zombie %d %d %d" % [x, y, z])
            if "Summoned" in result:
                return result
    return result


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA spawn rules", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var mobs: Node = game.mobs
    _check("minecraft:spawn_mobs" in _submit(game, "/gamerule"), "lista mostra regra Java")
    _check(mobs.natural_spawning and mobs.natural_monsters and not mobs._spawn_timer.is_stopped(), "mundo antigo ou sem regras inicia com spawns")
    _submit(game, "/gamerule minecraft:spawn_monsters false")
    _check(mobs.natural_spawning and not mobs.natural_monsters and mobs._spawn_timer.is_stopped(), "só monstros naturais foram desligados")
    _submit(game, "/gamerule spawn_monsters true")
    _check(mobs.natural_monsters and not mobs._spawn_timer.is_stopped(), "habilitar rearma temporizador nativo")
    _submit(game, "/gamerule doMobSpawning false")
    _check(not mobs.natural_spawning and mobs.natural_monsters and mobs._spawn_timer.is_stopped(), "alias antigo desliga spawns naturais e mantém sub-regra")
    var horse_result := _submit(game, "/summon horse")
    var zombie_result := _summon_nearby_hostile(game)
    var animal_count: int = mobs.animals.size()
    var mob_count: int = mobs.mobs.size()
    _check(animal_count >= 1 and mob_count >= 1, "invocação explícita continua funcionando: %s / %s" % [horse_result, zombie_result])
    _submit(game, "/time set midnight")
    for i in range(12):
        mobs._refresh_population()
        mobs._spawn_tick()
    _check(mobs.animals.size() == animal_count and mobs.mobs.size() == mob_count
        and mobs._spawn_timer.is_stopped(), "regras preservam criaturas ativas e bloqueiam geração ambiente")
    var p: Vector3 = game.player.global_position
    _check(not mobs.try_lake_monster(p, 30000.0) and not mobs.spawn_snow_guardian(p), "exceções naturais também respeitam spawn_mobs")
    _submit(game, "/gamerule spawn_monsters false")
    _submit(game, "/gamerule spawn_mobs true")
    _check(mobs.natural_spawning and not mobs.natural_monsters and not mobs._population_timer.is_stopped()
        and mobs._spawn_timer.is_stopped(), "fauna volta sem liberar monstros")
    _submit(game, "/gamerule spawn_mobs false")
    _check(game.save_game(), "salvamento do modo solo conserva preferências")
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
    mobs = game.mobs
    _check(not mobs.natural_spawning and not mobs.natural_monsters and mobs._spawn_timer.is_stopped(),
        "novo carregamento aplica as duas regras antes dos spawns")
    _check("false" in _submit(game, "/gamerule spawn_monsters")
        and "false" in _submit(game, "/gamerule spawn_mobs"), "consultas após reabertura refletem o valor salvo")
    _submit(game, "/gamerule spawn_mobs true")
    _submit(game, "/gamerule spawn_monsters true")
    _check(mobs.natural_spawning and mobs.natural_monsters and not mobs._spawn_timer.is_stopped(), "regras podem ser desfeitas no mundo reaberto")
    quit(int(failures != 0))
