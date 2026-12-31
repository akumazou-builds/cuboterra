extends Control
## HUD: mira, hotbar, vida, fome, ar, progresso de mineração, mensagens e informações de depuração (F3).

const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Ids = preload("res://scripts/core/ids.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const SlotView = preload("res://scripts/ui/slot_view.gd")

const SLOT_PX := 52.0
const GAP := 4.0

var game: Node = null
var _debug_chord := false
var _hotbar: Array = []
var _left_hand_slot: Control
var _hearts: Array = []
var _food: Array = []
var _bubbles: Array = []
var _stat_rows: Control = null
var _experience = null
var _xp_bar: ProgressBar = null
var _xp_level: Label = null
var _bar_holder: Control = null
var _bar_fill: ColorRect = null
var _action_label: Label
var _energy_label: Label
var _energy_time := 0.0
var _fuel_label: Label
var _fuel_seconds := -1
var _msg_box: VBoxContainer = null
var _debug: Label = null
var _name_label: Label = null
var _name_t: float = 0.0
var _water: ColorRect = null
var _flash: ColorRect = null
var _flash_t: float = 0.0
var _debug_t: float = 0.0
var _frame_times := PackedInt64Array()
var _last_frame_us := 0
var _window_us := 0
var _frame_summary := ""
var _mode_label: Label = null
var _team_badge: Label
const CommandTeam = preload("res://scripts/systems/command_team.gd")


func setup(g: Node) -> void:
    game = g
    theme = UI.get_theme()
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _build()
    _experience = game.get("experience")
    if is_instance_valid(_experience):
        _build_experience()
        _experience.changed.connect(_refresh_experience)
        Settings.language_changed.connect(_refresh_experience)
        _refresh_experience()
    game.inventory.changed.connect(refresh_hotbar)
    game.interaction.selected_changed.connect(_on_selected_changed)
    game.stats.changed.connect(refresh_stats)
    game.interaction.progress_changed.connect(set_progress)
    game.interaction.message.connect(add_message)
    game.drops.picked.connect(_on_picked)
    game.player.hurt.connect(flash_hurt)
    refresh_hotbar()
    refresh_stats()


func _rect(color: Color) -> ColorRect:
    var c := ColorRect.new()
    c.color = color
    c.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return c


func _icon(tile: int, px: float) -> TextureRect:
    var t := TextureRect.new()
    t.texture = Atlas.icon(tile)
    t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    t.stretch_mode = TextureRect.STRETCH_SCALE
    t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    t.mouse_filter = Control.MOUSE_FILTER_IGNORE
    t.custom_minimum_size = Vector2(px, px)
    t.size = Vector2(px, px)
    return t


func _build() -> void:
    # efeitos de tela
    _water = _rect(Color(0.1, 0.3, 0.62, 0.38))
    _water.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _water.visible = false
    add_child(_water)
    _flash = _rect(Color(0.8, 0.05, 0.05, 0.0))
    _flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(_flash)
    # mira
    for r in [Rect2(-8.0, -1.0, 16.0, 2.0), Rect2(-1.0, -8.0, 2.0, 16.0)]:
        var c: ColorRect = _rect(Color(1.0, 1.0, 1.0, 0.85))
        UI.place(c, 0.5, 0.5, r.position.x, r.position.y, r.position.x + r.size.x, r.position.y + r.size.y)
        add_child(c)
    # barra de progresso (mineração / comer)
    _bar_holder = Control.new()
    _bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(_bar_holder, 0.5, 0.5, -50.0, 24.0, 50.0, 34.0)
    _bar_holder.visible = false
    add_child(_bar_holder)
    var bg: ColorRect = _rect(Color(0.0, 0.0, 0.0, 0.75))
    bg.position = Vector2.ZERO
    bg.size = Vector2(100.0, 8.0)
    _bar_holder.add_child(bg)
    _bar_fill = _rect(UI.AMBER)
    _bar_fill.position = Vector2(1.0, 1.0)
    _bar_fill.size = Vector2(0.0, 6.0)
    _bar_holder.add_child(_bar_fill)
    _action_label = UI.outlined(UI.label("", 16, UI.TEXT), 4)
    _action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _action_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(_action_label, 0.5, 0.0, -110.0, 11.0, 110.0, 35.0)
    _bar_holder.add_child(_action_label)
    # hotbar
    var total_w: float = SLOT_PX * 9.0 + GAP * 8.0
    var holder := Control.new()
    holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(holder, 0.5, 1.0, -total_w * 0.5, -SLOT_PX - 14.0, total_w * 0.5, -14.0)
    add_child(holder)
    var backing := Panel.new()
    backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
    backing.position = Vector2(-8, -8)
    backing.size = Vector2(total_w + 16, SLOT_PX + 16)
    var frame: StyleBoxFlat = UI.box(Color("#231b14ed"), Color("#ad7949"), 2)
    frame.set_corner_radius_all(11)
    frame.shadow_color = Color(0.0, 0.0, 0.0, 0.40)
    frame.shadow_size = 5
    frame.shadow_offset = Vector2(0, 3)
    backing.add_theme_stylebox_override("panel", frame)
    holder.add_child(backing)
    for i in range(9):
        var sv = SlotView.new(SLOT_PX, i + 1)
        sv.position = Vector2(float(i) * (SLOT_PX + GAP), 0.0)
        sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
        holder.add_child(sv)
        _hotbar.append(sv)
    _left_hand_slot = SlotView.new(SLOT_PX)
    _left_hand_slot.position = Vector2(-SLOT_PX - 17, 0)
    _left_hand_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
    holder.add_child(_left_hand_slot)
    holder.visible = not game.solo_spectator
    # vida, fome e ar
    _stat_rows = Control.new()
    _stat_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(_stat_rows, 0.5, 1.0, -total_w * 0.5, -SLOT_PX - 14.0 - 55.0, total_w * 0.5, -SLOT_PX - 14.0 - 11.0)
    add_child(_stat_rows)
    for i in range(10):
        var h: TextureRect = _icon(Atlas.HEART_FULL, 20.0)
        h.position = Vector2(float(i) * 18.0, 24.0)
        _stat_rows.add_child(h)
        _hearts.append(h)
        var f: TextureRect = _icon(Atlas.FOOD_FULL, 20.0)
        f.position = Vector2(total_w - 20.0 - float(i) * 18.0, 24.0)
        _stat_rows.add_child(f)
        _food.append(f)
        var b: TextureRect = _icon(Atlas.BUBBLE, 18.0)
        b.position = Vector2(total_w - 20.0 - float(i) * 18.0, 2.0)
        b.visible = false
        _stat_rows.add_child(b)
        _bubbles.append(b)
    # nome do item selecionado
    _name_label = UI.outlined(UI.label("", 20, UI.TEXT), 6)
    _name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    UI.place(_name_label, 0.5, 1.0, -250.0, -SLOT_PX - 14.0 - 82.0, 250.0, -SLOT_PX - 14.0 - 56.0)
    _name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _name_label.visible = not game.solo_spectator
    add_child(_name_label)
    # mensagens de coleta
    _msg_box = VBoxContainer.new()
    _msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _msg_box.add_theme_constant_override("separation", 2)
    UI.place(_msg_box, 0.0, 0.0, 14.0, 14.0, 420.0, 200.0)
    add_child(_msg_box)
    # modo de jogo (canto superior direito)
    _mode_label = UI.outlined(UI.label("", 15, UI.TEXT_DIM), 5)
    _mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    UI.place(_mode_label, 1.0, 0.0, -320.0, 10.0, -12.0, 34.0)
    _mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_mode_label)
    _fuel_label = UI.outlined(UI.label("", 16, UI.TEXT), 4)
    _fuel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _fuel_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(_fuel_label,.5,0.,-225.,40.,225.,68.)
    add_child(_fuel_label)
    _energy_label = UI.outlined(UI.label("", 16, UI.TEXT), 4)
    _energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _energy_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(_energy_label,.5,.5,-320.,55.,320.,112.)
    add_child(_energy_label)
    _team_badge = UI.outlined(UI.label("", 14, UI.TEXT_DIM), 4)
    _team_badge.name = "LocalTeamBadge"
    _team_badge.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    _team_badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    _team_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _team_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(_team_badge, 1.0, 0.0, -330.0, 35.0, -12.0, 57.0)
    add_child(_team_badge)
    refresh_command_team()
    # depuração
    _debug = UI.outlined(UI.label("", 14, Color(0.95, 0.95, 0.8)), 5)
    UI.place(_debug, 0.0, 0.0, 14.0, 120.0, 620.0, 460.0)
    _debug.visible = false
    _debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_debug)
    _msg_box.minimum_size_changed.connect(_place_debug)
    refresh_mode()


