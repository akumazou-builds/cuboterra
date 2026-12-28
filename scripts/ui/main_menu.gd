extends Node
## Menu principal: fundo 3D animado (mundo voxel gerado), jogar, criar mundo, mundos salvos,
## configurações e sair.

const Ids = preload("res://scripts/core/ids.gd")
const DefaultGameMode = preload("res://scripts/systems/command_default_gamemode.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const VoxelWorldScript = preload("res://scripts/voxel/voxel_world.gd")
const SkyScript = preload("res://scripts/systems/day_night_cycle.gd")
const TitleLogo = preload("res://scripts/ui/title_logo.gd")
const SettingsPanel = preload("res://scripts/ui/settings_panel.gd")

const BIOME_SIZES := ["Normal · ~32 chunks", "Expandido · ~64 chunks"]
const MENU_SEED := 121126
const GAME_VERSION := "0.1.5"
var _version_label: Label

var _world: Node3D = null
var _sky: Node3D = null
var _camera: Camera3D = null
var _env: Environment = null
var _angle: float = 0.0
var _center: Vector3 = Vector3.ZERO
var _cam_height: float = 60.0

var _root: Control = null
var _screens: Dictionary = {}
var _fade: ColorRect = null
var _toast: Label = null
var _toast_t: float = 0.0
var _lan_dialog: CanvasLayer
var _lan_button: Button

var _name_edit: LineEdit = null
var _seed_edit: LineEdit = null
var _seed_random: CheckBox = null
var _mode_opt: OptionButton = null
var _diff_opt: OptionButton = null
var _biomes: OptionButton
var _horizon: OptionButton
var _rd_slider: HSlider = null
var _rd_label: Label = null
var _world_list: VBoxContainer = null

var _dlg_delete: ConfirmationDialog = null
var _dlg_rename: ConfirmationDialog = null
var _rename_edit: LineEdit = null
var _dlg_info: AcceptDialog = null
var _pending_id: String = ""
var _info_seed_button: Button
var _info_seed_id := ""
var _seed_template: Dictionary = {}


func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
        Game.quit_game()


func _ready() -> void:
    # Somente o binário distribuído reinicia. A marca de tentativa impede
    # um ciclo se o driver fizer fallback para Compatibility.
    if Settings.ray_tracing and not OS.has_feature("editor") and DisplayServer.get_name()!="headless" \
            and RenderingServer.get_current_rendering_driver_name()!="vulkan" \
            and "--rt-attempt" not in OS.get_cmdline_user_args() and "--no-rt" not in OS.get_cmdline_user_args():
        set_process(false)
        OS.set_restart_on_exit(true,PackedStringArray(["--rendering-driver","vulkan","--rendering-method","forward_plus","--","--rt-attempt"]))
        get_tree().quit()
        return
    get_tree().auto_accept_quit = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().paused = false
    _build_backdrop()
    _build_ui()
    _show_screen("main")
    Settings.language_changed.connect(_refresh_locale)
    _refresh_locale()
    if not Game.lan_menu_notice.is_empty():
        _toast_msg(Game.lan_menu_notice)
        Game.lan_menu_notice = ""
    var tw: Tween = _fade.create_tween()
    tw.tween_property(_fade, "color:a", 0.0, 1.4)
    tw.tween_callback(_fade.hide)


# ------------------------------------------------------------------ fundo 3D

func _build_backdrop() -> void:
    _env = Environment.new()
    _env.background_mode = Environment.BG_COLOR
    _env.background_color = Color(0.5, 0.72, 0.96)
    var we := WorldEnvironment.new()
    we.environment = _env
    add_child(we)
    _world = VoxelWorldScript.new()
    add_child(_world)
    _world.living = true
    _world.setup(MENU_SEED, "", 5, true)
    _center = Vector3(12.0,69.0,-4.0)
    _cam_height = 92.0
    _camera = Camera3D.new()
    add_child(_camera)
    _camera.fov = 65.0
    _camera.far = 400.0
    _camera.current = true
    _sky = SkyScript.new()
    add_child(_sky)
    _sky.time_of_day = 0.36
    _sky.day_length = 900.0
    _sky.setup(_world, _camera, _env)


func _process(delta: float) -> void:
    _angle += delta * 0.045
    var r: float = 36.0
    var pos := Vector3(_center.x + cos(_angle) * r, _cam_height + sin(_angle * 0.7) * 3.0, _center.z + sin(_angle) * r)
    _camera.global_position = pos
    _camera.look_at(_center + Vector3(0.0, 2.0, 0.0), Vector3.UP)
    _world.focus = pos
    if _toast_t > 0.0:
        _toast_t -= delta
        _toast.modulate.a = clampf(_toast_t, 0.0, 1.0)


# ------------------------------------------------------------------ interface

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    _root = Control.new()
    _root.theme = UI.get_theme()
    _root.set_anchors_preset(Control.PRESET_FULL_RECT)
    layer.add_child(_root)
    var grad := Gradient.new()
    grad.colors = PackedColorArray([Color(0.095, 0.056, 0.035, 0.9), Color(0.095, 0.056, 0.035, 0.0)])
    grad.offsets = PackedFloat32Array([0.0, 1.0])
    var gt := GradientTexture2D.new()
    gt.gradient = grad
    gt.fill_from = Vector2(0.0, 0.0)
    gt.fill_to = Vector2(1.0, 0.0)
    gt.width = 512
    gt.height = 8
    var shade := TextureRect.new()
    shade.texture = gt
    shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    shade.stretch_mode = TextureRect.STRETCH_SCALE
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    shade.anchor_left = 0.0
    shade.anchor_right = 0.66
    shade.anchor_top = 0.0
    shade.anchor_bottom = 1.0
    _root.add_child(shade)
    _screens["main"] = _build_main()
    _screens["create"] = _build_create()
    _screens["worlds"] = _build_worlds()
    _screens["settings"] = _build_settings()
    for k in _screens:
        _root.add_child(_screens[k])
    _root.resized.connect(_fit_screens)
    _fit_screens.call_deferred()
    _version_label = UI.outlined(UI.label("",13,UI.TEXT_DIM),4)
    UI.place(_version_label,0.0,1.0,16.0,-30.0,400.0,-8.0)
    _root.add_child(_version_label)
    _toast = UI.outlined(UI.label("", 18, UI.AMBER), 6)
    _toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(_toast, 0.5, 1.0, -400.0, -70.0, 400.0, -40.0)
    _toast.modulate.a = 0.0
    _root.add_child(_toast)
    _dlg_delete = ConfirmationDialog.new()
    _dlg_delete.title = "Excluir mundo"
    _dlg_delete.ok_button_text = "Excluir"
    _dlg_delete.cancel_button_text = "Cancelar"
    _dlg_delete.theme = UI.get_theme()
    _dlg_delete.confirmed.connect(_on_delete_confirmed)
    _root.add_child(_dlg_delete)
    _dlg_rename = ConfirmationDialog.new()
    _dlg_rename.title = "Renomear mundo"
    _dlg_rename.ok_button_text = "Renomear"
    _dlg_rename.cancel_button_text = "Cancelar"
    _dlg_rename.theme = UI.get_theme()
    _rename_edit = LineEdit.new()
    _rename_edit.custom_minimum_size = Vector2(320.0, 34.0)
    _dlg_rename.add_child(_rename_edit)
    _dlg_rename.register_text_enter(_rename_edit)
    _dlg_rename.confirmed.connect(_on_rename_confirmed)
    _root.add_child(_dlg_rename)
    _dlg_info = AcceptDialog.new()
    _dlg_info.title = "Informações do mundo"
    _dlg_info.ok_button_text = "Fechar"
    _dlg_info.theme = UI.get_theme()
    _root.add_child(_dlg_info)
    _info_seed_button = _dlg_info.add_button(tr("Novo mundo com esta semente"), true, &"new_world_with_seed")
    _info_seed_button.hide()
    _dlg_info.custom_action.connect(_prepare_world_from_seed)
    _fade = ColorRect.new()
    _fade.color = Color(0.0, 0.0, 0.0, 1.0)
    _fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _fade.set_anchors_preset(Control.PRESET_FULL_RECT)
    _root.add_child(_fade)


func _refresh_locale() -> void:
    _version_label.text = "Cuboterra %s · %s" % [GAME_VERSION,tr("Os Reinos Sob a Terra")]
    for index in Ids.MODE_NAMES.size():
        _mode_opt.set_item_text(index, tr(Ids.MODE_NAMES[index]))
    for index in Ids.DIFFICULTY_NAMES.size():
        _diff_opt.set_item_text(index, tr(Ids.DIFFICULTY_NAMES[index]))
    for index in BIOME_SIZES.size():
        _biomes.set_item_text(index, tr(BIOME_SIZES[index]))
    for i in Settings.HORIZON_MODES.size():
        _horizon.set_item_text(i,tr(Settings.HORIZON_MODES[i]))
    _rd_label.text = tr("%d chunks") % int(_rd_slider.value)
    _dlg_delete.title = tr("Excluir mundo")
    _dlg_delete.get_ok_button().text = tr("Excluir")
    _dlg_delete.get_cancel_button().text = tr("Cancelar")
    _dlg_rename.title = tr("Renomear mundo")
    _dlg_rename.get_ok_button().text = tr("Renomear")
    _dlg_rename.get_cancel_button().text = tr("Cancelar")
    _dlg_info.title = tr("Informações do mundo")
    _dlg_info.get_ok_button().text = tr("Fechar")
    _info_seed_button.text = tr("Novo mundo com esta semente")
    if _screens["worlds"].visible:
        _refresh_worlds()


func _fit_screens() -> void:
    for key in ["main","worlds","create"]:
        var panel: Control = _screens[key]
        var room := _root.size-Vector2(50,60)
        var fit := minf(1.0,minf(room.x/panel.size.x,room.y/panel.size.y))
        panel.scale = Vector2.ONE*fit
        panel.position = Vector2(minf(90,(_root.size.x-panel.size.x*fit)*.5),(_root.size.y-panel.size.y*fit)*.5).round()


func _show_screen(screen_name: String) -> void:
    if screen_name == "create":
        _horizon.select(int(Settings.extended_horizon))
    else:
        _restore_create_draft()
    for k in _screens:
        _screens[k].visible = (k == screen_name)
    if screen_name == "worlds":
        _refresh_worlds()
    _fit_screens.call_deferred()


func _toast_msg(text: String) -> void:
    _toast.text = tr(text)
    _toast.modulate.a = 1.0
    _toast_t = 4.0


func _menu_button(text: String, cb: Callable) -> Button:
    var b: Button = UI.button(text, 340.0, 50.0)
    b.add_theme_font_size_override("font_size", 20)
    b.focus_mode = Control.FOCUS_ALL
    b.alignment = HORIZONTAL_ALIGNMENT_LEFT
    var glyphs := {"Jogar":0,"Multiplayer local":55,"Personalizar personagem":128,"Configurações":52,"Sair":33}
    b.icon = preload("res://scripts/voxel/texture_atlas.gd").icon(glyphs.get(text,0))
    b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    b.add_theme_constant_override("h_separation",16)
    if text=="Jogar":
        UI.primary(b)
    b.pressed.connect(cb)
    b.pressed.connect(func() -> void: Sfx.play("click", -4.0))
    return b


func _build_main() -> Control:
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 12)
    UI.place(box, 0.0, 0.5, 90.0, -235.0, 600.0, 235.0)
    box.add_child(TitleLogo.new())
    var sub: Label = UI.outlined(UI.label("O que espreita abaixo de nós?", 23, UI.AMBER), 4)
    box.add_child(sub)
    box.add_child(UI.spacer(22.0))
    box.add_child(_menu_button("Jogar", _on_play))
    _lan_button = _menu_button("Multiplayer local", _open_lan_dialog)
    _lan_button.focus_mode = Control.FOCUS_ALL
    box.add_child(_lan_button)
    box.add_child(_menu_button("Personalizar personagem", _edit_skin))
    box.add_child(_menu_button("Configurações", func() -> void: _show_screen("settings")))
    box.add_child(_menu_button("Sair", Game.quit_game))
    return box


