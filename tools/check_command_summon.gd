extends SceneTree
## Exercita /summon através do chat com os atores, colisões e save reais.
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var save_name: String = root.get_node("SaveManager").create_world("QA summon", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if not root.get_node("Game").start_world(save_name):
        quit(2)
        return
    var deadline := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < deadline:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            break
        await process_frame
    if not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://scenes/game_world.tscn" or not current_scene.get("started"):
        quit(2)
        return
    var game := current_scene
    game.set_gameplay(false)
    var p: Vector3 = game.player.global_position
    var x := floori(p.x)
    var z := floori(p.z)
    var y := 95
    for dx in range(-10, 11):
        for dz in range(-10, 11):
            game.world.set_block(x + dx, y - 2, z + dz, Ids.STONE)
            game.world.set_block(x + dx, y - 1, z + dz, Ids.STONE)
            for dy in range(4):
                game.world.set_block(x + dx, y + dy, z + dz, Ids.AIR)
    game.player.teleport(Vector3(x + .5, y + .01, z + .5))
    game.mobs.clear_all()  # clears hostiles only
    # Natural fauna can already exist once loading ends. Use a deterministic
    # fixture and avoid counting incidental births/movements as command actions.
    for animal: Node in game.mobs.animals:
        if is_instance_valid(animal):
            animal.queue_free()
    game.mobs.animals.clear()
    var message := _summon(game, "summon minecraft:cow ~2 ~ ~")
    var at: Vector3 = game.player.global_position + Vector3(2, 0, 0)
    _check(game.mobs.animals.size() == 1 and game.mobs.animals[0].kind == game.mobs.Animal.Kind.COW
        and game.mobs.animals[0].persistent and game.mobs.animals[0].global_position.is_equal_approx(at), "vaca real, coordenada relativa exata e persistência")
    _check(message.contains("Cow"), "nome de invocação no idioma padrão")
    _summon(game, "summon cuboterra:squirrel")
    _check(game.mobs.animals.size() == 2 and game.mobs.animals[1].kind == game.mobs.Animal.Kind.SQUIRREL
        and game.mobs.animals[1].homeless, "comando sem coordenadas escolhe espaço próximo; esquilo não cria toca fictícia")
    _summon(game, "summon minecraft:zombie ~-3 ~ ~")
    _check(game.mobs.mobs.size() == 1 and not game.mobs.mobs[0].skeleton, "zumbi real usa o spawn de superfície")
    _summon(game, "summon skeleton ~-5 ~ ~")
    _check(game.mobs.mobs.size() == 2 and game.mobs.mobs[1].skeleton, "esqueleto real usa o spawn de superfície")
    game.world.set_block(x + 5, y, z, Ids.WATER)
    for command in [
        "summon sheep ~2 ~ ~", "summon sheep ~ ~ ~", "summon sheep ~4 ~-1 ~",
        "summon sheep ~5 ~ ~", "summon sheep 999999 95 999999", "summon sheep ~99 ~ ~",
        "summon sheep ~4x ~ ~", "summon sheep ~0 ~99999999 ~", "summon sheep {Health:100}",
        "summon minecraft:creeper ~4 ~ ~", "summon minecraft:sheep ~4 ~ ~ {}",
    ]:
        _summon(game, command)
        _check(game.mobs.animals.size() == 2 and game.mobs.mobs.size() == 2, "sem mutação: " + command)
    _check(game.save_game(), "salva mundo de teste com as criaturas")
    var persistent: Array = root.get_node("SaveManager").load_entities(save_name).values().filter(func(m): return int(m.get("type", 0)) == 5)
    _check(persistent.any(func(m): return m.kind == game.mobs.Animal.Kind.COW and bool(m.persistent))
        and persistent.any(func(m): return m.kind == game.mobs.Animal.Kind.SQUIRREL and bool(m.homeless)), "estado persistente não depende de tags de comando")
    game.solo_spectator = true
    _summon(game, "summon sheep ~4 ~ ~")
    game.solo_spectator = false
    game._lan_mode = true
    _summon(game, "summon sheep ~4 ~ ~")
    game._lan_mode = false
    _check(game.mobs.animals.size() == 2, "LAN e espectador não ganham permissão")
    var index := 0
    var types := ["sheep", "ox", "horse", "pony", "rabbit", "deer", "bee", "snow_guardian"]
    var kinds: Array[int] = [
        game.mobs.Animal.Kind.SHEEP, game.mobs.Animal.Kind.OX, game.mobs.Animal.Kind.HORSE,
        game.mobs.Animal.Kind.PONY, game.mobs.Animal.Kind.RABBIT, game.mobs.Animal.Kind.DEER,
        game.mobs.Animal.Kind.BEE, game.mobs.Animal.Kind.SNOW_GUARDIAN,
    ]
    for entity: String in types:
        var side := 7 if index < 4 else -7
        var offset := (index % 4) * 3 - 5
        var count: int = game.mobs.animals.size()
        _summon(game, "summon %s ~%d ~ ~%d" % [entity, offset, side])
        _check(game.mobs.animals.size() == count + 1 and game.mobs.animals.back().kind == kinds[index],
            "lista permitida instancia espécie real: " + entity)
        index += 1
    var hostile_limit: int = game.mobs.MAX_MOBS
    for i in range(hostile_limit - game.mobs.mobs.size()):
        _summon(game, "summon zombie ~%d ~ ~3" % [i * 3 - 8])
    _check(game.mobs.mobs.size() == hostile_limit, "criaturas hostis alcançam a cota estipulada sem exceder")
    _summon(game, "summon zombie ~8 ~ ~3")
    _check(game.mobs.mobs.size() == hostile_limit, "invocação adicional de criatura hostil recusada")
    var saved_baseline: int = game.mobs.saved_guardians().size()
    for i in range(32 - saved_baseline):
        game.mobs.restore_guardian({"kind": game.mobs.Animal.Kind.COW, "x": 5000 + i, "y": 40, "z": 5000, "hp": 10, "persistent": true})
    var animals_before: int = game.mobs.animals.size()
    _summon(game, "summon sheep ~8 ~ ~4")
    _check(game.mobs.saved_guardians().size() == 32 and game.mobs.animals.size() == animals_before,
        "cota de persistência conta animais estacionados longe")
    root.get_node("Sfx").stop_playback()
    await create_timer(.2).timeout
    print("SUMMON COMMAND: %d/%d" % [checks - failures, checks])
    quit(int(failures > 0))


func _summon(game, text: String) -> String:
    return game.chat._command(text)
