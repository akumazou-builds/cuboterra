extends Control
## Menu de pausa: continuar, configurações, salvar e voltar ao menu, salvar e sair do jogo.

signal difficulty_changed(level: int)
signal statistics_requested
signal skin_changed(profile: Dictionary)
var editor: Control
signal resume_requested
signal save_menu_requested
signal save_quit_requested

const Ids = preload("res://scripts/core/ids.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const SettingsPanel = preload("res://scripts/ui/settings_panel.gd")

var difficulty_option := OptionButton.new()
var lan_session_hint := ""
var lan_explore := false
var _menu: PanelContainer = null
var _settings: PanelContainer = null


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    theme = UI.get_theme()
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    visible = false
    var dim := ColorRect.new()
    dim.color = Color("#160e08a8")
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
    UI.banner(box,"Menu do jogo",0)
    if lan_explore:
        var session_note: Label = UI.label(tr(lan_session_hint), 16, UI.TEXT_DIM)
        session_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        session_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        session_note.custom_minimum_size.x = 310
        box.add_child(session_note)
        if multiplayer.is_server() and Lan.lan_build_enabled():
            var invite_button: Button = UI.button("Copiar convite individual", 320.0, 44.0)
            invite_button.pressed.connect(func() -> void:
                var code: String = Game.create_lan_invite()
                if code.is_empty():
                    session_note.text = tr(lan_session_hint) + "\n" + tr("Não foi possível gerar outro convite.")
                else:
                    DisplayServer.clipboard_set(code)
                    session_note.text = tr(lan_session_hint) + "\n" + tr("Convite copiado. Envie só à pessoa convidada.")
            )
            box.add_child(invite_button)
    box.add_child(UI.spacer(6.0))
    var b_resume: Button = UI.button("Continuar", 320.0, 44.0)
    UI.primary(b_resume)
    b_resume.pressed.connect(func() -> void: resume_requested.emit())
    box.add_child(b_resume)
    var row := HBoxContainer.new()
    row.add_child(UI.label("Dificuldade", 17, UI.TEXT_DIM))
    difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    for level in range(Ids.DIFFICULTY_NAMES.size()):
        difficulty_option.add_item(Ids.DIFFICULTY_NAMES[level], level)
    difficulty_option.item_selected.connect(func(level: int): difficulty_changed.emit(level))
    row.add_child(difficulty_option)
    box.add_child(row)
    row.visible = not lan_explore
    var appearance := UI.button("Personalizar personagem",320,44)
    appearance.pressed.connect(_edit_skin)
    box.add_child(appearance)
    appearance.visible = not lan_explore
    var b_set: Button = UI.button("Configurações", 320.0, 44.0)
    b_set.pressed.connect(_show_settings)
    box.add_child(b_set)
    var b_stats: Button = UI.button("Estatísticas", 320, 44)
    b_stats.pressed.connect(func(): statistics_requested.emit())
    box.add_child(b_stats)
    b_stats.visible = not lan_explore
    var b_menu: Button = UI.button("Sair da sessão LAN" if lan_explore else "Salvar e voltar ao menu principal", 320.0, 44.0)
    b_menu.pressed.connect(func() -> void: save_menu_requested.emit())
    box.add_child(b_menu)
    var b_quit: Button = UI.button("Sair do jogo" if lan_explore else "Salvar e sair do jogo", 320.0, 44.0)
    b_quit.pressed.connect(func() -> void: save_quit_requested.emit())
    box.add_child(b_quit)
    var actions := [b_resume,appearance,b_set,b_stats,b_menu,b_quit]
    var icons := [1,128,52,53,33,28]
    for i in actions.size():
        var button: Button = actions[i]
        button.focus_mode = Control.FOCUS_ALL
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
        button.icon = preload("res://scripts/voxel/texture_atlas.gd").icon(icons[i])
        button.add_theme_constant_override("h_separation",14)
    b_quit.add_theme_color_override("font_color",Color("#ffc199"))
    _settings = SettingsPanel.new()
    _settings.visible = false
    _settings.closed.connect(_show_menu)
    center.add_child(_settings)
    Settings.language_changed.connect(_refresh_locale)
    _refresh_locale()


func _refresh_locale() -> void:
    for level in Ids.DIFFICULTY_NAMES.size():
        difficulty_option.set_item_text(level, tr(Ids.DIFFICULTY_NAMES[level]))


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
        if is_instance_valid(editor):
            editor.cancel()
        elif _settings.visible:
            _show_menu()
        else:
            resume_requested.emit()

func _edit_skin() -> void:
    editor = preload("res://scripts/ui/skin_editor.gd").new()
    _menu.hide()
    editor.applied.connect(skin_changed.emit)
    editor.closed.connect(_show_menu)
    add_child(editor)
