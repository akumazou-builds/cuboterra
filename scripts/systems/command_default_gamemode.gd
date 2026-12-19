extends RefCounted
## Cuboterra's single-player scope: default for a new world started from this
## seed, not for the existing character or a LAN participant.

const Ids = preload("res://scripts/core/ids.gd")
const SAVE_KEY := "command_default_game_mode"
const USAGE := "Uso: /defaultgamemode <survival|creative>"
const NO_MODE := -1
const MAX_EXACT_SEED := 9_007_199_254_740_991


static func apply(game: Node, args: PackedStringArray) -> String:
    if game._lan_mode or game.hunger_games or game.spectator or not game.started or game._leaving or game.stats.dead \
            or game.world_id.begins_with(":"):
        return _tr("Comando indisponível. Use /help.")
    if args.size() != 2:
        return _tr(USAGE)
    var mode: int
    match args[1].to_lower():
        "survival": mode = Ids.MODE_SURVIVAL
        "creative": mode = Ids.MODE_CREATIVE
        _: return _tr(USAGE)
    game.meta[SAVE_KEY] = mode
    return _tr("Padrão para um mundo novo com a mesma semente: %s. Veja Informações nos mundos salvos.") % _tr(Ids.MODE_NAMES[mode])


static func for_seed_template(meta: Dictionary) -> int:
    var source: Variant = meta.get("mode")
    var mode: Variant = meta.get(SAVE_KEY)
    var seed: Variant = meta.get("seed")
    if not _valid_mode(source) or not _valid_mode(mode) or typeof(seed) not in [TYPE_INT, TYPE_FLOAT] \
            or not is_finite(float(seed)) or absf(float(seed)) > MAX_EXACT_SEED or floorf(float(seed)) != float(seed):
        return NO_MODE
    return int(mode)


static func _valid_mode(value: Variant) -> bool:
    return typeof(value) in [TYPE_INT, TYPE_FLOAT] and (value == Ids.MODE_SURVIVAL or value == Ids.MODE_CREATIVE)


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
