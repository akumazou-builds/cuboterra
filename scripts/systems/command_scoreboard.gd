extends RefCounted
## Local-world scoreboard. No polling; writes metadata and refreshes only on changes.
const SAVE_KEY := "command_scoreboard_v1"
const SELF := "@s"
const MAX_OBJECTIVES := 32
const MAX_HOLDERS := 64
const MAX_ROWS := 12
const MAX_LIST_ROWS := 64
const I32_MIN := -2147483648
const I32_MAX := 2147483647

var _meta: Dictionary
var _objectives: Dictionary = {}
var _sidebar := ""
var _panel: PanelContainer
var _label: Label


func setup(meta: Dictionary, hud: Control) -> void:
    _meta = meta
    var raw: Variant = meta.get(SAVE_KEY)
    if not raw is Dictionary or not raw.get("objectives") is Dictionary:
        return
    for id: Variant in raw.objectives:
        if _objectives.size() >= MAX_OBJECTIVES:
            break
        if not id is String or not _valid_name(id, 16):
            continue
        var item: Variant = raw.objectives[id]
        if not item is Dictionary or item.get("criteria") not in ["dummy", "trigger"]:
            continue
        var title: Variant = item.get("title", id)
        var objective := _objective(item.criteria, _clean_title(title) if title is String else id)
        var holders: Variant = item.get("scores")
        var enabled: Variant = item.get("enabled")
        if holders is Dictionary:
            for name: Variant in holders:
                if objective.scores.size() >= MAX_HOLDERS:
                    break
                if not name is String or not _valid_holder(name):
                    continue
                var value: Variant = holders[name]
                if ((value is int or value is float) and is_finite(float(value))
                        and value >= I32_MIN and value <= I32_MAX and floorf(float(value)) == float(value)):
                    objective.scores[name] = int(value)
                    if item.criteria == "trigger" and enabled is Dictionary and enabled.get(name) == true:
                        objective.enabled[name] = true
        _objectives[id] = objective
    var saved_slot: Variant = raw.get("sidebar")
    if saved_slot is String and _objectives.has(saved_slot):
        _sidebar = saved_slot
        _refresh(hud)
    _meta[SAVE_KEY] = {"objectives": _objectives, "sidebar": _sidebar}


func _objective(criteria: String, title: String) -> Dictionary:
    return {"criteria": criteria, "title": title, "scores": {}, "enabled": {}}


static func _valid_name(name: String, size: int) -> bool:
    if name.is_empty() or name.length() > size:
        return false
    for character in name:
        if not character in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.+#":
            return false
    return true


static func _valid_holder(name: String) -> bool:
    return name == SELF or _valid_name(name, 40)


static func _valid_score(text: String) -> bool:
    return text.length() <= 11 and text.is_valid_int() and int(text) >= I32_MIN and int(text) <= I32_MAX


static func _clean_title(title: String) -> String:
    return title.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(64)


static func _wrap_score(value: int) -> int:
    return posmod(value - I32_MIN, 4294967296) + I32_MIN


func _commit(hud: Control, result: String) -> String:
    _meta[SAVE_KEY] = {"objectives": _objectives, "sidebar": _sidebar}
    _refresh(hud)
    return result


func _refresh(hud: Control) -> void:
    if _sidebar.is_empty():
        if is_instance_valid(_panel):
            _panel.hide()
        return
    if not is_instance_valid(_panel):
        _panel = PanelContainer.new()
        _panel.name = "CommandScoreboard"
        _panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
        hud.add_child(_panel)
        _panel.anchor_left = 1.0
        _panel.anchor_right = 1.0
        _panel.anchor_top = 0.27
        _panel.anchor_bottom = 0.27
        _panel.offset_left = -260
        _panel.offset_right = -14
        _panel.add_theme_stylebox_override("panel", preload("res://scripts/ui/ui_theme.gd").box(
            Color(0.056, 0.083, 0.078, 0.94), Color("#65776d"), 1, 10))
        _label = Label.new()
        _label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
        _label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        _label.add_theme_font_size_override("font_size", 15)
        _panel.add_child(_label)
    var objective: Dictionary = _objectives[_sidebar]
    var holders: Dictionary = objective.scores
    var names := holders.keys().filter(func(name: String) -> bool: return not name.begins_with("#"))
    names.sort_custom(func(a: String, b: String) -> bool: return holders[a] > holders[b] if holders[a] != holders[b] else a < b)
    var lines := PackedStringArray([objective.title])
    for i in range(mini(MAX_ROWS, names.size())):
        lines.append("%s   %d" % [names[i], holders[names[i]]])
    _label.text = "\n".join(lines)
    _panel.show()


