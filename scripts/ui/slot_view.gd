extends Control
## Espaço de item (ícone, quantidade e barra de durabilidade) usado na hotbar e nos inventários.

signal slot_pressed(view, button: int)

const Ids = preload("res://scripts/core/ids.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const PROTECTION_LEVELS := ["", "I", "II", "III", "IV"]

## Array de slots ao qual este espaço pertence e seu índice.
var container: Array = []
var index: int = 0
var selected: bool = false
## Espaços só de saída (não aceitam itens colocados).
var output_only: bool = false
var shift_click := false
var floating := false
var stack = null
var _art := ""
var _sharpness := 0
const Tools = preload("res://scripts/systems/tool_enchantments.gd")
var _runes := {}
var _feather_falling := 0
var _shown := Vector4i(-2,0,0,0)

var _icon: TextureRect = null
var _count: Label = null
var _bar_bg: ColorRect = null
var _bar_fill: ColorRect = null
var _px: float = 44.0
var _hotkey: Label
var _quick_normal: StyleBoxFlat
var _quick_selected: StyleBoxFlat


func _init(px: float = 44.0, hotkey: int = 0) -> void:
    _px = px
    custom_minimum_size = Vector2(px, px)
    size = Vector2(px, px)
    mouse_filter = Control.MOUSE_FILTER_STOP
    _icon = TextureRect.new()
    _icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    _icon.stretch_mode = TextureRect.STRETCH_SCALE
    _icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _icon.set_anchors_preset(Control.PRESET_FULL_RECT)
    _icon.offset_left = 6.0
    _icon.offset_top = 6.0
    _icon.offset_right = -6.0
    _icon.offset_bottom = -6.0
    add_child(_icon)
    _count = Label.new()
    _count.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _count.set_anchors_preset(Control.PRESET_FULL_RECT)
    _count.offset_right = -3.0
    _count.offset_bottom = -1.0
    _count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
    _count.add_theme_font_size_override("font_size", 14)
    UI.outlined(_count, 5)
    add_child(_count)
    _bar_bg = ColorRect.new()
    _bar_bg.color = Color(0.0, 0.0, 0.0, 0.85)
    _bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _bar_bg.position = Vector2(5.0, px - 8.0)
    _bar_bg.size = Vector2(px - 10.0, 4.0)
    _bar_bg.visible = false
    add_child(_bar_bg)
    _bar_fill = ColorRect.new()
    _bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _bar_fill.position = Vector2(6.0, px - 7.0)
    _bar_fill.size = Vector2(px - 12.0, 2.0)
    _bar_fill.visible = false
    add_child(_bar_fill)
    mouse_entered.connect(queue_redraw)
    mouse_exited.connect(queue_redraw)
    if hotkey > 0:
        _setup_quick_slot(hotkey)


func _setup_quick_slot(hotkey: int) -> void:
    _quick_normal = UI.box(Color("#38291d"), Color("#86603f"), 1)
    _quick_normal.set_corner_radius_all(6)
    _quick_selected = UI.box(Color("#665128"), UI.AMBER, 2)
    _quick_selected.set_corner_radius_all(6)
    _hotkey = UI.outlined(UI.label(str(hotkey), 10, UI.TEXT_DIM), 2)
    _hotkey.position = Vector2(6, 3)
    _hotkey.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_hotkey)
    _icon.offset_left = 10.0
    _icon.offset_top = 10.0
    _icon.offset_right = -10.0
    _icon.offset_bottom = -10.0
    _bar_bg.position.y = _px - 6.0
    _bar_fill.position.y = _px - 5.0
    _count.offset_right = -5.0
    _count.offset_bottom = -6.0


func _draw() -> void:
    if floating:
        return
    var r := Rect2(Vector2.ZERO, size)
    if _hotkey != null:
        draw_style_box(_quick_selected if selected else _quick_normal, r)
        if selected:
            draw_line(Vector2(size.x * 0.36, 3.0), Vector2(size.x * 0.64, 3.0), UI.AMBER, 2.0)
        return
    var hover := mouse_filter!=MOUSE_FILTER_IGNORE and r.has_point(get_local_mouse_position())
    if has_meta("palette_id"):
        var frame := r.grow(-1.0)
        draw_rect(frame, Color("#624a2e") if hover else Color("#3b2d22"))
        draw_rect(frame, UI.AMBER if hover else Color("#755438"),false,2.0 if hover else 1.0)
        draw_line(Vector2(4,3),Vector2(size.x-4,3),Color("#976e47"),1.0)
        draw_line(Vector2(4,size.y-4),Vector2(size.x-4,size.y-4),Color("#221910"),2.0)
        return
    draw_rect(r,Color("#5a482a") if hover else Color("#34281e"))
    draw_rect(Rect2(2,2,size.x-4,3),Color("#211911"))
    draw_rect(Rect2(2,size.y-5,size.x-4,3),Color("#63482e"))
    if selected or hover:
        draw_rect(r.grow(-1.0), UI.AMBER, false, 3.0)
    else:
        draw_rect(r.grow(-1.0), Color("#7b5938"), false, 2.0)