func _open_lan_dialog() -> void:
    if is_instance_valid(_lan_dialog):
        return
    _lan_dialog = preload("res://scripts/ui/lan_dialog.gd").new()
    _lan_dialog.tree_exited.connect(_return_lan_focus)
    add_child(_lan_dialog)


func _return_lan_focus() -> void:
    if is_inside_tree() and is_instance_valid(_lan_button):
        _lan_button.grab_focus.call_deferred()


func _on_play() -> void:
    _show_screen("worlds")


func _start(id: String) -> void:
    Sfx.play("open", -4.0)
    if not Game.start_world(id):
        _toast_msg("Não foi possível abrir este mundo.")


# ------------------------------------------------------------------ criar mundo

func _row(parent: Control, text: String, control: Control) -> void:
    var h := HBoxContainer.new()
    h.add_theme_constant_override("separation", 14)
    var l: Label = UI.label(text, 17, UI.TEXT)
    l.custom_minimum_size.x = 200.0
    h.add_child(l)
    control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    h.add_child(control)
    parent.add_child(h)


func _build_create() -> Control:
    var panel := PanelContainer.new()
    UI.place(panel, 0.0, 0.5, 90.0, -270.0, 680.0, 270.0)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 12)
    panel.add_child(box)
    UI.banner(box,"Criar mundo",0)
    _name_edit = LineEdit.new()
    _name_edit.placeholder_text = "Novo mundo"
    _name_edit.max_length = 32
    _row(box, "Nome do mundo", _name_edit)
    _seed_edit = LineEdit.new()
    _seed_edit.placeholder_text = "número ou texto"
    _seed_edit.editable = false
    _row(box, "Semente", _seed_edit)
    _seed_random = CheckBox.new()
    _seed_random.text = "Semente aleatória"
    _seed_random.button_pressed = true
    _seed_random.focus_mode = Control.FOCUS_NONE
    _seed_random.toggled.connect(func(on: bool) -> void: _seed_edit.editable = not on)
    box.add_child(_seed_random)
    _mode_opt = OptionButton.new()
    for i in range(Ids.MODE_NAMES.size()):
        _mode_opt.add_item(Ids.MODE_NAMES[i], i)
    _mode_opt.focus_mode = Control.FOCUS_NONE
    _row(box, "Modo de jogo", _mode_opt)
    _biomes = OptionButton.new()
    for label in BIOME_SIZES:
        _biomes.add_item(label)
    _row(box, "Tamanho dos biomas", _biomes)
    _mode_opt.item_selected.connect(_refresh_biome_option)
    _refresh_biome_option(_mode_opt.selected)
    _diff_opt = OptionButton.new()
    for j in range(Ids.DIFFICULTY_NAMES.size()):
        _diff_opt.add_item(Ids.DIFFICULTY_NAMES[j], j)
    _diff_opt.select(2)
    _diff_opt.focus_mode = Control.FOCUS_NONE
    _row(box, "Dificuldade", _diff_opt)
    var rd := HBoxContainer.new()
    _rd_slider = HSlider.new()
    _rd_slider.min_value = 2.0
    _rd_slider.max_value = 16.0
    _rd_slider.step = 1.0
    _rd_slider.value = float(Settings.render_distance)
    _rd_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _rd_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    _rd_slider.custom_minimum_size = Vector2(160.0, 22.0)
    _rd_slider.focus_mode = Control.FOCUS_NONE
    _rd_label = UI.label(tr("%d chunks") % int(_rd_slider.value), 16, UI.AMBER)
    _rd_label.custom_minimum_size.x = 90.0
    _rd_slider.value_changed.connect(func(v: float) -> void: _rd_label.text = tr("%d chunks") % int(v))
    rd.add_child(_rd_slider)
    rd.add_child(_rd_label)
    _row(box, "Distância ativa (chunks)", rd)
    _horizon = OptionButton.new()
    _horizon.name = "HorizonMode"
    for mode in Settings.HORIZON_MODES:
        _horizon.add_item(tr(mode))
    _horizon.select(int(Settings.extended_horizon))
    _row(box, "Alcance do horizonte", _horizon)
    box.add_child(UI.spacer(8.0))
    var btns := HBoxContainer.new()
    btns.add_theme_constant_override("separation", 14)
    var ok: Button = UI.button("Criar mundo", 220.0, 46.0)
    UI.primary(ok)
    ok.pressed.connect(_on_create_confirm)
    btns.add_child(ok)
    var back: Button = UI.button("Voltar", 160.0, 46.0)
    back.pressed.connect(func() -> void: _show_screen("worlds"))
    btns.add_child(back)
    box.add_child(btns)
    return panel