func command(args: PackedStringArray, hud: Control, usage: String) -> String:
    if args.size() < 3:
        return usage
    if args[1] == "objectives":
        return _objective_command(args, hud, usage)
    if args[1] == "players":
        return _holder_command(args, hud, usage)
    return usage


func _objective_command(args: PackedStringArray, hud: Control, usage: String) -> String:
    if args[2] == "list" and args.size() == 3:
        if _objectives.is_empty():
            return tr("Nenhum objetivo no placar.")
        return tr("Objetivos: %s.") % ", ".join(_objectives.keys())
    if args.size() < 4:
        return usage
    var id := args[3]
    match args[2]:
        "add":
            if args.size() < 5 or not _valid_name(id, 16) or args[4] not in ["dummy", "trigger"]:
                return usage
            if _objectives.has(id):
                return tr("Objetivo já existe: %s.") % id
            if _objectives.size() >= MAX_OBJECTIVES:
                return tr("Limite do placar atingido.")
            var title := _clean_title(" ".join(args.slice(5))) if args.size() > 5 else id
            _objectives[id] = _objective(args[4], title)
        "remove":
            if args.size() != 4:
                return usage
            if not _objectives.erase(id):
                return tr("Objetivo não encontrado: %s.") % id
            if _sidebar == id:
                _sidebar = ""
        "setdisplay":
            if id != "sidebar" or args.size() not in [4, 5]:
                return usage
            if args.size() == 5 and not _objectives.has(args[4]):
                return tr("Objetivo não encontrado: %s.") % args[4]
            _sidebar = args[4] if args.size() == 5 else ""
            return _commit(hud, tr("Exibição do placar atualizada."))
        "modify":
            if args.size() < 6 or args[4] != "displayname":
                return usage
            if not _objectives.has(id):
                return tr("Objetivo não encontrado: %s.") % id
            _objectives[id].title = _clean_title(" ".join(args.slice(5)))
        _:
            return usage
    return _commit(hud, tr("Objetivo atualizado: %s.") % id)


func _holder_command(args: PackedStringArray, hud: Control, usage: String) -> String:
    var action := args[2]
    if action == "list" and args.size() in [3, 4]:
        if args.size() == 4 and not _valid_holder(args[3]):
            return usage
        var entries := PackedStringArray()
        var seen := {}
        for id: String in _objectives:
            var scores: Dictionary = _objectives[id].scores
            if args.size() == 4 and scores.has(args[3]):
                entries.append("%s: %d" % [id, scores[args[3]]])
            elif args.size() == 3:
                for name: String in scores:
                    seen[name] = true
        if args.size() == 3:
            entries = PackedStringArray(seen.keys())
        entries.sort()
        if entries.is_empty():
            return tr("Nenhuma pontuação registrada.")
        var result := tr("Pontuações:\n%s") % "\n".join(entries.slice(0, MAX_LIST_ROWS))
        if entries.size() > MAX_LIST_ROWS:
            result += "\n" + tr("Mais %d titulares. Consulte um titular pelo nome.") % (entries.size() - MAX_LIST_ROWS)
        return result
    if args.size() < 4 or not _valid_holder(args[3]):
        return usage
    var name := args[3]
    if action == "reset" and args.size() == 4:
        for objective: Dictionary in _objectives.values():
            objective.scores.erase(name)
            objective.enabled.erase(name)
        return _commit(hud, tr("Pontuações apagadas: %s.") % name)
    if args.size() < 5:
        return usage
    var id := args[4]
    if not _objectives.has(id):
        return tr("Objetivo não encontrado: %s.") % id
    var objective: Dictionary = _objectives[id]
    var scores: Dictionary = objective.scores
    var previous: int = scores.get(name, 0)
    var value := previous
    match action:
        "get":
            if args.size() != 5:
                return usage
            var queried: Variant = query_score(name, id)
            return _score_text(name, id, int(queried)) if queried != null else tr("Nenhuma pontuação registrada.")
        "reset":
            if args.size() != 5:
                return usage
            scores.erase(name)
            objective.enabled.erase(name)
            return _commit(hud, tr("Pontuações apagadas: %s.") % name)
        "enable":
            if args.size() != 5 or objective.criteria != "trigger":
                return usage
            if not scores.has(name) and scores.size() >= MAX_HOLDERS:
                return tr("Limite do placar atingido.")
            objective.enabled[name] = true
        "set", "add", "remove":
            if args.size() != 6 or not _valid_score(args[5]) or (action != "set" and int(args[5]) < 0):
                return usage
            var amount := int(args[5])
            value = amount if action == "set" else _wrap_score(previous + (amount if action == "add" else -amount))
        "operation":
            if args.size() != 8 or not _valid_holder(args[6]) or args[5] not in ["=", "+=", "-=", "*=", "/=", "%=", "<", ">", "><"]:
                return usage
            var source_id := args[7]
            if not _objectives.has(source_id):
                return tr("Objetivo não encontrado: %s.") % source_id
            var source: Dictionary = _objectives[source_id].scores
            var rhs: int = source.get(args[6], 0)
            if rhs == 0 and args[5] in ["/=", "%="]:
                return tr("Não é possível dividir por zero.")
            if not scores.has(name) and scores.size() >= MAX_HOLDERS:
                return tr("Limite do placar atingido.")
            if not source.has(args[6]) and (source.size() >= MAX_HOLDERS or
                    (source_id == id and args[6] != name and not scores.has(name) and scores.size() >= MAX_HOLDERS - 1)):
                return tr("Limite do placar atingido.")
            match args[5]:
                "=": value = rhs
                "+=": value = previous + rhs
                "-=": value = previous - rhs
                "*=": value = previous * rhs
                "/=": value = floori(float(previous) / float(rhs))
                "%=": value = posmod(previous, rhs)
                "<": value = mini(previous, rhs)
                ">": value = maxi(previous, rhs)
                "><": value = rhs
            source[args[6]] = previous if args[5] == "><" else rhs
        _:
            return usage
    if not scores.has(name) and scores.size() >= MAX_HOLDERS:
        return tr("Limite do placar atingido.")
    value = _wrap_score(value)
    scores[name] = value
    return _commit(hud, _score_text(name, id, value))


