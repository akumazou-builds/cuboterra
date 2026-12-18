extends CanvasLayer
## Solo /title display. Lifetime is tied to the current game world.
const UI = preload("res://scripts/ui/ui_theme.gd")
const NODE_NAME := "CommandTitle"
const USAGE := "/title <@s|@p|@a> <title|subtitle|actionbar> <text> · /title <target> times <fadeIn> <stay> <fadeOut> · /title <target> <clear|reset>"
const DEFAULT_TIMES := Vector3i(10, 70, 20)
const ACTION_SECONDS := 3.0
const MAX_TICKS := 12000

var _times := DEFAULT_TIMES
var _title_box: VBoxContainer
var _title: Label
var _subtitle: Label
var _action: Label
var _active := false
var _elapsed := 0.0
var _action_elapsed := ACTION_SECONDS
var _subtitle_text := ""


static func apply(world: Node, line: String) -> String:
    # Preserve literal message spacing. Only the command/selector/verb are tokenized.
    var cursor := 0
    var words := PackedStringArray()
    for i in 3:
        while cursor < line.length() and line[cursor] in [" ", "\t"]:
            cursor += 1
        var start := cursor
        while cursor < line.length() and line[cursor] not in [" ", "\t"]:
            cursor += 1
        words.append(line.substr(start, cursor - start))
    var content := line.substr(cursor).strip_edges()
    if words[0].to_lower().trim_prefix("minecraft:") != "title":
        return USAGE
    if words[1] not in ["@s", "@p", "@a"]:
        return _tr("O alvo de /title precisa ser @s, @p ou @a no modo solo.")
    var verb := words[2].to_lower()
    match verb:
        "title", "subtitle", "actionbar":
            if content.is_empty():
                return USAGE
            var literal := _literal(content)
            if literal.is_empty():
                return _tr("O texto de /title é inválido ou vazio.")
            var layer = _get_layer(world)
            match verb:
                "title": layer._set_title(literal)
                "subtitle": layer._set_subtitle(literal)
                "actionbar": layer._set_action(literal)
            return _tr("Texto de /title exibido.") if verb != "subtitle" else _tr("Subtítulo de /title preparado.")
        "times":
            var fields := content.replace("\t", " ").split(" ", false)
            if fields.size() != 3:
                return USAGE
            var values := Vector3i.ZERO
            for i in 3:
                if not fields[i].is_valid_int() or int(fields[i]) < 0 or int(fields[i]) > MAX_TICKS:
                    return _tr("Os tempos de /title devem ser inteiros entre 0 e 12000 ticks.")
                values[i] = int(fields[i])
            var layer = _get_layer(world)
            layer._times = values
            if layer._active:
                layer._elapsed = 0.0
                layer._update_title()
            return _tr("Tempos de /title atualizados.")
        "clear", "reset":
            if not content.is_empty():
                return USAGE
            var layer = world.get_node_or_null(NODE_NAME)
            if layer != null:
                layer._clear(verb == "reset")
            return _tr("Configuração de /title restaurada.") if verb == "reset" else _tr("Texto de /title removido.")
    return USAGE


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))


static func _literal(content: String) -> String:
    # Plain text, a quoted string, and literal JSON/SNBT text compounds.
    # Rich styles/click events are not supported.
    if content.begins_with('"') or content.begins_with("'") or content.begins_with("{") or content.begins_with("["):
        var parser := JSON.new()
        var parsed: Variant = parser.data if parser.parse(content) == OK else null
        if parsed is String:
            return parsed
        if parsed is Dictionary and parsed.has("text") and parsed["text"] is String:
            if parsed.size() == 1:
                return parsed["text"]
            return ""
        if content.begins_with("{") and content.ends_with("}"):
            var body := content.substr(1, content.length() - 2).strip_edges()
            var separator := body.find(":")
            if separator < 0 or body.left(separator).strip_edges() not in ["text", '"text"', "'text'"]:
                return ""
            return _quoted(body.substr(separator + 1).strip_edges().trim_suffix(",").strip_edges())
        return _quoted(content)
    return content


