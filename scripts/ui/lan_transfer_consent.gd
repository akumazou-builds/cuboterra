extends ConfirmationDialog
## Recipient-owned UI only. Never probes, connects, or writes settings.
## Callers must bind the signals to the current source session and offer lifetime.

signal consent_granted(address: String, port: int, invite: String)
signal consent_declined

const LanSession = preload("res://scripts/network/lan_session.gd")
const Invite = preload("res://scripts/network/lan_tls.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const MIN_PORT := 1024
const MAX_PORT := 65535

var _active := false
var _address: LineEdit
var _port: LineEdit
var _invite: LineEdit
var _feedback: Label


func _ready() -> void:
    hide()
    theme = UI.get_theme()
    process_mode = Node.PROCESS_MODE_ALWAYS
    transient = true
    exclusive = true
    dialog_hide_on_ok = false
    title = tr("Trocar de servidor LAN")
    ok_button_text = tr("Autorizar conexão")
    cancel_button_text = tr("Cancelar")
    get_ok_button().disabled = true

    var content := VBoxContainer.new()
    content.custom_minimum_size.x = 350
    content.size = Vector2(430, 340)
    content.add_theme_constant_override("separation", 8)
    add_child(content)

    var notice := Label.new()
    notice.text = tr("Use um convite que você já usou na sala de destino. O destino recebe o mesmo identificador do seu perfil LAN usado no acesso normal. O teu inventário e progresso atuais não são enviados.")
    notice.custom_minimum_size.x = 350
    notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    content.add_child(notice)
    _address = _add_field(content, tr("Endereço IPv4 do destino"), "26.0.0.1", 15)
    _port = _add_field(content, tr("Porta do destino"), "25565", 5)
    _invite = _add_field(content, tr("Convite LAN do destino"), "", Invite.MAX_INVITE_LENGTH)
    _invite.secret = true
    _feedback = Label.new()
    _feedback.custom_minimum_size.x = 350
    _feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _feedback.hide()
    content.add_child(_feedback)

    confirmed.connect(_on_confirmed)
    canceled.connect(dismiss)
    visibility_changed.connect(_on_visibility_changed)


func _add_field(content: VBoxContainer, caption: String, placeholder: String, limit: int) -> LineEdit:
    var label := Label.new()
    label.text = caption
    content.add_child(label)
    var field := LineEdit.new()
    field.placeholder_text = placeholder
    field.tooltip_text = caption
    field.max_length = limit
    field.text_changed.connect(_on_field_changed)
    content.add_child(field)
    return field


## Prefill an endpoint if known, but never accept an invite from the caller.
## A pending offer cannot be replaced while being presented.
func present(address: String = "", port: int = 0) -> Error:
    if not is_node_ready() or not is_inside_tree():
        return ERR_UNCONFIGURED
    if _active:
        return ERR_BUSY
    var candidate := address.strip_edges()
    if (not candidate.is_empty() and not LanSession.is_supported_address(candidate)) \
            or (port != 0 and (port < MIN_PORT or port > MAX_PORT)):
        return ERR_INVALID_PARAMETER
    _clear_fields()
    _address.text = candidate
    _port.text = str(port) if port != 0 else ""
    _active = true
    _update_button()
    popup_centered(Vector2i(460, 340))
    _focus_cancel.call_deferred()
    return OK


func dismiss() -> void:
    if not _active:
        return
    _deactivate()
    consent_declined.emit()


func _focus_cancel() -> void:
    if _active and visible:
        get_cancel_button().grab_focus()


func _on_visibility_changed() -> void:
    if _active and not visible:
        dismiss()


func _on_field_changed(_text: String) -> void:
    _feedback.hide()
    _update_button()


func _update_button() -> void:
    get_ok_button().disabled = not _active or _address.text.strip_edges().is_empty() \
        or _port.text.strip_edges().is_empty() or _invite.text.strip_edges().is_empty()


func _on_confirmed() -> void:
    if not _active or not visible or get_ok_button().disabled:
        return
    var address := _address.text.strip_edges()
    var raw_port := _port.text.strip_edges()
    var port := int(raw_port) if raw_port.is_valid_int() else 0
    var invite := _invite.text.strip_edges()
    if not LanSession.is_supported_address(address) or port < MIN_PORT or port > MAX_PORT or str(port) != raw_port:
        _feedback.text = tr("Informe um IPv4 LAN e uma porta entre 1024 e 65535.")
        _feedback.show()
        return
    if Invite.open_invite(invite).is_empty():
        _feedback.text = tr("Confira o convite LAN do destino.")
        _feedback.show()
        return
    _deactivate()
    consent_granted.emit(address, port, invite)


func _deactivate() -> void:
    _active = false
    _clear_fields()
    hide()


func _clear_fields() -> void:
    _address.clear()
    _port.clear()
    _invite.clear()
    _feedback.text = ""
    _feedback.hide()
    get_ok_button().disabled = true
