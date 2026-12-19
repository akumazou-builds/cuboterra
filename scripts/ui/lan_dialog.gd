extends CanvasLayer
## Fluxos de rede local. A lista de mundos LAN é separada dos mundos solo.

signal closed

const UI = preload("res://scripts/ui/ui_theme.gd")
const Lan = preload("res://scripts/network/lan_session.gd")
const DEFAULT_PORT := 24570
const MAX_PORT := 65535
const MAX_INVITE_LENGTH := 4096
const DEFAULT_PLAYERS := Lan.DEFAULT_PLAYERS
const MIN_PLAYERS := Lan.MIN_PLAYERS
const MAX_PLAYERS := Lan.MAX_PLAYERS
const MIN_SEED := -2147483648
const MAX_SEED := 2147483647

# The existing menu leaves all options unchanged; /publish uses a host-only
# setup with a save checkpoint before sharing a copy of the current terrain.
var host_only := false
var initial_port := DEFAULT_PORT
var initial_seed: Variant
var before_host: Callable
var publish_host: Callable

var _game: Node
var _world_list_available := false
var _root: Control
var _panel: PanelContainer
var _create_tab: Button
var _join_tab: Button
var _world_picker: OptionButton
var _world_row: VBoxContainer
var _seed: LineEdit
var _address: LineEdit
var _host_bind: LineEdit
var _port: LineEdit
var _invite: LineEdit
var _player_limit: LineEdit
var _seed_row: VBoxContainer
var _address_row: VBoxContainer
var _invite_row: VBoxContainer
var _bind_row: VBoxContainer
var _limit_row: VBoxContainer
var _submit: Button
var _back: Button
var _status: Label
var _publish_scope_notice: Label
var _creating := true
var _busy := false
var _closing := false
var _failed := false
var _attempt_status := ""


func _ready() -> void:
    layer = 50
    _game = get_node_or_null("/root/Game")
    if _game != null and _game.has_signal("lan_status") and _game.has_signal("lan_failed"):
        _game.connect("lan_status", _on_lan_status)
        _game.connect("lan_failed", _on_lan_failed)
    _build()
    if not host_only:
        _load_lan_worlds()
    _set_mode(true)
    _focus_initial.call_deferred()


func _focus_initial() -> void:
    if is_inside_tree() and not _closing and not _busy:
        var field: Control = _host_bind if host_only else _create_tab
        field.grab_focus()


func _input(event: InputEvent) -> void:
    if not _closing and event.is_action_pressed("ui_cancel") and not event.is_echo():
        if _world_picker != null and _world_picker.get_popup().visible:
            return  # O menu de mundos fecha antes deste painel.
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
        "Jogue em LAN ou numa rede privada Radmin VPN. Mundos LAN ficam separados dos mundos solo.",
        16, UI.TEXT_DIM
    ))

    if host_only:
        _publish_scope_notice = _wrapped_label(
            "Crie uma cópia do terreno atual com as construções e escavações salvas. Itens, criaturas e progresso não são copiados. A rede só abre quando você confirmar.",
            16, UI.TEXT
        )
        body.add_child(_publish_scope_notice)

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
    if host_only:
        choices.hide()

    _world_picker = OptionButton.new()
    _world_picker.custom_minimum_size.y = 42.0
    _world_picker.fit_to_longest_item = false
    _world_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    _world_picker.item_selected.connect(_on_world_selected)
    _world_row = _field_row(body, "Mundo da sala LAN", _world_picker)
    _world_row.add_child(_wrapped_label(
        "Quem hospeda salva as construções, a posição e o estoque de tábuas de cada jogador. O convidado guarda só a chave local de identificação. Sem combate, fabricação ou outros itens.",
        15, UI.TEXT_DIM
    ))

    _seed = _field("Deixe em branco para sortear", 24)
    _address = _field("Ex.: 192.168.1.24, 127.0.0.1 ou 26.x.x.x", 45)
    _host_bind = _field("Vazio: LAN automática. Para Radmin VPN, use seu 26.x.x.x", 45)
    _port = _field(str(DEFAULT_PORT), 12)
    _port.text = str(initial_port)
    if typeof(initial_seed) in [TYPE_INT, TYPE_FLOAT] and initial_seed >= MIN_SEED and initial_seed <= MAX_SEED \
            and floorf(float(initial_seed)) == float(initial_seed):
        _seed.text = str(int(initial_seed))
    _invite = _field("Cole o convite que o anfitrião enviou", MAX_INVITE_LENGTH)
    _invite.secret = true
    _player_limit = _field(str(DEFAULT_PLAYERS), 8)
    _player_limit.text = str(DEFAULT_PLAYERS)
    _seed_row = _field_row(body, "Semente do mapa (opcional)", _seed)
    _bind_row = _field_row(body, "IPv4 da sua interface (opcional)", _host_bind)
    _address_row = _field_row(body, "IPv4 de quem criou a sessão", _address)
    _field_row(body, "Porta TCP", _port)
    _invite_row = _field_row(body, "Convite seguro (obrigatório)", _invite)
    _limit_row = _field_row(body, "Total de jogadores, incluindo você (2 a 24)", _player_limit)

    _status = _wrapped_label("", 16, UI.TEXT)
    _status.custom_minimum_size.y = 44.0
    _status.accessibility_live = 1  # Polite: narra a mudança sem roubar foco.
    body.add_child(_status)

    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation", 8)
    body.add_child(actions)
    _back = _button("Voltar", _close)
    _submit = _button("Criar sala", _on_submit)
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
        clampf(viewport_size.y - 28.0, 155.0, 704.0 if _creating else 520.0)
    )


