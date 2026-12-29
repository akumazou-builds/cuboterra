extends PanelContainer
## Painel de configurações (vídeo, controles, áudio e jogo). Reutilizado no menu principal e no menu de pausa.

signal closed

const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Localization = preload("res://scripts/core/localization.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")

var _rebind_action: String = ""
var _rebind_button: Button = null
var _key_buttons: Dictionary = {}
var tabs: TabContainer
const Layout = preload("res://scripts/core/window_layout.gd")
var _res_values: Array[Vector2i] = []
var _monitor: OptionButton
var _resolution: OptionButton
var _size_label: Label
var _display_key: Array = []
var _refresh_in := 0.0
var _tab_labels: Array[String] = []
var _translated_options: Array = []
var _language_picker: OptionButton
var _effect_switches := {}
var _preset_buttons: Array[Button] = []


func _ready() -> void:
    theme = UI.get_theme()
    get_viewport().size_changed.connect(_resize_panel)
    _resize_panel()
    var root := VBoxContainer.new()
    root.add_theme_constant_override("separation", 10)
    add_child(root)
    var header := HBoxContainer.new()
    root.add_child(header)
    UI.heading(header,UI.label("Configurações",26),52)
    var back := UI.button("Voltar",124,40)
    back.pressed.connect(_on_back)
    header.add_child(back)
    tabs = TabContainer.new()
    tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
    root.add_child(tabs)
    var graphics := _page(tabs,"Gráficos")
    _build_video(graphics)
    _build_visual(graphics)
    _build_controls(_page(tabs, "Controles"))
    _build_interface(_page(tabs, "Interface"))
    _build_audio(_page(tabs, "Áudio"))
    _build_game(_page(tabs, "Jogo"))
    _build_effects(_page(tabs, "Efeitos"))
    # A captura pertence somente à aba de controles visível.
    tabs.tab_changed.connect(func(_index: int) -> void: _cancel_rebind())
    visibility_changed.connect(_cancel_rebind)
    visibility_changed.connect(_watch_displays)
    _watch_displays()
    Settings.language_changed.connect(_refresh_locale)
    _refresh_locale()


func _resize_panel() -> void:
    var viewport := get_viewport_rect().size
    custom_minimum_size = (viewport-Vector2(36,32)).clamp(Vector2(660,360),Vector2(980,654))
    if not get_parent() is Container:
        size = custom_minimum_size
        position = ((viewport-size)*.5).round()


func _refresh_locale() -> void:
    for index in _tab_labels.size():
        tabs.set_tab_title(index, tr(_tab_labels[index]))
    for entry in _translated_options:
        var option: OptionButton = entry[0]
        var values: Array = entry[1]
        for index in values.size():
            option.set_item_text(index, tr(str(values[index])))
    _language_picker.select(Localization.LOCALES.find(Settings.locale))
    _refresh_displays(true)


func _on_back() -> void:
    Settings.save_settings()
    _cancel_rebind()
    closed.emit()


func _page(tabs: TabContainer, title: String) -> VBoxContainer:
    var sc := ScrollContainer.new()
    sc.name = "Page%d" % _tab_labels.size()
    _tab_labels.append(title)
    sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    var box := VBoxContainer.new()
    box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    box.add_theme_constant_override("separation", 4)
    sc.follow_focus = true
    sc.add_child(box)
    tabs.add_child(sc)
    return box


func _row(parent: Control, text: String, control: Control) -> void:
    var band := PanelContainer.new()
    var tone := Color("#382f23") if parent.get_child_count()%2==0 else Color("#30291f")
    var fill := UI.box(tone,tone,0,5)
    fill.content_margin_left = 14
    fill.content_margin_right = 14
    band.add_theme_stylebox_override("panel",fill)
    parent.add_child(band)
    var h := HBoxContainer.new()
    band.add_child(h)
    h.add_theme_constant_override("separation", 14)
    var l: Label = UI.label(text, 16, UI.CREAM)
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    h.add_child(l)
    if control is CheckButton:
        control.size_flags_horizontal = Control.SIZE_SHRINK_END
    else:
        control.custom_minimum_size.x = 288
    if control is OptionButton:
        control.fit_to_longest_item = false
        control.clip_text = true
        control.add_theme_font_size_override("font_size",15)
    control.accessibility_name = tr(text)
    h.add_child(control)