func _refresh_biome_option(mode: int) -> void:
    _biomes.get_parent().visible = mode == Ids.MODE_HG


func _on_create_confirm() -> void:
    var wname: String = _name_edit.text.strip_edges()
    if wname == "":
        wname = tr("Novo mundo")
    var seed_text: String = _seed_edit.text.strip_edges()
    var seed_value: int = 0
    if _seed_random.button_pressed or seed_text == "":
        seed_value = randi() % 2147483647
    elif seed_text.is_valid_int():
        seed_value = seed_text.to_int()
    else:
        seed_value = seed_text.hash()
    if not _seed_template.is_empty() and not _seed_random.button_pressed and seed_text == str(_seed_template.seed):
        seed_value = int(_seed_template.seed)
    else:
        seed_value = absi(seed_value) % 2147483647
    var id: String = SaveManager.create_world(wname, seed_value, _mode_opt.selected, _diff_opt.selected, int(_rd_slider.value), 2.0 if _mode_opt.selected == Ids.MODE_HG and _biomes.selected == 1 else 1.0)
    if id == "":
        _toast_msg("Não foi possível criar o mundo (verifique o espaço em disco).")
        return
    if Settings.extended_horizon != (_horizon.selected == 1):
        Settings.extended_horizon = _horizon.selected == 1
        Settings.apply_and_save()
    _start(id)