func _place_debug() -> void:
    # Uma fila cheia ou um aviso multilinha pode passar do início habitual do F3.
    _debug.position.y = maxf(120.0, _msg_box.position.y + _msg_box.get_combined_minimum_size().y + 10.0)


func _build_experience() -> void:
    # Entre os ícones de vida e fome; preserva o nome do item e as bolhas.
    _xp_bar = ProgressBar.new()
    _xp_bar.name = "ExperienceProgress"
    _xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _xp_bar.show_percentage = false
    _xp_bar.add_theme_stylebox_override("background", UI.box(Color("#30271d"), Color("#181109"), 1, 1))
    _xp_bar.add_theme_stylebox_override("fill", UI.box(Color("#9bd366"), Color("#5b8a4a"), 1, 1))
    UI.place(_xp_bar, 0.5, 1.0, -54.0, -82.0, 54.0, -76.0)
    add_child(_xp_bar)

    _xp_level = UI.outlined(UI.label("", 17, Color("#c6f28e")), 5)
    _xp_level.name = "ExperienceLevel"
    _xp_level.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _xp_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _xp_level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    UI.place(_xp_level, 0.5, 1.0, -54.0, -108.0, 54.0, -86.0)
    add_child(_xp_level)


func _refresh_experience() -> void:
    var level: int = _experience.level
    var points: int = _experience.points
    var shown: bool = not game.solo_spectator and (level > 0 or points > 0)
    _xp_bar.visible = shown
    _xp_level.visible = shown
    if not shown:
        return
    var required := maxi(1, int(_experience.required_for_next(level)))
    _xp_bar.max_value = required
    _xp_bar.value = clampi(points, 0, required)
    _xp_level.text = str(level)
    _xp_bar.accessibility_name = tr("Nível %d · experiência %d/%d") % [level, points, required]


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("toggle_hud") and game.player.input_enabled and game.started:
        visible = not visible
        game.player.set_interface_hidden(not visible)
        get_viewport().set_input_as_handled()
        return
    if event is InputEventKey and event.keycode==KEY_F3 and not event.pressed:
        _debug_chord = false
    if event is InputEventKey and event.keycode==KEY_A and event.pressed and not event.echo and _debug_chord and Input.is_key_pressed(KEY_F3) and game.started and game.player.input_enabled:
        _debug_chord = false
        _debug.visible = not _debug.visible
        if game.world.refresh_terrain():
            add_message(tr("Recarregando o terreno…"),true)
        get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("debug_info"):
        _debug_chord = event is InputEventKey and event.keycode==KEY_F3
        _debug.visible = not _debug.visible
        _debug_t = 0.0
        _reset_timing()


