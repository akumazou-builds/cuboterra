extends RefCounted
## Tema compartilhado do Cuboterra. Nogueira, musgo, linho e cobre.
const BG_DARK := Color("#201a14fa")
const PANEL := Color("#30271dfb")
const PANEL_LIGHT := Color("#473728")
const BORDER := Color("#987148")
const ACCENT := Color("#c4da89")
const ACCENT_DARK := Color("#54633c")
const AMBER := Color("#ffc575")
const TEXT := Color("#fff1d4")
const TEXT_DIM := Color("#d0bea7")
const DANGER := Color("#ff9176")
const COPPER := Color("#da9356")
const MOSS := Color("#acc879")
const CREAM := Color("#ffedc8")
const MUTED := TEXT_DIM

static var _theme: Theme = null


static func box(bg: Color, border: Color, border_w: int = 2, margin: int = 10) -> StyleBoxFlat:
    var sb := StyleBoxFlat.new()
    sb.bg_color = bg
    sb.border_color = border
    sb.set_border_width_all(border_w)
    sb.set_corner_radius_all(2)
    sb.set_content_margin_all(margin)
    return sb


static func get_theme() -> Theme:
    if _theme != null:
        return _theme
    var t := Theme.new()
    t.default_font_size = 17
    var ui_font := FontVariation.new()
    ui_font.base_font = ThemeDB.fallback_font
    ui_font.fallbacks = [preload("res://assets/i18n/CuboterraCJKInterface.otf")]
    t.default_font = ui_font
    t.set_stylebox("panel","PanelContainer",frame())
    for control in ["Button","OptionButton","LineEdit"]:
        t.set_color("font_color",control,CREAM)
        t.set_color("font_hover_color",control,Color.WHITE)
        t.set_stylebox("normal",control,box(Color("#49382a"),Color("#84603e"),1,8))
        t.set_stylebox("focus",control,box(Color.TRANSPARENT,AMBER,2,8))
        t.set_stylebox("pressed",control,box(Color("#535d32"),MOSS,2,7))
        t.set_stylebox("hover",control,box(Color("#62462c"),COPPER,1,8))
    t.set_stylebox("panel","PopupMenu",box(Color("#2d251c"),COPPER,1,8))
    t.set_stylebox("hover","PopupMenu",box(Color("#626839"),MOSS,0,5))
    t.set_stylebox("panel","TabContainer",box(Color("#201c16"),Color("#665035"),1,10))
    t.set_stylebox("tab_selected","TabContainer",box(Color("#5e693f"),MOSS,1,10))
    t.set_stylebox("tab_hovered","TabContainer",box(Color("#604329"),COPPER,1,10))
    t.set_stylebox("tab_unselected","TabContainer",box(Color("#352d21"),Color("#51422e"),1,10))
    t.set_color("font_unselected_color","TabContainer",MUTED)
    t.set_stylebox("slider","HSlider",box(Color("#19150f"),Color("#826448"),1,3))
    t.set_stylebox("grabber_area","HSlider",box(COPPER,COPPER,1,3))
    t.set_stylebox("grabber_area_highlight","HSlider",box(AMBER,COPPER,1,3))
    t.set_stylebox("grabber","VScrollBar",box(Color("#95724b"),COPPER,1,4))
    t.set_stylebox("scroll","VScrollBar",box(Color("#231b14"),Color("#4b3929"),1,4))
    t.set_stylebox("panel","Panel",box(PANEL,BORDER,2,8))
    t.set_stylebox("panel","AcceptDialog",box(PANEL,BORDER,2,14))
    t.set_stylebox("disabled","Button",box(Color("#352c22"),Color("#5c4b39"),1,8))
    t.set_color("font_disabled_color","Button",Color("#bca887"))
    t.set_color("font_color","Label",TEXT)
    t.set_color("font_color","PopupMenu",TEXT)
    t.set_color("font_hover_color","PopupMenu",CREAM)
    t.set_color("font_selected_color","TabContainer",TEXT)
    t.set_color("caret_color","LineEdit",AMBER)
    t.set_color("font_placeholder_color","LineEdit",MUTED)
    t.set_stylebox("normal","LineEdit",box(BG_DARK,BORDER,1,8))
    t.set_stylebox("background","ProgressBar",box(BG_DARK,BORDER,1,2))
    t.set_stylebox("fill","ProgressBar",box(ACCENT_DARK,ACCENT,1,2))
    for kind in ["Tree","ItemList","TextEdit"]:
        t.set_stylebox("panel",kind,box(BG_DARK,BORDER,1,6))
        t.set_stylebox("selected",kind,box(ACCENT_DARK,MOSS,1,4))
        t.set_color("font_color",kind,TEXT)
    _theme = t
    return t


