extends SceneTree
## Exercita as regras e a reabertura de um mundo temporário no motor.
const Ids = preload("res://scripts/core/ids.gd")
const Rules = preload("res://scripts/systems/command_game_rules.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _apply(game: Node, command: String) -> String:
    return game.chat._command(command)


func _world_ready(id: String) -> Node:
    if not root.get_node("Game").start_world(id):
        return null
    var timeout := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < timeout:
        if (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
                and current_scene.get("started") and current_scene.get("world_id") == id):
            return current_scene
        await process_frame
    return null


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var id: String = root.get_node("SaveManager").create_world("QA game rules", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    var game := await _world_ready(id)
    if game == null:
        quit(2)
        return
    game.set_gameplay(false)
    _check(not game.meta.has(Rules.SAVE_KEY) and game.sky.cycle_enabled and game.weather.cycle_enabled
        and game.stats.natural_regeneration_enabled, "mundo sem metadata nova preserva todos os ciclos e a cura")
    var malformed := {Rules.SAVE_KEY: {"advance_time": "false", "advance_weather": 0,
        "natural_health_regeneration": null, "unknown": false}}
    _check(Rules._rules(malformed) == Rules.DEFAULTS, "metadata inválida não desativa regras nem injeta chaves")
    _check("minecraft:advance_time" in _apply(game, "gamerule") and not "keep_inventory" in _apply(game, "gamerule"),
        "lista contém somente as regras implementadas")

    _check(_apply(game, "gamerule doDaylightCycle false") == "minecraft:advance_time = false", "alias antigo desativa o relógio")
    var old_time: float = game.sky.time_of_day
    game.sky.update_sky(3.0)
    _check(game.sky.time_of_day == old_time and _apply(game, "gamerule minecraft:advance_time") == "minecraft:advance_time = false",
        "tempo automático congelado, consulta tem ID canônico")
    game.chat._command("time set noon")
    game.sky.update_sky(3.0)
    _check(is_equal_approx(game.sky.time_of_day, 0.5), "time set muda a hora congelada e ela permanece nova")
    _apply(game, "gamerule minecraft:advance_time 0")
    _check(not game.sky.cycle_enabled, "valor não booleano não altera a regra")

    game.chat._command("weather rain")
    _check(_apply(game, "gamerule minecraft:advance_weather false") == "minecraft:advance_weather = false",
        "ID moderno desativa o clima")
    game.weather.climate.elapsed_days = 1.99999
    var period_before: int = game.weather.climate.period
    game.weather._process(0.1)
    _check(game.weather.climate.period == period_before and game.weather.kind == game.weather.Kind.RAIN,
        "clima congelado não avança previsão nem muda precipitação")
    game.chat._command("weather snow")
    # Faça a ramificação da mudança de região executar sem teletransportar o save.
    game.weather._region += Vector2i(1, 0)
    game.weather._process(0.1)
    _check(game.weather.kind == game.weather.Kind.SNOW and game.weather.save_state().frozen_kind == game.weather.Kind.SNOW,
        "weather ainda permite mudança manual e a mantém numa transição regional")

    _apply(game, "gamerule naturalRegeneration false")
    game.stats.health = 8.0
    game.stats.hunger = 20.0
    game.stats.tick(4.0, 2)
    game.stats.tick(4.0, 0)
    _check(game.stats.health == 8.0, "cura automática por fome e Pacífico é desativada")
    game.stats.give_effect("regeneration", 10.0)
    game.stats.tick(3.0, 2)
    _check(game.stats.health > 8.0, "efeito Regeneração ainda cura quando cura natural está desligada")
    game.stats.clear_effect()
    _apply(game, "gamerule minecraft:natural_health_regeneration true")
    game.stats.health = 8.0
    game.stats.hunger = 20.0
    game.stats.tick(3.0, 2)
    _check(game.stats.health == 9.0, "cura por alimentação funciona novamente")
    _apply(game, "gamerule naturalRegeneration false")

    game.solo_spectator = true
    _apply(game, "gamerule advance_time true")
    game.solo_spectator = false
    game.hunger_games = true
    _apply(game, "gamerule advance_time true")
    game.hunger_games = false
    game._lan_mode = true
    _apply(game, "gamerule advance_time true")
    game._lan_mode = false
    _check(not game.sky.cycle_enabled, "Espectador, Hunger Games e LAN não podem alterar as regras")

    var prompts := {"en": "World rules:", "es": "Reglas del mundo:", "zh_CN": "世界规则：", "pt_BR": "Regras do mundo:"}
    for locale: String in prompts:
        TranslationServer.set_locale(locale)
        _check(_apply(game, "gamerule").begins_with(prompts[locale]), "lista localizada em " + locale)

    _check(game.save_game(), "manifesto grava todas as regras e o clima congelado")
    root.get_node("Game").return_to_menu()
    await scene_changed
    game = await _world_ready(id)
    if game == null:
        printerr("Não foi possível reabrir mundo descartável.")
        quit(1)
        return
    game.set_gameplay(false)
    _check(not game.sky.cycle_enabled and not game.weather.cycle_enabled
        and not game.stats.natural_regeneration_enabled and game.weather.kind == game.weather.Kind.SNOW,
        "reabertura restaura os três valores reais e a precipitação")
    old_time = game.sky.time_of_day
    _apply(game, "gamerule doWeatherCycle true")
    game.weather.climate.elapsed_days = 1.99999
    period_before = game.weather.climate.period
    game.weather._process(0.1)
    _check(game.weather.climate.period > period_before and game.sky.time_of_day == old_time,
        "reativar clima não reativa relógio")
    _apply(game, "gamerule minecraft:advance_time true")
    _apply(game, "gamerule minecraft:advance_weather false")
    game.sky.update_sky(3.0)
    _check(game.sky.time_of_day != old_time and not game.weather.cycle_enabled,
        "reativar relógio não reativa clima")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("GAMERULE CHECKS ", checks - failures, "/", checks)
    quit(int(failures > 0))