# ------------------------------------------------------------------ mundos salvos

func _build_worlds() -> Control:
    var panel := PanelContainer.new()
    UI.place(panel, 0.0, 0.5, 90.0, -290.0, 830.0, 290.0)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 12)
    panel.add_child(box)
    var header := HBoxContainer.new()
    box.add_child(header)
    var title := UI.label("Jogar", 30, UI.AMBER)
    UI.heading(header,title,0)
    var create := UI.button("Criar mundo", 200.0, 44.0)
    UI.primary(create)
    create.pressed.connect(func(): _show_screen("create"))
    header.add_child(create)
    box.add_child(UI.label("Mundos salvos", 17, UI.TEXT_DIM))
    var sc := ScrollContainer.new()
    sc.custom_minimum_size = Vector2(700.0, 356.0)
    sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    box.add_child(sc)
    _world_list = VBoxContainer.new()
    _world_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _world_list.add_theme_constant_override("separation", 10)
    sc.add_child(_world_list)
    var back: Button = UI.button("Voltar", 160.0, 44.0)
    back.pressed.connect(func() -> void: _show_screen("main"))
    box.add_child(back)
    return panel


func _refresh_worlds() -> void:
    for c in _world_list.get_children():
        _world_list.remove_child(c)
        c.queue_free()
    var worlds: Array = SaveManager.list_worlds()
    if worlds.is_empty():
        _world_list.add_child(UI.label("Nenhum mundo salvo ainda. Use \"Criar mundo\" para começar.", 17, UI.TEXT_DIM))
        return
    for w in worlds:
        _world_list.add_child(_world_card(w))