static func label(text: String, size: int = 17, color: Color = TEXT) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    return l


static func outlined(l: Label, outline: int = 4) -> Label:
    l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
    l.add_theme_constant_override("outline_size", outline)
    return l


static func button(text: String, min_w: float = 0.0, min_h: float = 0.0) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(min_w, min_h)
    b.add_theme_constant_override("icon_max_width",32)
    b.focus_mode = Control.FOCUS_NONE
    return b


static func spacer(h: float) -> Control:
    var c := Control.new()
    c.custom_minimum_size = Vector2(0.0, h)
    c.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return c


## Posiciona um controle por âncoras (ax, ay em 0..1) com deslocamentos em pixels.
static func place(c: Control, ax: float, ay: float, left: float, top: float, right: float, bottom: float) -> void:
    c.anchor_left = ax
    c.anchor_right = ax
    c.anchor_top = ay
    c.anchor_bottom = ay
    c.offset_left = left
    c.offset_top = top
    c.offset_right = right
    c.offset_bottom = bottom


static func format_duration(seconds: float) -> String:
    var s: int = int(seconds)
    @warning_ignore("integer_division")
    var h: int = s / 3600
    @warning_ignore("integer_division")
    var m: int = (s % 3600) / 60
    if h > 0:
        return "%dh %02dmin" % [h, m]
    return "%dmin" % m


## Data/hora local no formato DD/MM/AAAA HH:MM a partir de um instante Unix (UTC).
static func format_date(unix: int) -> String:
    if unix <= 0:
        return "—"
    var bias: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
    var d: Dictionary = Time.get_datetime_dict_from_unix_time(unix + bias)
    return "%02d/%02d/%04d %02d:%02d" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]

static func frame() -> StyleBoxFlat:
    var panel := box(Color("#282219fa"),Color("#a46f42"),2,16)
    panel.set_corner_radius_all(7)
    panel.shadow_size = 9
    panel.shadow_offset = Vector2(0,5)
    panel.shadow_color = Color("#140e0acc")
    return panel


static func heading(row: HBoxContainer, title: Label, tile: int) -> void:
    var icon := TextureRect.new()
    icon.texture = preload("res://scripts/voxel/texture_atlas.gd").icon(tile)
    icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    icon.custom_minimum_size = Vector2(32,32)
    icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    row.add_theme_constant_override("separation",12)
    row.add_child(icon)
    title.add_theme_color_override("font_color",CREAM)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(title)
    var strip := Control.new()
    strip.custom_minimum_size = Vector2(170,42)
    strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
    strip.draw.connect(_grove.bind(strip))
    row.add_child(strip)


static func _grove(c: Control) -> void:
    # Recorte de pinheiros e sol poente na borda da faixa.
    var ground := int(c.size.y*.5)+17
    c.draw_rect(Rect2(94,ground-34,20,20),Color("#f09a49"))
    c.draw_rect(Rect2(98,ground-38,12,28),Color("#ffbf66"))
    c.draw_rect(Rect2(22,ground-2,140,2),Color("#ad7949"))
    for k in 10:
        var h: int = [3,5,4,7,5,3,4,6,8,4][k]
        var x := 28+k*14
        c.draw_rect(Rect2(x,ground-h*3,3,h*3),Color("#bc8553"))
        for j in 3:
            var w := 3+j*3
            c.draw_rect(Rect2(x-w,ground-h*4+j*5,2*w+3,5),MOSS if k%3==0 else Color("#697848"))


static func primary(button: Button) -> void:
    button.add_theme_stylebox_override("normal",box(Color("#566739"),MOSS,2,8))
    button.add_theme_stylebox_override("hover",box(Color("#6e8146"),Color("#e7e4a2"),2,8))
    button.add_theme_color_override("font_color",Color("#fff8df"))

static func banner(parent: Control, text: String, tile: int) -> void:
    var row := HBoxContainer.new()
    parent.add_child(row)
    heading(row,label(text,24),tile)


static func stat(parent: Control, caption: String, value: String, tile := -1, tint := AMBER) -> void:
    var band := PanelContainer.new()
    var tone := PANEL_LIGHT if parent.get_child_count()%2==0 else PANEL
    band.add_theme_stylebox_override("panel",box(tone,tone,0,6))
    parent.add_child(band)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation",10)
    band.add_child(row)
    if tile>=0:
        var icon := TextureRect.new()
        icon.texture = preload("res://scripts/voxel/texture_atlas.gd").icon(tile)
        icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
        icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        icon.custom_minimum_size = Vector2(24,24)
        row.add_child(icon)
    var key := label(caption,16,CREAM)
    key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    row.add_child(key)
    row.add_child(label(value,16,tint))