func _note(parent: Control, text: String) -> void:
    var n: Label = UI.label(text, 14, UI.MUTED)
    n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    n.custom_minimum_size = Vector2(480,24)
    parent.add_child(n)


## Controle deslizante ligado a uma propriedade numérica do autoload Settings.
func _slider(prop: String, min_v: float, max_v: float, step: float, fmt: String, as_int: bool = false) -> Control:
    var h := HBoxContainer.new()
    var s := HSlider.new()
    s.min_value = min_v
    s.max_value = max_v
    s.step = step
    s.value = float(Settings.get(prop))
    s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    s.custom_minimum_size = Vector2(170.0, 22.0)
    s.focus_mode = Control.FOCUS_ALL
    var l: Label = UI.label(fmt % s.value, 16, UI.AMBER)
    l.custom_minimum_size.x = 64.0
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    s.value_changed.connect(_on_slider_changed.bind(prop, as_int, fmt, l))
    h.add_child(s)
    h.add_child(l)
    return h


func _on_slider_changed(v: float, prop: String, as_int: bool, fmt: String, lbl: Label) -> void:
    lbl.text = fmt % v
    if as_int:
        Settings.set(prop, int(v))
    else:
        Settings.set(prop, v)
    Settings.apply_and_save()


func _option(items: Array, selected: int, handler: Callable, translate_items: bool = true) -> OptionButton:
    var o := OptionButton.new()
    for i in range(items.size()):
        o.add_item(str(items[i]), i)
    if translate_items:
        _translated_options.append([o, items])
    else:
        o.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    o.select(selected)
    o.focus_mode = Control.FOCUS_ALL
    o.item_selected.connect(handler)
    return o


## Caixa de seleção ligada a uma propriedade booleana do autoload Settings.
func _check(prop: String) -> CheckButton:
    var c := CheckButton.new()
    c.button_pressed = bool(Settings.get(prop))
    c.focus_mode = Control.FOCUS_ALL
    c.toggled.connect(_on_check_toggled.bind(prop))
    return c


func _on_check_toggled(v: bool, prop: String) -> void:
    Settings.set(prop, v)
    if _effect_switches.has(prop):
        _highlight_preset()
    Settings.apply_and_save()