func _world_name_label(value: String, font_size: int, color: Color) -> Label:
    var label := UI.label(value, font_size, color)
    label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    label.tooltip_text = value
    return label


func _world_card(w: Dictionary) -> Control:
    var id: String = w["id"]
    var card := PanelContainer.new()
    card.add_theme_stylebox_override("panel", UI.box(Color(0.10, 0.16, 0.20, 0.98), UI.BORDER, 2, 12))
    var h := HBoxContainer.new()
    h.add_theme_constant_override("separation", 14)
    card.add_child(h)
    var info := VBoxContainer.new()
    info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    h.add_child(info)
    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 6)
    grid.add_theme_constant_override("v_separation", 6)
    h.add_child(grid)
    if w.has("error"):
        info.add_child(_world_name_label(str(w["name"]), 20, UI.DANGER))
        var e: Label = UI.label(tr(str(w["error"])), 14, UI.TEXT_DIM)
        e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        e.custom_minimum_size.x = 340.0
        info.add_child(e)
    else:
        var mode: int = clampi(int(w.get("mode", 0)), 0, Ids.MODE_NAMES.size() - 1)
        var diff: int = Ids.world_difficulty(w)
        info.add_child(_world_name_label(str(w["name"]), 21, UI.AMBER))
        info.add_child(UI.label(tr("Semente: %d · %s · %s") % [int(w["seed"]), tr(Ids.MODE_NAMES[mode]), tr(Ids.DIFFICULTY_NAMES[diff])], 14, UI.TEXT_DIM))
        info.add_child(UI.label(tr("Criado em %s · Última sessão: %s") % [UI.format_date(int(w.get("created", 0))), UI.format_date(int(w.get("last_played", 0)))], 14, UI.TEXT_DIM))
        info.add_child(UI.label(tr("Tempo de jogo: %s") % UI.format_duration(float(w.get("play_time", 0.0))), 14, UI.TEXT_DIM))
        var b_play: Button = UI.button("Jogar", 110.0, 34.0)
        b_play.pressed.connect(_start.bind(id))
        grid.add_child(b_play)
        var b_ren: Button = UI.button("Renomear", 110.0, 34.0)
        b_ren.pressed.connect(_ask_rename.bind(id, str(w["name"])))
        grid.add_child(b_ren)
        var b_info: Button = UI.button("Informações", 110.0, 34.0)
        b_info.pressed.connect(_show_info.bind(w))
        grid.add_child(b_info)
    var b_del: Button = UI.button("Excluir", 110.0, 34.0)
    b_del.pressed.connect(_ask_delete.bind(id, str(w["name"])))
    grid.add_child(b_del)
    return card


