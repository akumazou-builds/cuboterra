extends RefCounted
## Local custom boss bars; no changes to encounter health or multiplayer.
const UI = preload("res://scripts/ui/ui_theme.gd")
const SAVE_KEY := "command_bossbars"
const NODE_NAME := "CommandBossBars"
const USAGE := "/bossbar <add <id> <name>|remove <id>|list|get <id> <value|max|visible|players>|set <id> <value|max|visible|name|players|color|style> [value]>"
const MAX_BARS := 8
const MAX_POINTS := 1000000000
const DIRECT_TARGETS := ["@s", "@p", "@a", "@r"]
const COLORS := {
    "pink": Color("#ee79bd"), "blue": Color("#6b9ef2"), "red": Color("#e86459"),
    "green": Color("#75c86b"), "yellow": Color("#f0c85f"), "purple": Color("#ac77e3"),
    "white": Color("#f6f1e5")
}
const STYLES := {"progress": 1, "notched_6": 6, "notched_10": 10, "notched_12": 12, "notched_20": 20}


class Meter extends ProgressBar:
    var segments := 1

    func _draw() -> void:
        if segments > 1:
            for i in range(1, segments):
                var x := size.x * float(i) / float(segments)
                draw_line(Vector2(x, 1.0), Vector2(x, size.y - 1.0), Color("#162023"), 1.0)


static func apply(game: Node, line: String) -> String:
    if game._lan_mode:
        return _tr("Comandos de mundo só funcionam no modo solo.")
    if game.hunger_games or game.solo_spectator:
        return _tr("Comando indisponível. Use /help.")
    var head := _tokens(line, 2)
    var args: PackedStringArray = head.words
    var extra: String = head.rest
    if args.size() != 2 or args[0].to_lower().trim_prefix("minecraft:") != "bossbar":
        return USAGE
    var action := args[1].to_lower()
    var bars := _read(game.meta.get(SAVE_KEY))
    if action == "list":
        if not extra.is_empty():
            return USAGE
        var keys := bars.keys()
        keys.sort()
        return _tr("Nenhuma barra personalizada.") if keys.is_empty() else _tr("Barras personalizadas: %s.") % ", ".join(PackedStringArray(keys))
    var subject := _tokens(extra, 1)
    var subject_words: PackedStringArray = subject.words
    if subject_words.is_empty():
        return USAGE
    var id := _id(subject_words[0])
    if id.is_empty():
        return _tr("Identificador de barra inválido. Use namespace:caminho.")
    var tail: String = subject.rest
    match action:
        "add":
            if bars.has(id):
                return _tr("A barra %s já existe.") % id
            if bars.size() >= MAX_BARS:
                return _tr("Limite de %d barras personalizadas atingido.") % MAX_BARS
            var title := _name(tail)
            if title.is_empty():
                return _tr("O nome da barra precisa ter de 1 a 96 caracteres de texto simples.")
            bars[id] = {"name": title, "visible": true, "players": false,
                "value": 0, "max": 100, "color": "white", "style": "progress"}
            _commit(game, bars)
            return _tr("Barra %s criada. Use /bossbar set %s players @s para exibi-la.") % [id, id]
        "remove":
            if not tail.is_empty():
                return USAGE
            if not bars.erase(id):
                return _tr("A barra %s não existe.") % id
            _commit(game, bars)
            return _tr("Barra %s removida.") % id
        "get", "set":
            if not bars.has(id):
                return _tr("A barra %s não existe.") % id
            var change := _tokens(tail, 1)
            var keys: PackedStringArray = change.words
            var value: String = change.rest
            if keys.is_empty():
                return USAGE
            var key := keys[0].to_lower()
            var bar: Dictionary = bars[id]
            if action == "get":
                if not value.is_empty():
                    return USAGE
                match key:
                    "max":
                        return _tr("Barra %s: máximo %d.") % [id, bar.max]
                    "value":
                        return _tr("Barra %s: valor %d.") % [id, bar.value]
                    "players":
                        return _tr("Barra %s: você.") % id if bar.players else _tr("Barra %s: sem jogadores.") % id
                    "visible":
                        return _tr("Barra %s: visível.") % id if bar.visible else _tr("Barra %s: oculta.") % id
                    _:
                        return USAGE
            var result := _set_bar(bar, key, value)
            if not result.is_empty():
                return result
            _commit(game, bars)
            return _tr("Barra %s atualizada.") % id
    return USAGE


static func _set_bar(bar: Dictionary, key: String, value: String) -> String:
    match key:
        "value", "max":
            var minimum := 1 if key == "max" else 0
            if not value.is_valid_int() or int(value) < minimum or int(value) > MAX_POINTS:
                return _tr("Informe um valor de %d a %d.") % [minimum, MAX_POINTS]
            bar[key] = int(value)
        "visible":
            if value not in ["true", "false"]:
                return USAGE
            bar.visible = value == "true"
        "name":
            var title := _name(value)
            if title.is_empty():
                return _tr("O nome da barra precisa ter de 1 a 96 caracteres de texto simples.")
            bar.name = title
        "players":
            if not value.is_empty() and value not in DIRECT_TARGETS:
                return _tr("Use @s, @a, @p ou @r no modo solo, ou deixe o alvo vazio para removê-lo.")
            bar.players = not value.is_empty()
        "color":
            if value not in COLORS:
                return _tr("Cores: %s.") % ", ".join(PackedStringArray(COLORS.keys()))
            bar.color = value
        "style":
            if value not in STYLES:
                return _tr("Estilos: %s.") % ", ".join(PackedStringArray(STYLES.keys()))
            bar.style = value
        _:
            return USAGE
    return ""