func _build_effects(box: VBoxContainer) -> void:
    box.add_theme_constant_override("separation", 6)
    var presets := HBoxContainer.new()
    presets.add_theme_constant_override("separation", 10)
    box.add_child(presets)
    var names := ["Mais FPS", "Padrão", "Mais detalhes"]
    for index in names.size():
        var choice := UI.button(names[index], 0, 38)
        choice.toggle_mode = true
        _preset_buttons.append(choice)
        choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        choice.pressed.connect(_apply_effect_preset.bind(index))
        presets.add_child(choice)
    var groups := box
    _effect_group(groups, "Paisagem", {
        "transparent_leaves": "Folhas com transparência",
        "canopy_light": "Luz entre as folhas",
        "detailed_horizon": "Horizonte detalhado",
        "show_clouds": "Nuvens",
        "water_reflections": "Reflexos na água",
        "weather_particles": "Partículas de chuva e neve",
        "birds_pollen": "Pássaros e pólen",
        "coast_animals": "Tartarugas e peixes",
        "sky_lanterns": "Lanternas da enseada",
    })
    _effect_group(groups, "Animações", {
        "leaf_wind": "Vento nas copas",
        "animate_water": "Ondas na água",
        "animate_hands": "Mãos em primeira pessoa",
        "animate_animals": "Gestos dos animais",
        "mill_sails": "Pás do moinho",
        "animate_drops": "Giro e flutuação dos itens",
        "living_particles": "Borboletas e vaga-lumes",
    })
    # RT é opt-in, independente dos perfis de animação.
    var ray := _check("ray_tracing")
    ray.name = "RayTracing"
    _row(box,"Ray tracing na GPU · Vulkan",ray)
    if RenderingServer.get_current_rendering_driver_name() != "vulkan":
        _note(box,"Vulkan indisponível. Sem RT. Desative para usar reflexos comuns." if "--rt-attempt" in OS.get_cmdline_user_args() else "RT inativo no OpenGL. Ative e reabra o jogo para iniciar em Vulkan.")
    elif not preload("res://scripts/voxel/ray_shadows.gd").supported():
        ray.disabled = not Settings.ray_tracing
        _note(box,"Ray tracing indisponível nesta placa ou driver. Desative para usar os reflexos comuns.")
    else:
        _note(box,"Vulkan · %s · Sombras e reflexos do terreno na água por raios. Sem reflexos de tela." % RenderingServer.get_video_adapter_name())
    _note(box, "Escolha um perfil ou ajuste cada efeito. A resolução, a distância ativa e o limite de FPS ficam como estão.")
    _note(box, "Os avisos de ataque continuam visíveis. As folhas e o horizonte podem levar alguns segundos para atualizar.")
    _highlight_preset()


func _effect_group(box: VBoxContainer, title: String, labels: Dictionary) -> void:
    box.add_child(UI.label(title,18,UI.MOSS))
    for prop: String in labels:
        var toggle := _check(prop)
        toggle.name = prop
        toggle.add_theme_font_size_override("font_size", 15)
        _effect_switches[prop] = toggle
        _row(box,labels[prop],toggle)


func _profile_value(index: int, prop: String) -> bool:
    return Settings.EFFECT_DEFAULTS[prop] if index == 1 else index == 2


func _highlight_preset() -> void:
    for index in _preset_buttons.size():
        var matches := true
        for prop: String in _effect_switches:
            if Settings.get(prop) != _profile_value(index, prop):
                matches = false
                break
        _preset_buttons[index].set_pressed_no_signal(matches)


func _apply_effect_preset(index: int) -> void:
    for prop: String in _effect_switches:
        var on := _profile_value(index, prop)
        Settings.set(prop, on)
        _effect_switches[prop].set_pressed_no_signal(on)
    _highlight_preset()
    Settings.apply_and_save()


func _watch_displays() -> void:
    set_process(is_visible_in_tree() and DisplayServer.get_name()!="headless")
    if is_processing():
        _refresh_displays(true)


func _process(delta: float) -> void:
    _refresh_in -= delta
    if _refresh_in <= 0 and tabs.current_tab==0:
        _refresh_in = .4
        _refresh_displays()


func _refresh_displays(force := false) -> void:
    if _monitor.get_popup().visible or _resolution.get_popup().visible:
        return
    var screen := Layout.current()
    var count := DisplayServer.get_screen_count()
    var displays: Array[Rect2i] = []
    for i in count:
        displays.append(Layout.bounds(i))
    var primary := DisplayServer.get_primary_screen()
    var key := [displays,screen,primary,DisplayServer.window_get_size(),DisplayServer.window_get_mode(),Settings.resolution]
    if not force and _display_key==key:
        return
    _display_key = key
    _monitor.clear()
    for i in count:
        var size := displays[i].size
        var label := "%d   ·   %d × %d" % [i+1,size.x,size.y]
        if i==primary:
            label += "   ·   "+tr("Principal")
        elif primary>=0 and primary<count:
            var offset := displays[i].get_center()-displays[primary].get_center()
            if absi(offset.x)>absi(offset.y):
                label += "   ·   "+tr("Monitor à esquerda" if offset.x<0 else "Monitor à direita")
            else:
                label += "   ·   "+tr("Monitor acima" if offset.y<0 else "Monitor abaixo")
        _monitor.add_item(label,i)
    _monitor.disabled = count<2
    _monitor.select(screen if screen<count else -1)
    var max_size := displays[screen].size if screen<count else Settings.resolution
    _res_values.clear()
    _resolution.clear()
    for preset: Vector2i in Settings.RESOLUTIONS:
        if preset.x<=max_size.x and preset.y<=max_size.y:
            _res_values.append(preset)
    if not _res_values.has(Settings.resolution):
        _res_values.append(Settings.resolution)
    for item in _res_values:
        _resolution.add_item("%d × %d" % [item.x,item.y])
    _resolution.select(_res_values.find(Settings.resolution))
    _resolution.disabled = Settings.fullscreen
    var actual := DisplayServer.window_get_size()
    _size_label.text = tr("Área do jogo") + "   %d × %d" % [actual.x,actual.y]