func _ask_delete(id: String, world_name: String) -> void:
    _pending_id = id
    _dlg_delete.dialog_text = tr("Excluir o mundo \"%s\"?\nTodo o progresso será apagado e esta ação não pode ser desfeita.") % world_name
    _dlg_delete.popup_centered()


func _on_delete_confirmed() -> void:
    if _pending_id != "":
        SaveManager.delete_world(_pending_id)
        _pending_id = ""
        _refresh_worlds()
        _toast_msg("Mundo excluído.")


func _ask_rename(id: String, world_name: String) -> void:
    _pending_id = id
    _rename_edit.text = world_name
    _dlg_rename.popup_centered()
    _rename_edit.grab_focus()
    _rename_edit.select_all()


func _on_rename_confirmed() -> void:
    if _pending_id != "":
        if SaveManager.rename_world(_pending_id, _rename_edit.text):
            _toast_msg("Mundo renomeado.")
        else:
            _toast_msg("Nome inválido.")
        _pending_id = ""
        _refresh_worlds()


func _show_info(w: Dictionary) -> void:
    var id: String = w["id"]
    var mode: int = clampi(int(w.get("mode", 0)), 0, Ids.MODE_NAMES.size() - 1)
    var diff: int = Ids.world_difficulty(w)
    var kb: float = float(SaveManager.world_size_bytes(id)) / 1024.0
    var t: String = tr("Nome: %s\nSemente: %d\nModo: %s\nDificuldade: %s\n") % [str(w["name"]), int(w["seed"]), tr(Ids.MODE_NAMES[mode]), tr(Ids.DIFFICULTY_NAMES[diff])]
    t += tr("Distância ativa (chunks)") + " · " + str(int(w.get("render_distance",6))) + "\n"
    if int(w.get("living_layout",0)) == 1:
        t += tr("Alcance do horizonte") + " · " + tr(Settings.HORIZON_MODES[int(Settings.extended_horizon)]) + "\n"
    t += tr("Criado em: %s\nÚltima sessão: %s\nTempo de jogo: %s\n") % [UI.format_date(int(w.get("created", 0))), UI.format_date(int(w.get("last_played", 0))), UI.format_duration(float(w.get("play_time", 0.0)))]
    t += tr("Tamanho em disco: %.0f KB\nPasta: %s") % [kb, ProjectSettings.globalize_path(SaveManager.world_path(id))]
    var suggested: int = DefaultGameMode.for_seed_template(w)
    _info_seed_id = id if suggested != DefaultGameMode.NO_MODE and not id.begins_with(":") else ""
    _info_seed_button.visible = not _info_seed_id.is_empty()
    if _info_seed_button.visible:
        t += "\n\n" + tr("Modo sugerido para um mundo novo com esta semente: %s. O progresso não será copiado.") % tr(Ids.MODE_NAMES[suggested])
    _dlg_info.dialog_text = t
    _dlg_info.popup_centered()