func _button(text: String, callback: Callable) -> Button:
    var button := UI.button(text, 0.0, 42.0)
    button.focus_mode = Control.FOCUS_ALL
    button.pressed.connect(callback)
    return button


func _field(placeholder: String, max_length: int) -> LineEdit:
    var field := LineEdit.new()
    field.placeholder_text = tr(placeholder)
    field.max_length = max_length
    field.custom_minimum_size.y = 42.0
    field.text_submitted.connect(func(_text: String) -> void: _on_submit())
    return field


func _field_row(body: VBoxContainer, title: String, field: Control) -> VBoxContainer:
    var row := VBoxContainer.new()
    row.add_theme_constant_override("separation", 4)
    row.add_child(_wrapped_label(title, 16, UI.TEXT))
    field.accessibility_name = tr(title)
    row.add_child(field)
    body.add_child(row)
    return row


func _load_lan_worlds() -> void:
    _world_picker.add_item(tr("Novo mundo"))
    _world_picker.set_item_metadata(0, "")
    _world_picker.select(0)
    var saves := get_node_or_null("/root/SaveManager")
    if saves == null or not saves.has_method("list_lan_persistent"):
        return
    var worlds: Variant = saves.call("list_lan_persistent")
    if not worlds is Array:
        return
    _world_list_available = true

    var used_ids: Dictionary = {}
    var used_labels: Dictionary = {}
    for entry: Variant in worlds:
        if not entry is Dictionary:
            continue
        var id := str(entry.get("id", "")).strip_edges()
        if id.is_empty() or used_ids.has(id):
            continue
        used_ids[id] = true
        var seed := int(entry.get("seed", 0))
        var played := int(entry.get("last_played", 0))
        # Os nomes automáticos de salas novas podem ser iguais. Identifique
        # pelo mapa e pela data; um número distingue entradas coincidentes.
        var label := tr("Semente %d") % seed
        if bool(entry.get("published", false)):
            label = tr("Mundo compartilhado") + " · " + label
        if played > 0:
            label += " · %s" % UI.format_date(played)
        var count := int(used_labels.get(label, 0)) + 1
        used_labels[label] = count
        var index := _world_picker.item_count
        _world_picker.add_item(label if count == 1 else "%s (%d)" % [label, count])
        _world_picker.set_item_metadata(index, id)


func _selected_world_id() -> String:
    if _creating and _world_picker.selected >= 0:
        return str(_world_picker.get_selected_metadata())
    return ""


func _on_world_selected(_index: int) -> void:
    _refresh_world_controls()
    _show_mode_hint()


