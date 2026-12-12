extends Control
## Menu de pausa: continuar, configurações, salvar e voltar ao menu, salvar e sair do jogo.

signal statistics_requested
signal resume_requested
signal save_menu_requested
signal save_quit_requested

const UI = preload("res://scripts/ui/ui_theme.gd")
const SettingsPanel = preload("res://scripts/ui/settings_panel.gd")

var _menu: PanelContainer = null
var _settings: PanelContainer = null


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    theme = UI.get_theme()
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    visible = false
    var dim := ColorRect.new()
    dim.color = Color(0.0, 0.0, 0.0, 0.6)
    dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(dim)
    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(center)
    _menu = PanelContainer.new()
    center.add_child(_menu)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 10)
    _menu.add_child(box)
    var title: Label = UI.label("Menu do jogo", 30, UI.AMBER)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(title)
    box.add_child(UI.spacer(6.0))
    var b_resume: Button = UI.button("Continuar", 320.0, 44.0)
    b_resume.pressed.connect(func() -> void: resume_requested.emit())
    box.add_child(b_resume)
    var graphics := UI.button("Gráficos",320.0,44.0)
    graphics.pressed.connect(func():
        _show_settings()
        _settings.tabs.current_tab = 0)
    box.add_child(graphics)
    var b_set: Button = UI.button("Configurações", 320.0, 44.0)
    b_set.pressed.connect(_show_settings)
    box.add_child(b_set)
    var b_stats: Button = UI.button("Estatísticas", 320, 44)
    b_stats.pressed.connect(func(): statistics_requested.emit())
    box.add_child(b_stats)
    var b_menu: Button = UI.button("Salvar e voltar ao menu principal", 320.0, 44.0)
    b_menu.pressed.connect(func() -> void: save_menu_requested.emit())
    box.add_child(b_menu)
    var b_quit: Button = UI.button("Salvar e sair do jogo", 320.0, 44.0)
    b_quit.pressed.connect(func() -> void: save_quit_requested.emit())
    box.add_child(b_quit)
    _settings = SettingsPanel.new()
    _settings.visible = false
    _settings.closed.connect(_show_menu)
    center.add_child(_settings)


func open() -> void:
    visible = true
    _show_menu()


func close() -> void:
    visible = false


func _show_menu() -> void:
    _settings.visible = false
    _menu.visible = true


func _show_settings() -> void:
    _menu.visible = false
    _settings.visible = true


func _unhandled_input(event: InputEvent) -> void:
    if visible and event.is_action_pressed("pause"):
        get_viewport().set_input_as_handled()
        if _settings.visible:
            _show_menu()
        else:
            resume_requested.emit()