static func _tokens(line: String, limit: int) -> Dictionary:
    var words := PackedStringArray()
    var cursor := 0
    for i in limit:
        while cursor < line.length() and line[cursor] in [" ", "\t"]:
            cursor += 1
        var begin := cursor
        while cursor < line.length() and line[cursor] not in [" ", "\t"]:
            cursor += 1
        if cursor == begin:
            break
        words.append(line.substr(begin, cursor - begin))
    return {"words": words, "rest": line.substr(cursor).strip_edges()}


static func _id(raw: String) -> String:
    if raw.is_empty() or raw.length() > 64:
        return ""
    var chars := "abcdefghijklmnopqrstuvwxyz0123456789_.-"
    var parts := raw.split(":")
    if parts.size() > 2 or parts.has(""):
        return ""
    for i in parts.size():
        var accepted := chars if i == 0 and parts.size() == 2 else chars + "/"
        for c in parts[i]:
            if not c in accepted:
                return ""
    return "minecraft:" + raw if parts.size() == 1 else raw


static func _name(raw: String) -> String:
    var value := raw.strip_edges()
    if value.begins_with("{") or value.begins_with('"') or value.begins_with("["):
        var parser := JSON.new()
        if parser.parse(value) == OK and parser.data is String:
            value = parser.data
        elif parser.data is Dictionary and parser.data.size() == 1 and parser.data.get("text") is String:
            value = parser.data.text
        else:
            # Common single literal SNBT form: {text:'Title'} / {text:"Title"}.
            var literal := RegEx.new()
            literal.compile("^\\{\\s*text\\s*:\\s*(['\"])([^'\"\\\\]*)\\1\\s*\\}$")
            var match_result := literal.search(value)
            if match_result == null:
                return ""
            value = match_result.get_string(2)
    return _safe_name(value)


static func _safe_name(value: String) -> String:
    if value.strip_edges().is_empty() or value.length() > 96 or "\n" in value or "\r" in value or "\t" in value:
        return ""
    return value


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))


static func _integer(value: Variant, fallback: int, minimum: int) -> int:
    if value is int or (value is float and is_finite(value)):
        return int(clampf(float(value), float(minimum), float(MAX_POINTS)))
    return fallback


static func _read(raw: Variant) -> Dictionary:
    var clean := {}
    if raw is not Dictionary:
        return clean
    for key in raw:
        if clean.size() >= MAX_BARS:
            break
        if key is not String or _id(key) != key or key.is_empty():
            continue
        var bar: Variant = raw[key]
        if bar is not Dictionary or bar.get("name") is not String:
            continue
        var title := _safe_name(bar.name)
        if title.is_empty():
            continue
        var color: Variant = bar.get("color")
        var style: Variant = bar.get("style")
        var visible: Variant = bar.get("visible")
        var players: Variant = bar.get("players")
        clean[key] = {"name": title, "max": _integer(bar.get("max"), 100, 1), "value": _integer(bar.get("value"), 0, 0),
            "visible": visible if visible is bool else true, "players": players if players is bool else false,
            "color": color if color is String and COLORS.has(color) else "white",
            "style": style if style is String and STYLES.has(style) else "progress"}
    return clean


static func _commit(game: Node, bars: Dictionary) -> void:
    if bars.is_empty():
        game.meta.erase(SAVE_KEY)
    else:
        game.meta[SAVE_KEY] = bars
    _refresh(game.hud, bars)


static func restore(game: Node) -> void:
    if not game._lan_mode and not game.hunger_games and not game.solo_spectator and game.meta.has(SAVE_KEY):
        _refresh(game.hud, _read(game.meta[SAVE_KEY]))


static func _refresh(hud: Control, bars: Dictionary) -> void:
    if not is_instance_valid(hud):
        return
    var holder := hud.get_node_or_null(NODE_NAME) as VBoxContainer
    if holder != null:
        hud.remove_child(holder)
        holder.queue_free()
        holder = null
    var keys := bars.keys()
    keys.sort()
    for id in keys:
        var bar: Dictionary = bars[id]
        if not bar.visible or not bar.players:
            continue
        if holder == null:
            holder = VBoxContainer.new()
            holder.name = NODE_NAME
            holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
            holder.add_theme_constant_override("separation", 5)
            hud.add_child(holder)
            # Narrow HUD strip below the top edge; follows the ordinary HUD's visibility.
            UI.place(holder, 0.5, 0.0, -150.0, 32.0, 150.0, 32.0)
        var row := VBoxContainer.new()
        row.name = "BossBar%d" % holder.get_child_count()
        row.mouse_filter = Control.MOUSE_FILTER_IGNORE
        row.add_theme_constant_override("separation", 1)
        holder.add_child(row)
        var label := UI.outlined(UI.label(bar.name, 16, UI.TEXT), 5)
        label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
        label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        row.add_child(label)
        var meter := Meter.new()
        meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
        meter.custom_minimum_size.y = 7.0
        meter.show_percentage = false
        meter.max_value = bar.max
        meter.value = mini(bar.max, bar.value)
        meter.segments = STYLES[bar.style]
        meter.add_theme_stylebox_override("background", UI.box(Color("#283035"), Color("#101718"), 1))
        meter.add_theme_stylebox_override("fill", UI.box(COLORS[bar.color], Color("#101718"), 1))
        row.add_child(meter)