static func _quoted(token: String) -> String:
    if token.length() < 2:
        return ""
    if token.begins_with('"'):
        var parser := JSON.new()
        var parsed: Variant = parser.data if parser.parse(token) == OK else null
        return parsed if parsed is String else ""
    if not token.begins_with("'") or not token.ends_with("'"):
        return ""
    var result := ""
    var escaped := false
    for i in range(1, token.length() - 1):
        var character := token[i]
        if escaped:
            if character not in ["'", "\\"]:
                return ""
            result += character
            escaped = false
        elif character == "\\":
            escaped = true
        elif character == "'":
            return ""
        else:
            result += character
    return "" if escaped else result


static func _get_layer(world: Node):
    var existing := world.get_node_or_null(NODE_NAME)
    if existing != null:
        return existing
    var overlay = load("res://scripts/systems/command_title.gd").new()
    overlay.name = NODE_NAME
    world.add_child(overlay)
    return overlay


func _ready() -> void:
    layer = 8
    var container := Control.new()
    container.theme = UI.get_theme()
    container.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(container)
    container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    var center := CenterContainer.new()
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    container.add_child(center)
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _title_box = VBoxContainer.new()
    _title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    center.add_child(_title_box)
    _title = _make_label(44)
    _subtitle = _make_label(23)
    _title_box.add_child(_title)
    _title_box.add_child(_subtitle)
    _title_box.hide()

    _action = _make_label(19)
    container.add_child(_action)
    _action.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
    _action.offset_left = -330.0
    _action.offset_right = 330.0
    _action.offset_top = -156.0
    _action.offset_bottom = -102.0
    _action.hide()
    container.resized.connect(_resize.bind(container))
    _resize(container)
    set_process(false)


func _make_label(size: int) -> Label:
    var label := UI.outlined(UI.label("", size, UI.TEXT), 7)
    label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    return label


func _resize(container: Control) -> void:
    var width := minf(660.0, maxf(40.0, container.size.x - 24.0))
    _title_box.custom_minimum_size.x = width
    _action.offset_left = -width * 0.5
    _action.offset_right = width * 0.5


func _set_title(message: String) -> void:
    _title.text = message
    _subtitle.text = _subtitle_text
    _subtitle.visible = not _subtitle_text.is_empty()
    _elapsed = 0.0
    _active = true
    _title_box.show()
    _update_title()
    set_process(_active or _action.visible)


func _set_subtitle(message: String) -> void:
    _subtitle_text = message
    _subtitle.text = message
    _subtitle.show()


func _set_action(message: String) -> void:
    _action_elapsed = 0.0
    _action.text = message
    _action.modulate.a = 1.0
    _action.show()
    set_process(true)


func _clear(reset: bool) -> void:
    _active = false
    _title.text = ""
    _subtitle.text = ""
    _subtitle_text = ""
    _title_box.hide()
    # Java clear/reset affects the title and subtitle, not the action bar.
    if reset:
        _times = DEFAULT_TIMES
    set_process(_action.visible)


func _process(delta: float) -> void:
    if _active:
        _elapsed += delta
        _update_title()
    if _action.visible:
        _action_elapsed += delta
        _action.modulate.a = clampf((ACTION_SECONDS - _action_elapsed) / 0.5, 0.0, 1.0)
        if _action_elapsed >= ACTION_SECONDS:
            _action.text = ""
            _action.hide()
    if not _active and not _action.visible:
        set_process(false)


func _update_title() -> void:
    var fade_in := float(_times.x) / 20.0
    var stay := float(_times.y) / 20.0
    var fade_out := float(_times.z) / 20.0
    var remaining := fade_in + stay + fade_out - _elapsed
    if remaining <= 0.0:
        _clear(false)
        return
    var in_alpha := 1.0 if fade_in <= 0.0 else clampf(_elapsed / fade_in, 0.0, 1.0)
    var out_alpha := 1.0 if fade_out <= 0.0 else clampf(remaining / fade_out, 0.0, 1.0)
    _title_box.modulate.a = minf(in_alpha, out_alpha)
