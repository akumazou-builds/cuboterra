extends VBoxContainer
## Página do diário J. Os retratos são exportados uma vez, sem câmeras extras.
const Book = preload("res://scripts/living/descent.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
var _states: Array
var _creative: bool
var _cards: Array[Button] = []
var _picture := TextureRect.new()
var _plate := PanelContainer.new()
var _title := Label.new()
var _place := Label.new()
var _status := Label.new()
var _clue := Label.new()
var _tip := Label.new()
var _section := Label.new()


func _text(label: Label, size_px: int, color: Color, wrap := false) -> Label:
    label.add_theme_font_size_override("font_size",size_px)
    label.add_theme_color_override("font_color",color)
    label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    if wrap:
        label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    return label


func _bright(label: Label, color: Color) -> void:
    label.add_theme_color_override("font_color",color)


func setup(states: Array, following: bool, toggle: Callable, close: Callable, creative: bool, returning := false,
        ring := Callable(), ringing := false) -> void:
    _creative = creative
    _states = states
    var goal := Book.next(states)
    var total := states.slice(0,6).count(3)
    add_theme_constant_override("separation",10)
    var heading := HBoxContainer.new()
    add_child(heading)
    var lead := UI.label(tr("Próximo objetivo")+"   /   "+Book.boss(goal),18,UI.AMBER)
    if states[6]==3:
        lead.text = tr("Pórtico restaurado")
    lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    heading.add_child(lead)
    heading.add_child(UI.label(tr("Selos")+"    %d / 6" % total,17,UI.ACCENT))
    var strip := HBoxContainer.new()
    strip.add_theme_constant_override("separation",6)
    add_child(strip)
    for i in 7:
        var card := Button.new()
        card.name = "Guardian"+str(i)
        card.tooltip_text = Book.boss(i)+" · "+tr(Book.action(i,states[i]))
        card.icon = Book.portrait(i)
        card.expand_icon = true
        card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
        card.custom_minimum_size = Vector2(0,79)
        card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        card.pressed.connect(select.bind(i))
        var badge := UI.outlined(UI.label("✓" if states[i]==3 else ("!" if states[i]==2 else str(i+1)),15,
            UI.ACCENT if states[i]==3 else UI.AMBER),3)
        badge.position = Vector2(5,1)
        badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
        card.add_child(badge)
        strip.add_child(card)
        _cards.append(card)
    var detail := HBoxContainer.new()
    detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
    detail.add_theme_constant_override("separation",18)
    add_child(detail)
    detail.add_child(_plate)
    _plate.custom_minimum_size.x = 204
    _picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    _picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    _picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _plate.add_child(_picture)
    var info := VBoxContainer.new()
    info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    info.alignment = BoxContainer.ALIGNMENT_CENTER
    info.add_theme_constant_override("separation",5)
    detail.add_child(info)
    info.add_child(_text(_place,15,UI.TEXT_DIM))
    info.add_child(_text(_title,27,UI.AMBER))
    info.add_child(_text(_status,16,UI.ACCENT))
    info.add_child(_text(_clue,16,UI.TEXT,true))
    info.add_child(UI.spacer(3))
    info.add_child(_text(_section,13,UI.AMBER))
    info.add_child(_text(_tip,16,UI.TEXT_DIM,true))
    var foot := HBoxContainer.new()
    foot.add_theme_constant_override("separation",10)
    add_child(foot)
    var track := UI.button(tr("Ocultar guia" if following and not returning else "Seguir objetivo")+"   ·   "+Book.boss(goal),0,40)
    track.name = "Track"
    track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    if ring.is_valid():
        track.text = tr("Tocar o sino")
        track.disabled = ringing
        track.pressed.connect(ring)
    else:
        track.disabled = states[6]==3
        track.pressed.connect(toggle)
    foot.add_child(track)
    var village := UI.button(tr("Ocultar volta" if returning else "Guia da vila"),160,40)
    village.name = "Village"
    village.visible = not ring.is_valid()
    village.tooltip_text = tr("Siga a saída da mina até a praça da vila.")
    village.pressed.connect(toggle.bind(true))
    foot.add_child(village)
    var back := UI.button(tr("Voltar"),146,40)
    back.pressed.connect(close)
    foot.add_child(back)
    select(goal)


func select(i: int) -> void:
    var state: int = _states[i]
    var at := Book.target(i,state)
    var tint := Color(Book.DATA.pages[i].tint)
    _plate.add_theme_stylebox_override("panel",UI.box(UI.BG_DARK.lerp(tint,.09),tint.darkened(.34),2,7))
    _picture.texture = Book.portrait(i)
    _title.text = Book.boss(i)
    _bright(_title,tint)
    _place.text = "%02d   /   " % (i+1) + tr(Book.room(i))
    _status.text = tr(Book.action(i,state))+"     ·     X %d   Y %d   Z %d" % [floori(at.x),floori(at.y),floori(at.z)]
    _bright(_status,UI.AMBER if state==2 else UI.ACCENT)
    _clue.text = tr(Book.clue(i,state))
    if _creative and state!=3:
        _clue.text += "  "+tr("Para progredir, use /gamemode survival.")
    var restored := i==6 and state==3
    _section.text = tr("Vigília dos Sete" if restored else "Como enfrentar").to_upper()
    _tip.text = tr("Cada lanterna guarda a cor de um selo. A sétima luz vem do coração do sino." if restored else Book.DATA.pages[i].tip)
    for k in 7:
        var edge := UI.ACCENT_DARK if _states[k]==3 else UI.PANEL_LIGHT
        var bg := UI.PANEL.lightened(.08) if i==k else UI.PANEL
        var card := _cards[k]
        card.add_theme_stylebox_override("normal",UI.box(bg,tint if i==k else edge,2,4))
        card.add_theme_stylebox_override("hover",UI.box(UI.PANEL_LIGHT,UI.AMBER,2,4))
        card.add_theme_stylebox_override("pressed",UI.box(UI.PANEL_LIGHT,tint,2,4))