func _refresh_world_controls() -> void:
    var resuming := not _selected_world_id().is_empty()
    _world_row.visible = _creating and not host_only
    _seed_row.visible = _creating and not resuming and not host_only
    if host_only:
        _submit.text = tr("Compartilhar terreno")
    else:
        _submit.text = ("Reabrir sala" if resuming else "Criar sala") if _creating else "Entrar na sala"
    _refresh_tab_order()


func _show_mode_hint() -> void:
    if _creating:
        if not host_only and not _world_list_available:
            _show_status("Não foi possível carregar a lista de mundos LAN.", true)
            return
        _show_status("No menu de pausa, use Copiar convite individual. Envie um código diferente a cada convidado, junto com seu IPv4 e porta. Acima de 7 jogadores, a lotação é experimental.")
    else:
        _show_status("Use o IPv4, a porta e seu convite individual enviado pelo anfitrião. No Radmin VPN, entrem primeiro na mesma rede privada.")


func _set_mode(creating: bool) -> void:
    if _busy or (host_only and not creating):
        return
    _creating = creating
    _create_tab.set_pressed_no_signal(creating)
    _join_tab.set_pressed_no_signal(not creating)
    _bind_row.visible = creating
    _limit_row.visible = creating
    _address_row.visible = not creating
    _invite_row.visible = not creating
    _refresh_world_controls()
    _show_mode_hint()
    _fit_panel()


func _set_busy(busy: bool) -> void:
    _busy = busy
    _create_tab.disabled = busy
    _join_tab.disabled = busy
    _submit.disabled = busy
    _world_picker.disabled = busy
    _port.editable = not busy
    _address.editable = not busy
    _invite.editable = not busy
    _host_bind.editable = not busy
    _player_limit.editable = not busy
    _seed.editable = not busy
    _back.text = "Cancelar e voltar" if busy else "Voltar"
    _refresh_tab_order()
    if busy:
        _back.grab_focus()


func _refresh_tab_order() -> void:
    var fields: Array[Control] = [_back]
    if not _busy:
        if _creating:
            fields.clear()
            if not host_only:
                fields.append_array([_create_tab, _join_tab, _world_picker])
            if _seed_row.visible:
                fields.append(_seed)
            fields.append_array([_host_bind, _port, _player_limit, _back, _submit])
        else:
            fields = [_create_tab, _join_tab, _address, _port, _invite, _back, _submit]
    for i in range(fields.size()):
        var field := fields[i]
        field.focus_next = field.get_path_to(fields[(i + 1) % fields.size()])
        field.focus_previous = field.get_path_to(fields[(i + fields.size() - 1) % fields.size()])


func _show_status(message: String, failed: bool = false) -> void:
    _status.text = tr("Erro: %s") % tr(message) if failed else tr(message)
    _status.add_theme_color_override("font_color", Color(1.0, 0.67, 0.63) if failed else UI.TEXT)


func _on_lan_status(message: String) -> void:
    if _busy and not _closing:
        _attempt_status = message
        _show_status(message)


func _on_lan_failed(message: String) -> void:
    if _busy and not _closing:
        _failed = true
        _set_busy(false)
        _show_status(message, true)
        _submit.grab_focus()


static func _is_local_ipv4(address: String) -> bool:
    return Lan.is_supported_address(address)


