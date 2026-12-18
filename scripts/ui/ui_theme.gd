extends RefCounted
## Tema visual do Cuboterra (musgo, âmbar e azul-petróleo noturno) e helpers para montar widgets em código.

const BG_DARK := Color(0.043, 0.075, 0.102, 0.94)
const PANEL := Color(0.075, 0.125, 0.16, 0.96)
const PANEL_LIGHT := Color(0.12, 0.19, 0.235, 0.98)
const BORDER := Color(0.26, 0.40, 0.34)
const ACCENT := Color(0.56, 0.80, 0.30)
const ACCENT_DARK := Color(0.30, 0.48, 0.16)
const AMBER := Color(0.96, 0.73, 0.28)
const TEXT := Color(0.91, 0.96, 0.93)
const TEXT_DIM := Color(0.62, 0.72, 0.70)
const DANGER := Color(0.92, 0.32, 0.28)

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
    t.set_stylebox("normal", "Button", box(PANEL_LIGHT, BORDER, 2, 10))
    t.set_stylebox("hover", "Button", box(Color(0.17, 0.27, 0.30, 1.0), ACCENT, 2, 10))
    t.set_stylebox("pressed", "Button", box(ACCENT_DARK, ACCENT, 2, 10))
    t.set_stylebox("disabled", "Button", box(Color(0.09, 0.13, 0.16, 0.8), Color(0.16, 0.22, 0.22), 2, 10))
    t.set_stylebox("focus", "Button", box(Color(0.0, 0.0, 0.0, 0.0), AMBER, 2, 10))
    t.set_color("font_color", "Button", TEXT)
    t.set_color("font_hover_color", "Button", Color(1.0, 1.0, 1.0))
    t.set_color("font_pressed_color", "Button", Color(1.0, 1.0, 1.0))
    t.set_color("font_disabled_color", "Button", Color(0.45, 0.52, 0.52))
    t.set_stylebox("normal", "LineEdit", box(Color(0.04, 0.07, 0.09, 1.0), BORDER, 2, 8))
    t.set_stylebox("focus", "LineEdit", box(Color(0.04, 0.07, 0.09, 1.0), ACCENT, 2, 8))
    t.set_color("font_color", "LineEdit", TEXT)
    t.set_color("font_placeholder_color", "LineEdit", Color(0.45, 0.55, 0.55))
    t.set_color("caret_color", "LineEdit", AMBER)
    t.set_stylebox("panel", "Panel", box(PANEL, BORDER, 2, 8))
    t.set_stylebox("panel", "PanelContainer", box(PANEL, BORDER, 2, 14))
    t.set_stylebox("panel", "PopupMenu", box(PANEL, BORDER, 2, 4))
    t.set_stylebox("hover", "PopupMenu", box(ACCENT_DARK, ACCENT, 0, 4))
    t.set_color("font_color", "PopupMenu", TEXT)
    t.set_color("font_hover_color", "PopupMenu", Color(1.0, 1.0, 1.0))
    t.set_stylebox("tab_selected", "TabContainer", box(PANEL_LIGHT, ACCENT, 2, 10))
    t.set_stylebox("tab_unselected", "TabContainer", box(Color(0.07, 0.11, 0.14, 1.0), BORDER, 2, 10))
    t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.14, 0.22, 0.26, 1.0), BORDER, 2, 10))
    t.set_stylebox("panel", "TabContainer", box(Color(0.06, 0.1, 0.13, 0.9), BORDER, 2, 12))
    t.set_color("font_selected_color", "TabContainer", Color(1.0, 1.0, 1.0))
    t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
    t.set_color("font_hovered_color", "TabContainer", TEXT)
    t.set_stylebox("slider", "HSlider", box(Color(0.04, 0.07, 0.09, 1.0), BORDER, 1, 3))
    t.set_stylebox("grabber_area", "HSlider", box(ACCENT_DARK, ACCENT_DARK, 1, 3))
    t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, ACCENT, 1, 3))
    t.set_stylebox("background", "ProgressBar", box(Color(0.04, 0.07, 0.09, 1.0), BORDER, 2, 2))
    t.set_stylebox("fill", "ProgressBar", box(ACCENT, ACCENT, 0, 2))
    t.set_color("font_color", "Label", TEXT)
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
