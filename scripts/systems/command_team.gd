extends RefCounted
## Local-world display groups. No membership for creatures, other people or
## LAN peers; no changes to collision rules, PvP, visibility or damage.

const Tellraw = preload("res://scripts/systems/command_tellraw.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const SAVE_KEY := "command_teams_v1"
const USAGE := "/team <add|list|remove|join|leave|modify> …"
const MAX_TEAMS := 12
const MAX_ID := 16
const MAX_DISPLAY := 30
const MAX_AFFIX := 16
const COLORS := {
    "black": "161616", "dark_blue": "0000aa", "dark_green": "00aa00", "dark_aqua": "00aaaa",
    "dark_red": "aa0000", "dark_purple": "aa00aa", "gold": "ffaa00", "gray": "aaaaaa",
    "dark_gray": "555555", "blue": "5555ff", "green": "55ff55", "aqua": "55ffff",
    "red": "ff5555", "light_purple": "ff55ff", "yellow": "ffff55", "white": "ffffff",
}


static func can_display(game: Node) -> bool:
    return is_instance_valid(game) and not game._lan_mode and not game.hunger_games and not game.solo_spectator


static func apply(game: Node, args: PackedStringArray, raw: String) -> String:
    if not can_display(game) or not game.started or game._leaving or game.player.spectator or game.stats.dead:
        return _tr("Comando indisponível. Use /help.")
    if args.size() < 2:
        return _usage()
    var verb := args[1]
    var state := read(game.meta)
    var teams: Dictionary = state.teams
    if verb == "list":
        if args.size() == 2:
            return _list(teams)
        if args.size() != 3:
            return _usage()
        var selected := args[2]
        if not teams.has(selected):
            return _tr("Equipe inexistente.")
        var represented: Dictionary = teams[selected]
        return _tr("Equipe %s (%s): %s") % [
            str(represented.name), selected, _tr("Você (@s)") if state.member == selected else _tr("sem membros")]
    if verb == "leave":
        if args.size() != 3 or args[2] != "@s":
            return _usage()
        if String(state.member).is_empty():
            return _tr("Você não está em uma equipe.")
        state.member = ""
        _persist(game, state)
        return _tr("Você saiu da equipe.")
    if args.size() < 3 or _id(args[2]).is_empty():
        return _usage()
    var id := args[2]
    if verb == "add":
        if teams.has(id):
            return _tr("Essa equipe já existe.")
        if teams.size() >= MAX_TEAMS:
            return _tr("Limite de %d equipes locais.") % MAX_TEAMS
        var name_value: Variant = id if args.size() == 3 else _read_text(tail(raw, 3), MAX_DISPLAY, false)
        if name_value == null:
            return _bad_text()
        teams[id] = {"name": name_value, "prefix": "", "suffix": "", "color": ""}
        _persist(game, state)
        return _tr("Equipe %s criada.") % id
    if verb not in ["remove", "join", "modify"]:
        return _usage()
    if not teams.has(id):
        return _tr("Equipe inexistente.")
    match verb:
        "remove":
            if args.size() != 3:
                return _usage()
            teams.erase(id)
            if state.member == id:
                state.member = ""
            _persist(game, state)
            return _tr("Equipe %s removida.") % id
        "join":
            if args.size() > 4 or (args.size() == 4 and args[3] != "@s"):
                return _usage()
            state.member = id
            _persist(game, state)
            return _tr("Você entrou na equipe %s.") % id
        "modify":
            if args.size() < 5:
                return _usage()
            var changed: Dictionary = teams[id]
            match args[3]:
                "color":
                    if args.size() != 5 or (args[4] != "reset" and not COLORS.has(args[4])):
                        return _tr("Use uma cor nomeada de equipe ou reset.")
                    changed.color = "" if args[4] == "reset" else args[4]
                "displayName", "prefix", "suffix":
                    var is_name := args[3] == "displayName"
                    var value: Variant = _read_text(tail(raw, 4), MAX_DISPLAY if is_name else MAX_AFFIX, not is_name)
                    if value == null:
                        return _bad_text()
                    changed["name" if is_name else args[3]] = value
                _:
                    return _usage()
            _persist(game, state)
            return _tr("Equipe %s atualizada.") % id
    return _usage()


static func _list(teams: Dictionary) -> String:
    if teams.is_empty():
        return _tr("Nenhuma equipe neste mundo.")
    var ids := teams.keys()
    ids.sort()
    var rows := PackedStringArray([_tr("Equipes locais:")])
    for id: String in ids:
        rows.append("%s · %s" % [id, teams[id].name])
    return "\n".join(rows)


static func _persist(game: Node, state: Dictionary) -> void:
    if state.teams.is_empty():
        game.meta.erase(SAVE_KEY)
    else:
        game.meta[SAVE_KEY] = state
    game.hud.refresh_command_team()


static func read(meta: Dictionary) -> Dictionary:
    var clean := {"teams": {}, "member": ""}
    var raw: Variant = meta.get(SAVE_KEY)
    if not raw is Dictionary or not raw.get("teams") is Dictionary or raw.teams.size() > MAX_TEAMS:
        return clean
    for candidate: Variant in raw.teams:
        if not candidate is String or _id(candidate).is_empty() or not raw.teams[candidate] is Dictionary:
            continue
        var row: Dictionary = raw.teams[candidate]
        var named: Variant = row.get("name")
        var prefix: Variant = row.get("prefix")
        var suffix: Variant = row.get("suffix")
        var color: Variant = row.get("color")
        if not _valid_text(named, MAX_DISPLAY, false):
            named = candidate
        if not _valid_text(prefix, MAX_AFFIX, true):
            prefix = ""
        if not _valid_text(suffix, MAX_AFFIX, true):
            suffix = ""
        if not color is String or not COLORS.has(color):
            color = ""
        clean.teams[candidate] = {"name": named, "prefix": prefix, "suffix": suffix, "color": color}
    var member: Variant = raw.get("member")
    if member is String and clean.teams.has(member):
        clean.member = member
    return clean


static func presence(game: Node) -> Dictionary:
    if not can_display(game):
        return {}
    var state := read(game.meta)
    if state.member.is_empty():
        return {}
    var info: Dictionary = state.teams[state.member]
    var color: Color = Color.html(COLORS[info.color]) if COLORS.has(info.color) else UI.TEXT
    return {"id": state.member, "name": info.name, "speaker": info.prefix + _tr("Você") + info.suffix, "color": color}


static func message(profile: Dictionary, body: String, before: String, after: String) -> Dictionary:
    return {"text": before + profile.speaker + after + body, "start": before.length(),
        "length": String(profile.speaker).length(), "color": profile.color}


static func tail(raw: String, skip: int) -> String:
    var i := 0
    for j in skip:
        while i < raw.length() and raw[i] in [" ", "\t"]:
            i += 1
        while i < raw.length() and raw[i] not in [" ", "\t"]:
            i += 1
    return raw.substr(i).strip_edges()


static func _id(raw: String) -> String:
    if raw.is_empty() or raw.length() > MAX_ID:
        return ""
    for c in raw:
        if c not in "abcdefghijklmnopqrstuvwxyz0123456789_-":
            return ""
    return raw


static func _read_text(raw: String, cap: int, empty_allowed: bool) -> Variant:
    if raw.is_empty() or raw.length() > Tellraw.MAX_LITERAL_INPUT:
        return null
    var value: Variant = Tellraw._component(raw) if raw[0] in ['"', "'", "{", "["] else raw
    return value if _valid_text(value, cap, empty_allowed) else null


static func _valid_text(value: Variant, cap: int, empty_allowed: bool) -> bool:
    if not value is String or value.length() > cap or (not empty_allowed and value.strip_edges().is_empty()):
        return false
    var lower: String = value.to_lower()
    if "://" in lower or "mailto:" in lower:
        return false
    for i in value.length():
        var cp: int = value.unicode_at(i)
        # Single-line identity, no control codes or hidden bidi formatting.
        if (cp < 32 or (cp >= 127 and cp <= 159) or (cp >= 0x200b and cp <= 0x200f)
                or (cp >= 0x2028 and cp <= 0x202e) or (cp >= 0x2066 and cp <= 0x2069) or cp == 0xfeff):
            return false
    return true


static func _bad_text() -> String:
    return _tr("Use texto literal de uma linha: nome até 30 caracteres, prefixo ou sufixo até 16.")


static func _usage() -> String:
    return _tr("Uso: %s") % USAGE


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
