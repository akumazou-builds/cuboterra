extends CanvasLayer
## Fluxos de exploração em rede local. Não altera a lista de mundos salvos.

signal closed

const UI = preload("res://scripts/ui/ui_theme.gd")
const DEFAULT_PORT := 24570
const MAX_PORT := 65535
const MIN_SEED := -2147483648
const MAX_SEED := 2147483647

var _game: Node
var _root: Control
var _panel: PanelContainer
var _create_tab: Button
var _join_tab: Button
var _seed: LineEdit
var _address: LineEdit
var _port: LineEdit
var _seed_row: VBoxContainer
var _address_row: VBoxContainer
var _submit: Button
var _back: Button
var _status: Label
var _creating := true
var _busy := false
var _closing := false
var _failed := false


func _ready() -> void:
    layer = 50
    _game = get_node_or_null("/root/Game")
    if _game != null and _game.has_signal("lan_status") and _game.has_signal("lan_failed"):
        _game.connect("lan_status", _on_lan_status)
        _game.connect("lan_failed", _on_lan_failed)
    _build()
    _set_mode(true)
    _create_tab.grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
    if not _closing and event.is_action_pressed("ui_cancel") and not event.is_echo():
        get_viewport().set_input_as_handled()
        _close()


func _build() -> void:
    _root = Control.new()
    _root.theme = UI.get_theme()
    _root.mouse_filter = Control.MOUSE_FILTER_STOP
    add_child(_root)
    _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    var shade := ColorRect.new()
    shade.color = Color(0.013, 0.026, 0.034, 0.87)
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(shade)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    var center := CenterContainer.new()
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.add_child(center)
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    _panel = PanelContainer.new()
    center.add_child(_panel)
    _root.resized.connect(_fit_panel)
    _fit_panel()

    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus = true
    _panel.add_child(scroll)
    var body := VBoxContainer.new()
    body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    body.add_theme_constant_override("separation", 10)
    scroll.add_child(body)
    body.add_child(UI.label("Jogar em LAN", 30, UI.AMBER))
    body.add_child(_wrapped_label(
        "Sessão separada: só exploração, sem edições ou progresso compartilhados. Use na rede local.",
        16, UI.TEXT_DIM
    ))

    var choices := HBoxContainer.new()
    choices.add_theme_constant_override("separation", 8)
    body.add_child(choices)
    var group := ButtonGroup.new()
    _create_tab = _button("Criar", _set_mode.bind(true))
    _join_tab = _button("Entrar", _set_mode.bind(false))
    for option: Button in [_create_tab, _join_tab]:
        option.toggle_mode = true
        option.button_group = group
        option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        choices.add_child(option)

    _seed = _field("Deixe em branco para sortear", 24)
    _address = _field("Ex.: 192.168.1.24 ou 127.0.0.1", 45)
    _port = _field(str(DEFAULT_PORT), 12)
    _port.text = str(DEFAULT_PORT)
    _seed_row = _field_row(body, "Semente do mapa (opcional)", _seed)
    _address_row = _field_row(body, "IPv4 local de quem criou a sessão", _address)
    _field_row(body, "Porta", _port)

    _status = _wrapped_label("", 16, UI.TEXT)
    _status.custom_minimum_size.y = 44.0
    _status.accessibility_live = 1  # Polite: narra a mudança sem roubar foco.
    body.add_child(_status)

    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation", 8)
    body.add_child(actions)
    _back = _button("Voltar", _close)
    _submit = _button("Criar sessão", _on_submit)
    _submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    actions.add_child(_back)
    actions.add_child(_submit)


func _wrapped_label(text: String, font_size: int, tint: Color) -> Label:
    var label := UI.label(text, font_size, tint)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    return label


func _fit_panel() -> void:
    var viewport_size := _root.size
    _panel.custom_minimum_size = Vector2(
        clampf(viewport_size.x - 28.0, 220.0, 570.0),
        clampf(viewport_size.y - 28.0, 155.0, 464.0)
    )


func _button(text: String, callback: Callable) -> Button:
    var button := UI.button(text, 0.0, 42.0)
    button.focus_mode = Control.FOCUS_ALL
    button.pressed.connect(callback)
    return button


func _field(placeholder: String, max_length: int) -> LineEdit:
    var field := LineEdit.new()
    field.placeholder_text = placeholder
    field.max_length = max_length
    field.custom_minimum_size.y = 42.0
    field.text_submitted.connect(func(_text: String) -> void: _on_submit())
    return field


func _field_row(body: VBoxContainer, title: String, field: LineEdit) -> VBoxContainer:
    var row := VBoxContainer.new()
    row.add_theme_constant_override("separation", 4)
    row.add_child(_wrapped_label(title, 16, UI.TEXT))
    field.accessibility_name = title
    row.add_child(field)
    body.add_child(row)
    return row