func _on_submit() -> void:
    if _busy or _closing:
        return
    var method := "host_lan_persistent" if _creating else "join_lan"
    if (_game == null or not _game.has_method(method)
            or not _game.has_signal("lan_status") or not _game.has_signal("lan_failed")):
        _show_status("A sessão LAN não está disponível nesta versão.", true)
        return
    if _creating and not host_only and not _world_list_available:
        _show_status("Não foi possível carregar a lista de mundos LAN.", true)
        return

    var port_text := _port.text.strip_edges()
    var port := port_text.to_int()
    if not port_text.is_valid_int() or port < 1 or port > MAX_PORT:
        _show_status("Informe uma porta de 1 a 65535.", true)
        _port.grab_focus()
        return

    var world_id := "" if host_only else _selected_world_id()
    var seed := 0
    var player_limit := DEFAULT_PLAYERS
    var address := _address.text.strip_edges()
    var bind_address := _host_bind.text.strip_edges()
    if _creating:
        if not bind_address.is_empty() and not _is_local_ipv4(bind_address):
            _show_status("Informe o IPv4 da sua interface LAN ou do Radmin VPN (26.x.x.x), ou deixe em branco.", true)
            _host_bind.grab_focus()
            return
        var limit_text := _player_limit.text.strip_edges()
        player_limit = limit_text.to_int()
        if not limit_text.is_valid_int() or player_limit < MIN_PLAYERS or player_limit > MAX_PLAYERS:
            _show_status("Informe um total de 2 a 24 jogadores, contando o anfitrião.", true)
            _player_limit.grab_focus()
            return
        if world_id.is_empty() and not host_only:
            var seed_text := _seed.text.strip_edges()
            if seed_text.is_empty():
                seed = randi() & MAX_SEED
                _seed.text = str(seed)
            else:
                seed = seed_text.to_int()
                if not seed_text.is_valid_int() or seed < MIN_SEED or seed > MAX_SEED:
                    _show_status("Informe uma semente inteira entre −2147483648 e 2147483647, ou deixe em branco.", true)
                    _seed.grab_focus()
                    return
        # Ao reabrir, só o ID escolhe o mundo. A semente do save é soberana.
    else:
        if not _is_local_ipv4(address):
            _show_status("Informe um IPv4 de LAN, 127.0.0.1 para o mesmo computador ou 26.x.x.x do Radmin VPN.", true)
            _address.grab_focus()
            return
        if _invite.text.strip_edges().is_empty():
            _show_status("Cole o convite seguro que o anfitrião enviou.", true)
            _invite.grab_focus()
            return

    if host_only and (not before_host.is_valid() or not publish_host.is_valid()):
        _show_status("A sessão LAN não está disponível nesta versão.", true)
        return
    if _creating and before_host.is_valid() and not bool(before_host.call()):
        _show_status("O mundo solo não foi salvo. Nenhuma sala foi aberta.", true)
        _submit.grab_focus()
        return

    _failed = false
    _attempt_status = ""
    _set_busy(true)
    var status: int
    if _creating:
        var message := "Criando sala na porta %d…" if world_id.is_empty() else "Reabrindo sala na porta %d…"
        _show_status(tr(message) % port)
        if host_only:
            status = publish_host.call(port, bind_address, player_limit)
        else:
            status = _game.call("host_lan_persistent", seed, port, bind_address, player_limit, world_id)
    else:
        _show_status(tr("Conectando a %s:%d…") % [address, port])
        status = _game.call("join_lan", address, port, _invite.text.strip_edges())
    if status != OK and not _failed:
        _set_busy(false)
        if host_only and status in [ERR_INVALID_DATA, ERR_FILE_CORRUPT, ERR_OUT_OF_MEMORY]:
            _show_status("Não foi possível compartilhar este terreno salvo. Nenhuma sala foi aberta.", true)
            _submit.grab_focus()
            return
        if not _creating and status == ERR_INVALID_DATA:
            _show_status("Convite inválido. Confira o código ou peça um novo ao anfitrião.", true)
            _invite.grab_focus()
            return
        # Ao retornar ERR_UNAVAILABLE, preserve a orientação do transporte
        # sobre a interface; não apresente um status genérico como sucesso.
        if status == ERR_UNAVAILABLE and (_attempt_status.begins_with("Selecione")
                or _attempt_status.begins_with("Conecte o Radmin VPN")):
            _show_status(_attempt_status, true)
        else:
            var message := "Não foi possível entrar na sala (%s)."
            if _creating:
                message = "Não foi possível criar a sala (%s)." if world_id.is_empty() else "Não foi possível reabrir a sala (%s)."
            _show_status(tr(message) % error_string(status), true)
        _submit.grab_focus()


func _close() -> void:
    if _closing:
        return
    _closing = true
    _invite.clear()
    if _busy and _game != null and _game.has_method("cancel_lan"):
        _game.call("cancel_lan")
    closed.emit()
    queue_free()