func _on_monitor_selected(index: int) -> void:
    if index>=0 and index<DisplayServer.get_screen_count() and index!=Layout.current():
        Settings.apply_window(index)
    _refresh_displays(true)


func _build_video(box: VBoxContainer) -> void:
    _monitor = _option([], -1, _on_monitor_selected, false)
    _resolution = _option([], -1, _on_resolution_selected, false)
    _row(box, "Monitor", _monitor)
    _row(box, "Resolução (modo janela)", _resolution)
    _size_label = UI.label("",14,UI.MUTED)
    _size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    box.add_child(_size_label)
    var mode_sel: int = 0
    if Settings.fullscreen:
        mode_sel = 1
    elif Settings.borderless:
        mode_sel = 2
    _row(box, "Modo de tela", _option(["Janela", "Tela cheia", "Janela sem bordas"], mode_sel, _on_mode_selected))
    var horizon := preload("res://scripts/ui/horizon_control.gd").new(Settings.MIN_HORIZON,Settings.MAX_HORIZON,Settings.horizon_chunks)
    horizon.chosen.connect(_on_horizon_selected)
    _row(box, "Alcance do horizonte", horizon)
    _note(box, "De 32 a 256 chunks de paisagem. A distância ativa controla os blocos interativos.")
    _row(box, "Distância ativa (chunks)", _slider("render_distance", 2.0, 16.0, 1.0, "%d", true))
    var samples := HBoxContainer.new()
    samples.add_theme_constant_override("separation",6)
    for tile in [Atlas.GRASS_SIDE, Atlas.CHERRY_LEAVES, Atlas.DIAMOND_ORE]:
        var sample := TextureRect.new()
        sample.texture = Atlas.icon(tile)
        sample.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
        sample.custom_minimum_size = Vector2(38,38)
        sample.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        sample.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        samples.add_child(sample)
    var sizes: Array = []
    for n in Atlas.SIZES:
        sizes.append("%d × %d" % [n,n])
    var choice := _option(sizes,Atlas.SIZES.find(Settings.texture_size),_on_texture_size,false)
    choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    samples.add_child(choice)
    _row(box, "Resolução das texturas", samples)
    _row(box, "Sincronização vertical (VSync)", _check("vsync"))
    _note(box, "O VSync pode limitar o FPS à frequência da tela. Desligue para medir o desempenho livre. Podem aparecer cortes na imagem.")
    var limits := ["Sem limite"]
    for cap: int in Settings.FPS_LIMITS.slice(1):
        limits.append("%d FPS" % cap)
    _row(box, "Limite de FPS", _option(limits, maxi(0, Settings.FPS_LIMITS.find(Settings.fps_limit)), _on_fps_limit_selected))
    _row(box, "Economizar fora da janela", _check("limit_background_fps"))
    _note(box, "Opcional: fora de foco, limita a imagem a 15 FPS. Não pausa o mundo e não muda a distância de visão.")
    _row(box, "Ritmo de carregamento", _option(["Lenta", "Média", "Rápida"], Settings.render_pace, _on_render_pace_selected))
    _row(box, "Campo de visão (FOV)", _slider("fov", 50.0, 110.0, 1.0, "%d"))
    _row(box, "Balanço em primeira pessoa", _slider("view_motion", 0.0, 100.0, 5.0, "%d%%"))
    _row(box, "Cache visual em RAM", _slider("surface_cache_mb", 24.0, Settings.MAX_CACHE_MIB, 8.0, "%d MiB", true))
    _row(box, "Qualidade gráfica", _option(["Baixa", "Média", "Alta"], Settings.quality, _on_quality_selected))
    _note(box, "Qualidade: Baixa = sem suavização e sem oclusão ambiente; Média = 2x MSAA; Alta = 4x MSAA. A oclusão ambiente vale para os próximos chunks carregados.")


