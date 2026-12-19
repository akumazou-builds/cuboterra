extends RefCounted
## Regras reais do mundo solo. As preferências permanecem no manifesto.

const SAVE_KEY := "command_game_rules"
const DEFAULTS := {
    "advance_time": true, "advance_weather": true, "natural_health_regeneration": true,
    "spawn_mobs": true, "spawn_monsters": true, "fall_damage": true, "immediate_respawn": false,
}
const LEGACY := {
    "dodaylightcycle": "advance_time", "doweathercycle": "advance_weather",
    "naturalregeneration": "natural_health_regeneration",
    "domobspawning": "spawn_mobs",
    "spawnmonsters": "spawn_monsters",
    "falldamage": "fall_damage", "doimmediaterespawn": "immediate_respawn",
}
const USAGE := "Uso: /gamerule <regra> [true|false]. Use /gamerule para ver as regras."


static func restore(game: Node) -> void:
    var rules := _rules(game.meta)
    game.sky.cycle_enabled = rules["advance_time"]
    game.stats.set_natural_regeneration(rules["natural_health_regeneration"])
    var weather_data: Variant = game.meta.get("weather", {})
    var frozen: Variant = weather_data.get("frozen_kind") if weather_data is Dictionary else null
    game.weather.set_cycle_enabled(rules["advance_weather"], frozen)
    game.mobs.set_natural_spawning(rules["spawn_mobs"], rules["spawn_monsters"])
    game.player.fall_damage_enabled = rules["fall_damage"]
    game.immediate_respawn_enabled = rules["immediate_respawn"]


static func apply(game: Node, args: PackedStringArray) -> String:
    if game._lan_mode or game.hunger_games or game.solo_spectator:
        return _tr("Regras do mundo só podem ser consultadas ou alteradas no Sobrevivência e Criativo solo.")
    var rules := _rules(game.meta)
    if args.size() == 1:
        var names := PackedStringArray()
        for id: String in DEFAULTS:
            names.append("minecraft:" + id)
        return _tr("Regras do mundo: %s.") % " · ".join(names)
    if args.size() > 3:
        return _tr(USAGE)
    var key := args[1].to_lower().trim_prefix("minecraft:")
    key = LEGACY.get(key, key)
    if not DEFAULTS.has(key):
        return _tr("Regra desconhecida. Use /gamerule para listar as regras disponíveis.")
    if args.size() == 3:
        if args[2] not in ["true", "false"]:
            return _tr(USAGE)
        var enabled := args[2] == "true"
        rules[key] = enabled
        game.meta[SAVE_KEY] = rules
        match key:
            "advance_time":
                game.sky.cycle_enabled = enabled
            "advance_weather":
                game.weather.set_cycle_enabled(enabled)
            "natural_health_regeneration":
                game.stats.set_natural_regeneration(enabled)
            "spawn_mobs", "spawn_monsters":
                game.mobs.set_natural_spawning(rules["spawn_mobs"], rules["spawn_monsters"])
            "fall_damage":
                game.player.fall_damage_enabled = enabled
            "immediate_respawn":
                game.immediate_respawn_enabled = enabled
    return _tr("minecraft:%s = %s") % [key, "true" if rules[key] else "false"]


static func _rules(meta: Dictionary) -> Dictionary:
    var data: Variant = meta.get(SAVE_KEY)
    var rules := DEFAULTS.duplicate()
    if data is Dictionary:
        for key: String in DEFAULTS:
            if data.get(key) is bool:
                rules[key] = data[key]
    return rules


static func _tr(message: String) -> String:
    return String(TranslationServer.translate(message))