func _set_mode(creating: bool) -> void:
    if _busy:
        return
    _creating = creating
    _create_tab.set_pressed_no_signal(creating)
    _join_tab.set_pressed_no_signal(not creating)
    _seed_row.visible = creating
    _address_row.visible = not creating
    _submit.text = "Criar sessão" if creating else "Entrar na sessão"
    _show_status("No outro jogo, digite o IPv4 local de quem criou a sessão e a mesma porta." if creating
        else "Use o mesmo IPv4 local e a mesma porta de quem criou a sessão.")
    _refresh_tab_order()


func _set_busy(busy: bool) -> void:
    _busy = busy
    _create_tab.disabled = busy
    _join_tab.disabled = busy
    _submit.disabled = busy
    _port.editable = not busy
    _address.editable = not busy
    _seed.editable = not busy
    _back.text = "Cancelar e voltar" if busy else "Voltar"
    _refresh_tab_order()
    if busy:
        _back.grab_focus()


func _refresh_tab_order() -> void:
    var fields: Array[Control] = [_back]
    if not _busy:
        var mode_field: LineEdit = _seed if _creating else _address
        fields = [_create_tab, _join_tab, mode_field, _port, _back, _submit]
    for i in range(fields.size()):
        var field := fields[i]
        field.focus_next = field.get_path_to(fields[(i + 1) % fields.size()])
        field.focus_previous = field.get_path_to(fields[(i + fields.size() - 1) % fields.size()])


func _show_status(message: String, failed: bool = false) -> void:
    _status.text = ("Erro: " if failed else "") + message
    _status.add_theme_color_override("font_color", Color(1.0, 0.67, 0.63) if failed else UI.TEXT)


func _on_lan_status(message: String) -> void:
    if _busy and not _closing:
        _show_status(message)


func _on_lan_failed(message: String) -> void:
    if _busy and not _closing:
        _failed = true
        _set_busy(false)
        _show_status(message, true)
        _submit.grab_focus()


static func _is_local_ipv4(address: String) -> bool:
    var parts := address.split(".")
    if parts.size() != 4:
        return false
    var octets := PackedInt32Array()
    for part: String in parts:
        if part.is_empty() or part.length() > 3 or (part.length() > 1 and part.begins_with("0")):
            return false
        for i in range(part.length()):
            var digit := part.unicode_at(i)
            if digit < 48 or digit > 57:
                return false
        var octet := part.to_int()
        if octet > 255:
            return false
        octets.append(octet)
    return octets[0] == 10 or octets[0] == 127         or (octets[0] == 172 and octets[1] >= 16 and octets[1] <= 31)         or (octets[0] == 192 and octets[1] == 168)


func _on_submit() -> void:
    if _busy or _closing:
        return
    if _game == null or not _game.has_method("host_lan") or not _game.has_method("join_lan")             or not _game.has_signal("lan_status") or not _game.has_signal("lan_failed"):
        _show_status("A sessão LAN não está disponível nesta versão.", true)
        return

    var port_text := _port.text.strip_edges()
    var port := port_text.to_int()
    if not port_text.is_valid_int() or port < 1 or port > MAX_PORT:
        _show_status("Informe uma porta de 1 a 65535.", true)
        _port.grab_focus()
        return

    var seed := 0
    var address := _address.text.strip_edges()
    if _creating:
        var text := _seed.text.strip_edges()
        if text.is_empty():
            seed = randi() & MAX_SEED
            _seed.text = str(seed)
        else:
            seed = text.to_int()
            if not text.is_valid_int() or seed < MIN_SEED or seed > MAX_SEED:
                _show_status("Informe uma semente inteira entre −2147483648 e 2147483647, ou deixe em branco.", true)
                _seed.grab_focus()
                return
    elif not _is_local_ipv4(address):
        _show_status("Informe um IPv4 de rede local, como 192.168.1.24, ou 127.0.0.1 para o mesmo computador.", true)
        _address.grab_focus()
        return

    _failed = false
    _set_busy(true)
    _show_status("Criando sessão na porta %d…" % port if _creating
        else "Conectando a %s:%d…" % [address, port])
    var status: int = _game.call("host_lan", seed, port) if _creating         else _game.call("join_lan", address, port)
    if status != OK and not _failed:
        _set_busy(false)
        _show_status("Não foi possível %s sessão (%s)." % [
            "criar a" if _creating else "entrar na", error_string(status)
        ], true)
        _submit.grab_focus()


func _close() -> void:
    if _closing:
        return
    _closing = true
    if _busy and _game != null and _game.has_method("cancel_lan"):
        _game.call("cancel_lan")
    closed.emit()
    queue_free()