func _on_fps_limit_selected(index: int) -> void:
    Settings.fps_limit = Settings.FPS_LIMITS[index]
    Settings.apply_and_save()


func _on_horizon_selected(chunks: int) -> void:
    if Settings.horizon_chunks == chunks:
        return
    Settings.horizon_chunks = chunks
    Settings.apply_and_save()


func _on_render_pace_selected(index: int) -> void:
    Settings.render_pace = index
    Settings.apply_and_save()


func _on_resolution_selected(idx: int) -> void:
    if idx<0 or idx>=_res_values.size() or Settings.fullscreen:
        return
    Settings.resolution = _res_values[idx]
    Settings.apply_window(Layout.current())
    _refresh_displays(true)


func _on_mode_selected(idx: int) -> void:
    Settings.fullscreen = idx == 1
    Settings.borderless = idx == 2
    Settings.apply_window(Layout.current())
    _refresh_displays(true)


func _on_quality_selected(idx: int) -> void:
    Settings.quality = idx
    Settings.apply_and_save()


func _build_controls(box: VBoxContainer) -> void:
    _row(box, "Sensibilidade do mouse", _slider("mouse_sens", 0.02, 0.5, 0.01, "%.2f"))
    _row(box, "Inverter eixo vertical do mouse", _check("invert_y"))
    _row(box, "Pulo automático em degraus", _check("auto_jump"))
    _row(box, "Manter corrida até parar", _check("keep_sprint"))
    box.add_child(UI.label("Teclas (clique e pressione a nova tecla; Esc cancela)", 16, UI.AMBER))
    for action in Settings.DEFAULT_KEYS:
        var act: String = action
        var b: Button = UI.button(Settings.key_label(act), 150.0, 32.0)
        b.pressed.connect(_start_rebind.bind(act, b))
        _key_buttons[act] = b
        _row(box, Settings.ACTION_LABELS[act], b)
    _note(box, "Fixos: botão esquerdo = quebrar/atacar · botão direito = colocar/usar · 1–9 ou roda do mouse = hotbar · duplo toque em pular (criativo) = voar")
    _note(box, "No mundo, aperte a roda do mouse para pegar o bloco da mira.")
    var reset: Button = UI.button("Restaurar teclas padrão", 240.0, 36.0)
    reset.pressed.connect(_reset_keys)
    box.add_child(reset)


func _build_visual(box: VBoxContainer) -> void:
    _row(box,"Efeitos do shader",_option(["Nenhum","Padrão","Bonito"],Settings.shader_quality,_on_shader_quality))
    var status: Label = UI.label("Atlas PNG de 512 × 512, seguindo a disposição das texturas originais.",14,UI.TEXT_DIM)
    var browse: Button = UI.button("Adicionar texturas",220,38)
    var restored: Button = UI.button("Restaurar texturas originais",260,38)
    var dialog := FileDialog.new()
    dialog.access = FileDialog.ACCESS_FILESYSTEM
    dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
    dialog.add_filter("*.png",tr("Atlas PNG"))
    add_child(dialog)
    box.add_child(browse)
    box.add_child(restored)
    box.add_child(status)
    browse.pressed.connect(func(): dialog.popup_centered_ratio(0.70))
    dialog.file_selected.connect(func(path: String):
        status.text = "Texturas aplicadas." if Atlas.import_pack(path) else "Escolha um PNG de 512 × 512.")
    restored.pressed.connect(func():
        Atlas.reset_pack()
        status.text = "Texturas originais restauradas.")


