extends AcceptDialog
## Conversa do clérigo/mago; apenas apresenta o estado e emite a escolha.

signal quest_accepted
signal book_selected(item_id: int)

const Items = preload("res://scripts/systems/item_database.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")

var _guide: Label
var _notice: Label
var _start: Button
var _protection: Button
var _renewal: Button
var _first_book := 0
var _second_book := 0


func _ready() -> void:
    name = "EnchantmentDialogue"
    theme = UI.get_theme()
    process_mode = Node.PROCESS_MODE_ALWAYS
    ok_button_text = tr("Fechar")
    var body := VBoxContainer.new()
    body.add_theme_constant_override("separation", 10)
    add_child(body)
    _guide = UI.label("", 17, UI.TEXT)
    _guide.custom_minimum_size.x = 390.0
    _guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    body.add_child(_guide)
    _start = UI.button(tr("Aceitar a missão"), 0.0, 38.0)
    _start.name = "AcceptQuest"
    _start.pressed.connect(func(): quest_accepted.emit())
    body.add_child(_start)
    _protection = UI.button("", 0.0, 38.0)
    _protection.name = "ChooseProtection"
    _protection.pressed.connect(func(): book_selected.emit(_first_book))
    body.add_child(_protection)
    _renewal = UI.button("", 0.0, 38.0)
    _renewal.name = "ChooseRenewal"
    _renewal.pressed.connect(func(): book_selected.emit(_second_book))
    body.add_child(_renewal)
    _notice = UI.label("", 15, UI.TEXT_DIM)
    _notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    body.add_child(_notice)


func show_state(active: bool, ready: bool, progress: int, total: int, description: String,
        first_book: int, second_book: int, first_available: bool, second_available: bool,
        wrong_teacher: String = "", notice: String = "", delivered: bool = false) -> void:
    _first_book = first_book
    _second_book = second_book
    var may_claim := ready and not delivered and wrong_teacher.is_empty()
    _start.visible = not active and not ready and not delivered and wrong_teacher.is_empty()
    _protection.visible = may_claim and first_book > 0
    _renewal.visible = may_claim and second_book > 0
    _protection.text = Items.item_name(first_book) if first_book > 0 else ""
    _renewal.text = Items.item_name(second_book) if second_book > 0 else ""
    _protection.disabled = not first_available
    _renewal.disabled = not second_available
    if delivered:
        _guide.text = tr("Seu livro está na mochila.")
    elif not wrong_teacher.is_empty():
        _guide.text = tr("Volte a quem ensina essa missão: %s.") % wrong_teacher
    elif ready:
        _guide.text = tr("Você concluiu a missão. Escolha um livro como recompensa.")
    elif active:
        _guide.text = tr("%s\nProgresso: %d/%d. Depois, volte a um especialista do mesmo tipo.") % [description, progress, total]
    else:
        _guide.text = description + "\n" + tr("Depois, volte a um especialista do mesmo tipo para escolher seu livro.")
    _notice.text = notice
    if _notice.text.is_empty() and may_claim and not first_available and not second_available:
        _notice.text = tr("Libere espaço na mochila para receber o livro. A recompensa fica guardada.")
    _notice.visible = not _notice.text.is_empty()