func set_selected(v: bool) -> void:
    if selected != v:
        selected = v
        if _hotkey != null:
            _hotkey.add_theme_color_override("font_color", UI.AMBER if selected else UI.TEXT_DIM)
        queue_redraw()


static func protection_label(level: int) -> String:
    if level <= 0 or level >= PROTECTION_LEVELS.size():
        return ""
    return String(TranslationServer.translate("Proteção %s")) % PROTECTION_LEVELS[level]


static func feather_falling_label(level: int) -> String:
    if level <= 0 or level > 4:
        return ""
    return String(TranslationServer.translate("Peso Pena %s")) % PROTECTION_LEVELS[level]


func set_stack(s) -> void:
    stack = s
    var next := Vector4i(-1,0,0,0) if s == null else Vector4i(s.id,s.count,s.durability,s.protection)
    var art: String = s.art if s!=null else ""
    var sharpness: int = s.sharpness if s != null else 0
    var feather: int = s.feather_falling if s != null else 0
    var levels: Dictionary = s.runes if s != null else {}
    if levels == _runes and next == _shown and art == _art and sharpness == _sharpness and feather == _feather_falling:
        return
    if _runes != levels:
        _runes = levels.duplicate()
    _feather_falling = feather
    _sharpness = sharpness
    _art = art
    _shown = next
    if s == null:
        _icon.texture = null
        _count.text = ""
        _bar_bg.visible = false
        _bar_fill.visible = false
        tooltip_text = ""
        return
    _icon.texture = Atlas.piece_icon(s.id-Ids.SLABS,ItemDB.icon_tile(s.id)) if s.id >= Ids.SLABS and s.id < Ids.TURNED else Atlas.icon(ItemDB.icon_tile(s.id))
    if not art.is_empty():
        var painted = preload("res://scripts/player/shield_art.gd").texture(art)
        if painted!=null:
            _icon.texture = painted
    _count.text = str(s.count) if s.count > 1 and not has_meta("palette_id") else ""
    if not levels.is_empty():
        _count.text = "✦"
    _refresh_tooltip()
    var md: int = ItemDB.max_durability(s.id)
    if md > 0 and s.durability < md:
        var ratio: float = clampf(float(s.durability) / float(md), 0.0, 1.0)
        _bar_bg.visible = true
        _bar_fill.visible = true
        _bar_fill.size = Vector2((_px - 12.0) * ratio, 2.0)
        _bar_fill.color = Color(1.0 - ratio, 0.35 + ratio * 0.55, 0.15)
    else:
        _bar_bg.visible = false
        _bar_fill.visible = false


func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED:
        _refresh_tooltip()


func _refresh_tooltip() -> void:
    if stack == null:
        return
    tooltip_text = ItemDB.item_name(stack.id)
    for key in stack.runes:
        tooltip_text += "\n" + Tools.label(key, stack.runes[key])
    var protection := protection_label(stack.protection)
    if not protection.is_empty():
        tooltip_text += "\n" + protection
    if stack.sharpness > 0:
        tooltip_text += "\n" + tr("Afiação %s") % ["I", "II", "III", "IV", "V"][stack.sharpness - 1]
    var feather := feather_falling_label(stack.feather_falling)
    if not feather.is_empty():
        tooltip_text += "\n" + feather
    var bonus := roundi((ItemDB.enchantability(stack.id) - 1.0) * 100.0)
    if bonus > 0:
        tooltip_text += "\n" + tr("Encantabilidade: +%d%% de efeito de Proteção") % bonus


static func is_item_click(button: int) -> bool:
    return button == MOUSE_BUTTON_LEFT or button == MOUSE_BUTTON_RIGHT


func _gui_input(event: InputEvent) -> void:
    var mb := event as InputEventMouseButton
    # A roda continua subindo até o ScrollContainer da lista.
    if mb != null and mb.pressed and is_item_click(mb.button_index):
        shift_click = mb.shift_pressed
        slot_pressed.emit(self, mb.button_index)
        shift_click = false
        accept_event()