func _on_texture_size(index: int) -> void:
    Settings.texture_size = Atlas.SIZES[index]
    Settings.apply_and_save()


func _on_shader_quality(index: int) -> void:
    Settings.shader_quality = index
    Settings.apply_and_save()


func _build_interface(box: VBoxContainer) -> void:
    _language_picker = _option(Localization.LANGUAGE_NAMES, Localization.LOCALES.find(Settings.locale),
        func(index: int) -> void: Settings.set_language(Localization.LOCALES[index]), false)
    _language_picker.name = "Language"
    _language_picker.focus_mode = Control.FOCUS_ALL
    _row(box, "Idioma", _language_picker)
    _row(box,"Escala da interface",_slider("ui_scale",0.75,1.5,0.05,"%.2f"))
    _row(box, "Mão prioritária", _option(["Direita", "Esquerda"], Settings.preferred_hand, _on_preferred_hand))
    _note(box, "A mão prioritária tem dano normal. A outra causa 30% menos dano e tem recarga por ferramenta. Use a tecla de alternar mão (K por padrão).")


func _on_preferred_hand(index: int) -> void:
    Settings.preferred_hand = index
    Settings.apply_and_save()


func _build_audio(box: VBoxContainer) -> void:
    var outputs: PackedStringArray = AudioServer.get_output_device_list()
    var choices: Array = Array(outputs)
    if not choices.is_empty():
        _row(box, "Saída de áudio", _option(choices, maxi(0, choices.find(AudioServer.output_device)), func(i: int):
            AudioServer.output_device = choices[i]
            Settings.output_device = choices[i]
            Settings.apply_and_save(), false))
    var audition := Button.new()
    audition.text = "Testar som"
    audition.pressed.connect(func(): Sfx.play("craft", -2.0))
    box.add_child(audition)
    _row(box, "Volume geral", _slider("master_volume", 0.0, 1.0, 0.05, "%.2f"))
    _row(box, "Música", _slider("music_volume", 0.0, 1.0, 0.05, "%.2f"))
    _row(box, "Efeitos sonoros", _slider("sfx_volume", 0.0, 1.0, 0.05, "%.2f"))


func _build_game(box: VBoxContainer) -> void:
    _row(box, "Duração do dia completo (minutos)", _slider("day_length_min", 2.0, 60.0, 1.0, "%d"))
    _note(box, "A mudança vale imediatamente no mundo aberto e é guardada para os próximos.")


# ------------------------------------------------------------------ remapeamento de teclas

func _start_rebind(action: String, button: Button) -> void:
    _cancel_rebind()
    _rebind_action = action
    _rebind_button = button
    button.text = "Pressione uma tecla..."


func _cancel_rebind() -> void:
    if _rebind_action != "" and _rebind_button != null:
        _rebind_button.text = Settings.key_label(_rebind_action)
    _rebind_action = ""
    _rebind_button = null


func _input(event: InputEvent) -> void:
    if _rebind_action == "" or not is_visible_in_tree():
        return
    var k := event as InputEventKey
    if k == null or not k.pressed or k.echo:
        return
    get_viewport().set_input_as_handled()
    if k.physical_keycode == KEY_ESCAPE:
        _cancel_rebind()
        return
    Settings.rebind(_rebind_action, int(k.physical_keycode))
    _rebind_button.text = Settings.key_label(_rebind_action)
    _rebind_action = ""
    _rebind_button = null


func _reset_keys() -> void:
    _cancel_rebind()
    Settings.reset_bindings()
    for action in _key_buttons:
        var b: Button = _key_buttons[action]
        b.text = Settings.key_label(action)