func refresh_hotbar() -> void:
    for i in range(9):
        var sv = _hotbar[i]
        sv.set_stack(game.inventory.get_stack(i))
        sv.set_selected(i == game.interaction.selected and game.interaction.active_hand == 0)
    _left_hand_slot.set_stack(game.inventory.get_stack(game.inventory.OFF_HAND))
    _left_hand_slot.set_selected(game.interaction.active_hand == 1)


func _on_selected_changed(_i: int) -> void:
    refresh_hotbar()
    var s = game.inventory.get_stack(game.interaction.active_slot())
    _name_label.text = "" if s == null else ItemDB.item_name(s.id)
    _name_label.modulate.a = 1.0
    _name_t = 2.0


func refresh_mode() -> void:
    if game._lan_mode:
        _mode_label.text = tr("Construção LAN · Tábuas: %d") % game._lan_planks if game._lan_build_enabled else tr("Exploração LAN")
    elif game.solo_spectator or game.spectator:
        _mode_label.text = tr("Espectador")
    elif game.creative:
        _mode_label.text = tr("Criativo")
    else:
        _mode_label.text = tr("Sobrevivência · %s") % tr(Ids.DIFFICULTY_NAMES[game.difficulty])


func refresh_spectator_mode() -> void:
    _hotbar[0].get_parent().visible = not game.solo_spectator
    _name_label.visible = not game.solo_spectator
    refresh_mode()
    if _experience != null:
        _refresh_experience()
    refresh_stats()
    refresh_command_team()


func refresh_command_team() -> void:
    if not is_instance_valid(_team_badge):
        return
    var team := CommandTeam.presence(game)
    _team_badge.visible = not team.is_empty()
    if team.is_empty():
        _team_badge.text = ""
        return
    var color: Color = team.color
    _team_badge.text = tr("Equipe %s · %s") % [team.name, team.speaker]
    _team_badge.add_theme_color_override("font_color", color)
    _team_badge.add_theme_color_override("font_outline_color", Color("#e8eded") if color.get_luminance() < .24 else Color("#172822"))


func refresh_stats() -> void:
    var st = game.stats
    _stat_rows.visible = st.enabled
    if not st.enabled:
        return
    for i in range(10):
        var v: float = st.health - float(i) * 2.0
        var ht: int = Atlas.HEART_EMPTY
        if v >= 2.0:
            ht = Atlas.HEART_FULL
        elif v >= 1.0:
            ht = Atlas.HEART_HALF
        _hearts[i].texture = Atlas.icon(ht)
        var fv: float = st.hunger - float(i) * 2.0
        var ft: int = Atlas.FOOD_EMPTY
        if fv >= 2.0:
            ft = Atlas.FOOD_FULL
        elif fv >= 1.0:
            ft = Atlas.FOOD_HALF
        _food[i].texture = Atlas.icon(ft)