func _score_text(name: String, id: String, value: int) -> String:
    return tr("%s · %s: %d") % [name, id, value]


func trigger(args: PackedStringArray, hud: Control, usage: String) -> String:
    if args.size() not in [2, 4] or (args.size() == 4 and (args[2] not in ["add", "set"] or not _valid_score(args[3]))):
        return usage
    var id := args[1]
    if not _objectives.has(id):
        return tr("Objetivo não encontrado: %s.") % id
    var objective: Dictionary = _objectives[id]
    if objective.criteria != "trigger" or not objective.enabled.has(SELF):
        return tr("Gatilho não habilitado: %s.") % id
    var value := 1 if args.size() == 2 else int(args[3])
    if args.size() == 2 or args[2] == "add":
        value = _wrap_score(int(objective.scores[SELF]) + value)
    objective.enabled.erase(SELF)
    objective.scores[SELF] = value
    return _commit(hud, _score_text(SELF, id, value))


# Returns the predicate, the index just after it, or an empty array on bad syntax.
func predicate(args: PackedStringArray) -> Array:
    if args.size() < 7 or args[1] not in ["if", "unless"] or args[2] != "score" or not _valid_holder(args[3]):
        return []
    if not _objectives.has(args[4]):
        return []
    var first: Variant = query_score(args[3], args[4])
    var result := false
    var end := 7
    if args[5] == "matches":
        var token := args[6]
        if ".." in token:
            var bounds := token.split("..")
            if bounds.size() != 2 or (bounds[0].is_empty() and bounds[1].is_empty()):
                return []
            if ((not bounds[0].is_empty() and not _valid_score(bounds[0])) or
                    (not bounds[1].is_empty() and not _valid_score(bounds[1]))):
                return []
            var least := I32_MIN if bounds[0].is_empty() else int(bounds[0])
            var greatest := I32_MAX if bounds[1].is_empty() else int(bounds[1])
            if greatest < least:
                return []
            result = first != null and first >= least and first <= greatest
        else:
            if not _valid_score(token):
                return []
            result = first != null and first == int(token)
    else:
        if args.size() < 8 or args[5] not in ["=", "<", "<=", ">", ">="] or (not _valid_holder(args[6]) or not _objectives.has(args[7])):
            return []
        var second: Variant = query_score(args[6], args[7])
        end = 8
        if first != null and second != null:
            match args[5]:
                "=": result = first == second
                "<": result = first < second
                "<=": result = first <= second
                ">": result = first > second
                ">=": result = first >= second
    return [result if args[1] == "if" else not result, end]


func query_score(name: String, id: String) -> Variant:
    return _objectives[id].scores.get(name) if _objectives.has(id) else null


func valid_holder(name: String) -> bool:
    return _valid_holder(name)


func store_error(name: String, id: String, usage: String) -> String:
    if not _valid_holder(name):
        return usage
    if not _objectives.has(id):
        return tr("Objetivo não encontrado: %s.") % id
    var scores: Dictionary = _objectives[id].scores
    if not scores.has(name) and scores.size() >= MAX_HOLDERS:
        return tr("Limite do placar atingido.")
    return ""


func store_score(name: String, id: String, value: int, hud: Control, usage: String) -> String:
    var error := store_error(name, id, usage)
    if not error.is_empty():
        return error
    var wrapped := _wrap_score(value)
    _objectives[id].scores[name] = wrapped
    return _commit(hud, _score_text(name, id, wrapped))