func _prepare_world_from_seed(action: StringName) -> void:
    if action != &"new_world_with_seed" or _info_seed_id.is_empty():
        return
    var saved: Dictionary = SaveManager.load_meta(_info_seed_id)
    _info_seed_id = ""
    var suggested: int = DefaultGameMode.for_seed_template(saved)
    if suggested == DefaultGameMode.NO_MODE:
        _dlg_info.hide()
        _refresh_worlds()
        return
    _seed_template = {"seed": int(saved["seed"]), "original_text": _seed_edit.text,
        "random": _seed_random.button_pressed, "mode": _mode_opt.selected, "biomes": _biomes.selected}
    _seed_random.button_pressed = false
    _seed_edit.text = str(_seed_template.seed)
    _mode_opt.select(suggested)
    _refresh_biome_option(suggested)
    _biomes.select(1 if float(saved.get("biome_scale", 1.0)) >= 1.5 else 0)
    _dlg_info.hide()
    _show_screen("create")


func _restore_create_draft() -> void:
    if _seed_template.is_empty():
        return
    _seed_random.button_pressed = _seed_template.random
    _seed_edit.text = _seed_template.original_text
    _mode_opt.select(_seed_template.mode)
    _refresh_biome_option(_seed_template.mode)
    _biomes.select(_seed_template.biomes)
    _seed_template.clear()


# ------------------------------------------------------------------ configurações

func _build_settings() -> Control:
    var sp: PanelContainer = SettingsPanel.new()
    sp.grow_horizontal = Control.GROW_DIRECTION_BOTH
    sp.grow_vertical = Control.GROW_DIRECTION_BOTH
    sp.closed.connect(func() -> void: _show_screen("main"))
    return sp

func _edit_skin() -> void:
    var editor := preload("res://scripts/ui/skin_editor.gd").new()
    _show_screen("")
    editor.closed.connect(func(): _show_screen("main"))
    _root.add_child(editor)