func set_progress(value: float, label: String) -> void:
    if value <= 0.0:
        _bar_holder.visible = false
        return
    if _action_label.text != label:
        _action_label.text = label
    _bar_holder.visible = true
    _bar_fill.size = Vector2(98.0 * clampf(value, 0.0, 1.0), 6.0)


func add_message(text: String, literal := false) -> void:
    var l: Label = UI.outlined(UI.label(text, 17, UI.TEXT), 5)
    if literal:
        l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _msg_box.add_child(l)
    while _msg_box.get_child_count() > 6:
        _msg_box.get_child(0).queue_free()
        _msg_box.remove_child(_msg_box.get_child(0))
    var tw: Tween = l.create_tween()
    tw.tween_interval(3.0)
    tw.tween_property(l, "modulate:a", 0.0, 0.8)
    tw.tween_callback(l.queue_free)


func _on_picked(item_id: int, amount: int) -> void:
    add_message("+%d %s" % [amount, ItemDB.item_name(item_id)])


func flash_hurt() -> void:
    _flash_t = 0.35


var _bubble_count := -2


func _process(delta: float) -> void:
    if game == null:
        return
    _energy_time -= delta
    if _energy_time <= 0.:
        _energy_time = .16
        var info := ""
        if is_instance_valid(game.energy) and is_instance_valid(game.interaction):
            var target: Dictionary = game.interaction.target
            if Ids.is_energy_module(target.get("id",0)):
                info = game.energy.describe(target.pos)
        _energy_label.text = info
    if _name_t > 0.0:
        _name_t -= delta
        _name_label.modulate.a = clampf(_name_t / 0.6, 0.0, 1.0)
    if _flash_t > 0.0:
        _flash_t = maxf(0.0, _flash_t - delta)
        _flash.color.a = _flash_t * 0.9
    var p = game.player
    _water.visible = p.head_in_water
    var fuel: int = ceili(p._lift_time) if p._balloon != null else -1
    if p.stun_time>0.:
        _fuel_seconds = -2
        _fuel_label.text = tr("Atordoado · %.1f s") % p.stun_time
    elif _fuel_seconds != fuel:
        _fuel_seconds = fuel
        _fuel_label.text = "" if fuel < 0 else (tr("Balão · %d s · Use carvão para recarregar") % fuel if fuel else tr("Sem combustível · Use carvão para subir"))
    var st = game.stats
    var bubbles := ceili(st.air) if st.enabled and (p.head_in_water or st.air < 9.9) else -1
    if bubbles != _bubble_count:
        _bubble_count = bubbles
        for i in range(10):
            _bubbles[i].visible = bubbles >= 0
            _bubbles[i].modulate.a = 1.0 if i < bubbles else 0.0
    if _debug.visible:
        if game.player.input_enabled:
            _measure_frame(Time.get_ticks_usec())
        elif _last_frame_us != 0:
            _reset_timing()
        _debug_t -= delta
        if _debug_t <= 0.0:
            _debug_t = 0.25
            var stats: Dictionary = game.world.visibility_stats()
            _debug.text = game.debug_text() + "\n" + _frame_summary
            _debug.text += "\n%s %d/%d · F3+A" % [tr("Seções ocultas"),stats.hidden,stats.sections]


func _notification(what: int) -> void:
    if what == NOTIFICATION_PAUSED or what == NOTIFICATION_TRANSLATION_CHANGED:
        _reset_timing()
    if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_mode_label):
        refresh_mode()
        if _name_t > 0.0:
            var stack = game.inventory.get_stack(game.interaction.active_slot())
            _name_label.text = "" if stack == null else ItemDB.item_name(stack.id)
        refresh_hotbar()
        refresh_command_team()


func _reset_timing() -> void:
    _frame_times.clear()
    _last_frame_us = 0
    _window_us = 0
    _frame_summary = tr("Medindo intervalos entre quadros…")


# Apenas com F3 aberto. Tempo real inclui espera por apresentação e sincronização.
func _measure_frame(now: int) -> void:
    if _last_frame_us > 0:
        var elapsed := now - _last_frame_us
        _window_us += elapsed
        _frame_times.append(elapsed)
        if _window_us >= 5000000 or _frame_times.size() >= 4096:
            _frame_times.sort()
            var count := _frame_times.size()
            var p95: int = _frame_times[ceili(count*.95)-1]
            _frame_summary = tr("Últimos %.1f s · %.0f FPS · p95 %.2f ms · pico %.2f ms") % [
                _window_us*.000001, count*1000000.0/_window_us, p95*.001, _frame_times[-1]*.001]
            _window_us = 0
            _frame_times.clear()
    _last_frame_us = now
