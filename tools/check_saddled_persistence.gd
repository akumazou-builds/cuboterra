extends SceneTree
## Movimenta a câmera/jogador pela grade real de chunks de um mundo descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const ORIGIN := Vector3(4.5, 104.001, -3.5)
const TRAIT := 9.625

var passed := 0
var failed := 0
var game: Node3D

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failed += int(not ok)
    return ok

func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started"))

func _wait(condition: Callable, milliseconds := 22000) -> bool:
    var end := Time.get_ticks_msec() + milliseconds
    while not condition.call() and Time.get_ticks_msec() < end:
        await process_frame
    return condition.call()

func _same_horse() -> Array:
    return game.mobs.animals.filter(func(actor): return is_instance_valid(actor) and actor.saddle and is_equal_approx(actor.run_speed, TRAIT))

func _saved_horse() -> Array:
    return game.mobs.saved_guardians().filter(func(state): return bool(state.get("saddle")) and is_equal_approx(float(state["speed"]), TRAIT))

func _same_cargo(horse: Node3D) -> bool:
    var stack = horse.cargo[0]
    return (stack != null and stack.id == Ids.ARMOR_FIRST and stack.durability == 17
        and stack.protection == 2 and horse.mane_variant == 2 and is_equal_approx(horse.jump_height, 3.75))

func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.12, true).timeout
    print("PERSISTÊNCIA DA SELA %d/%d" % [passed, passed + failed])
    quit(int(failed > 0))

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("QA cavalo persistente", 1557406479, Ids.MODE_CREATIVE, 0, 6)
    if not _check(session.start_world(id) and await _wait(_ready_world), "abre mundo de teste"):
        await _finish()
        return
    game = current_scene
    var p: Node3D = game.player
    var w: Node3D = game.world
    p.set_physics_process(false)
    p.teleport(ORIGIN + Vector3.LEFT * 1.7)
    for x in range(-4, 15):
        for z in range(-12, 8):
            w.set_block(x, 103, z, Ids.GRASS)
            w.set_block(x, 104, z, Ids.AIR)
            w.set_block(x, 105, z, Ids.AIR)
    var old: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, ORIGIN,
        {"speed":TRAIT,"jump":3.75,"coat":1,"mane":2,"markings":3})
    old.equip_saddle()
    old.cargo[0] = Stack.new(Ids.ARMOR_FIRST, 1, 17, 2)
    _check(old.start_ride(p), "selado permite montar")
    p.dismount()
    _check(old.rider == null and p.mount == null, "desmontagem libera o cavalo")
    var from: Vector3 = old.position
    seed(24709)
    _check(await _wait(func() -> bool:
        return is_instance_valid(old) and Vector2(old.position.x - from.x, old.position.z - from.z).length() > .55, 14500),
        "selado anda sozinho pelo pasto depois de desmontar")
    var pasture_position: Vector3 = old.position
    p.teleport(Vector3(83.5, 104.001, -3.5))
    await process_frame
    await process_frame
    game.mobs._update_animals()
    _check(pasture_position.distance_to(p.position) > 68.0
        and w.is_simulation_active(floori(pasture_position.x), floori(pasture_position.z))
        and _same_horse().size() == 1,
        "acima de 68 blocos, cavalo não é apagado de chunk ativo")
    p.teleport(Vector3(267.5, 105.001, .5))
    if not _check(await _wait(func() -> bool: return _same_horse().is_empty() and _saved_horse().size() == 1),
            "chunk saiu: nenhum cavalo ativo, só um registro persistente"):
        await _finish()
        return
    var record: Dictionary = _saved_horse()[0]
    var parked := Vector3(float(record.x),float(record.y),float(record.z))
    p.teleport(parked + Vector3.RIGHT * 75.0)
    _check(await _wait(func() -> bool: return _same_horse().size() == 1, 8500),
        "sinal de ativação acima de 48 blocos restaura um único cavalo")
    p.teleport(parked + Vector3.LEFT * 3.0)
    if not _check(await _wait(func() -> bool: return _same_horse().size() == 1), "aproximação ainda encontra um único cavalo"):
        await _finish()
        return
    old = _same_horse()[0]
    _check(old.position.distance_to(parked) < .1 and _same_cargo(old) and _saved_horse().size() == 1,
        "sem duplicação: posição e carga preservadas")
    p.teleport(Vector3(267.5, 105.001, .5))
    _check(await _wait(func() -> bool: return _same_horse().is_empty() and _saved_horse().size() == 1), "segundo descarregamento estaciona o cavalo")
    game.save_game()
    session.start_world(id)
    await scene_changed
    if not _check(await _wait(_ready_world), "reabre o save longe do cavalo"):
        await _finish()
        return
    game = current_scene
    game.player.set_physics_process(false)
    _check(_same_horse().is_empty() and _saved_horse().size() == 1, "save longe restaura só a ficha")
    game.player.teleport(parked + Vector3.LEFT * 3.0)
    _check(await _wait(func() -> bool: return _same_horse().size() == 1), "aproximação após reabrir reativa um único cavalo")
    if not _same_horse().is_empty():
        _check(_same_cargo(_same_horse()[0]) and _saved_horse().size() == 1, "após recarregar, sela, atributos e carga seguem intactos")
    await _finish()
