extends RefCounted
## Trusted built-in data pack. No player-supplied paths or command source.
const PACK_ID := "cuboterra:routines"
const SAVE_KEY := "command_builtin_routines_enabled_v1"
const USAGE := "/datapack list [enabled|available] · /datapack <enable|disable> cuboterra:routines"
const DISABLED := "O pacote cuboterra:routines está desativado. Use /datapack enable cuboterra:routines."
const FUNCTIONS := {
    "cuboterra:camp_dawn": ["$local_dawn", "weather clear", "title @s actionbar $camp_ready"],
    "cuboterra:survey": ["pos", "locate structure village", "seed"],
    "cuboterra:gear_check": ["data get entity @s", "xp query @s points", "xp query @s levels"],
    "cuboterra:surface_delta": ["$sample_surface_delta", "$if_unavailable return fail", "return $surface_delta"],
    "cuboterra:clock_ticks": ["return run time query daytime"],
    "cuboterra:camp_clock": ["function cuboterra:camp_dawn", "return run function cuboterra:clock_ticks"],
}


static func routines_enabled(meta: Dictionary) -> bool:
    var state: Variant = meta.get(SAVE_KEY)
    # Older worlds and unsupported metadata retain the original behavior.
    return state if state is bool else true


static func apply(game: Node, args: PackedStringArray) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games or game.spectator or game.stats.dead:
        return _text("Comando indisponível. Use /help.")
    var enabled := routines_enabled(game.meta)
    if args.size() in [2, 3] and args[1] == "list":
        var scope := args[2] if args.size() == 3 else ""
        if scope not in ["", "enabled", "available"]:
            return _text("Uso: %s") % USAGE
        var enabled_row := _text("Pacotes ativos: %s.") % (PACK_ID if enabled else _text("Nenhum"))
        var available_row := _text("Pacotes disponíveis para ativar: %s.") % (PACK_ID if not enabled else _text("Nenhum"))
        if scope == "enabled":
            return enabled_row
        if scope == "available":
            return available_row
        return enabled_row + "\n" + available_row
    if args.size() != 3 or args[1] not in ["enable", "disable"]:
        return _text("Uso: %s") % USAGE
    if args[2] != PACK_ID:
        return _text("Pacote de dados desconhecido. Use /datapack list.")
    var activating := args[1] == "enable"
    if activating == enabled:
        return _text("O pacote %s já está ativo.") % PACK_ID if enabled else _text("O pacote %s já está desativado.") % PACK_ID
    if not activating and game._command_schedule != null and game._command_schedule.has_pending():
        return _text("Há rotinas agendadas. Use /schedule clear <id> antes de desativar o pacote.")
    game.meta[SAVE_KEY] = activating
    return _text("Pacote %s ativado.") % PACK_ID if activating else _text("Pacote %s desativado.") % PACK_ID


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
