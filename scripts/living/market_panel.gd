extends Window
## O painel só mostra ofertas. O estoque e o pagamento pertencem à vila.
const Market = preload("res://scripts/living/village.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Items = preload("res://scripts/systems/item_database.gd")
var game: Node
var actor: Node3D
var person: Dictionary
var record: Dictionary
var _actions: Array[Button] = []
var _balances: Array[Label] = []
var _stock: Array[Label] = []
var _progress: Label
var _message: Label
var _line := 0


func open(session: Node, seller: Node3D) -> void:
    game = session
    actor = seller
    person = Market.DATA.people[actor.who.index]
    record = Market.account(game.meta,actor.who.index,game.sky.calendar_day)
    name = "VillageMarket"
    title = tr("Vila das Flores")
    theme = UI.get_theme()
    process_mode = Node.PROCESS_MODE_ALWAYS
    transient = true
    exclusive = true
    unresizable = true
    close_requested.connect(_close)
    window_input.connect(func(event: InputEvent):
        if event.is_action_pressed("ui_cancel"):
            _close())
    var panel := PanelContainer.new()
    panel.add_theme_stylebox_override("panel",UI.box(UI.BG_DARK,UI.BORDER,2,16))
    add_child(panel)
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation",8)
    panel.add_child(box)
    var head := HBoxContainer.new()
    box.add_child(head)
    head.add_child(UI.label(person.name + "   ·   " + tr(person.job),21,UI.AMBER))
    _progress = UI.label("",15,UI.ACCENT)
    _progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    _progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    head.add_child(_progress)
    _message = UI.label("",15)
    box.add_child(_message)
    for i in person.offers.size():
        var offer: Array = person.offers[i]
        var frame := PanelContainer.new()
        frame.add_theme_stylebox_override("panel",UI.box(UI.PANEL_LIGHT if i%2==0 else UI.PANEL,UI.BORDER,0,7))
        box.add_child(frame)
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation",8)
        frame.add_child(row)
        _item(row,offer[0],offer[1],true)
        row.add_child(UI.label("→",21,UI.AMBER))
        _item(row,offer[2],offer[3],false)
        var stock := UI.label("",14,UI.TEXT_DIM)
        stock.custom_minimum_size.x = 36
        row.add_child(stock)
        _stock.append(stock)
        var action := UI.button("",182,36)
        action.add_theme_font_size_override("font_size",14)
        action.pressed.connect(_buy.bind(i))
        row.add_child(action)
        _actions.append(action)
    var foot := HBoxContainer.new()
    box.add_child(foot)
    var note := UI.label(tr("Estoque renovado ao amanhecer."),14,UI.TEXT_DIM)
    note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    foot.add_child(note)
    var chat := UI.button(tr("Conversar"),124,36)
    chat.pressed.connect(_speak)
    foot.add_child(chat)
    var close := UI.button(tr("Voltar"),112,36)
    close.pressed.connect(_close)
    foot.add_child(close)
    _line = actor._line
    _speak()
    _refresh()
    game.set_gameplay(false)
    get_tree().paused = true
    popup_centered(Vector2i(790,462))


func _item(row: HBoxContainer, id: int, count: int, payment: bool) -> void:
    var icon := TextureRect.new()
    icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    icon.texture = Atlas.icon(Items.icon_tile(id))
    icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    icon.custom_minimum_size = Vector2(32,32)
    row.add_child(icon)
    var box := VBoxContainer.new()
    box.custom_minimum_size.x = 165
    box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(box)
    var item := UI.label("%d × %s" % [count,tr(Market.DATA.items[str(id)])],14,UI.TEXT if payment else UI.AMBER)
    item.clip_text = true
    item.tooltip_text = item.text
    box.add_child(item)
    if payment:
        var balance := UI.label("",12,UI.TEXT_DIM)
        box.add_child(balance)
        _balances.append(balance)


func _speak() -> void:
    var n: int = _line % (person.lines.size()+1)
    if n == 0:
        var visited := int(game.meta.get("lanterns",0)) & int(person.route.bit)
        _message.text = tr(person.route.after if visited else person.route.before)
    else:
        _message.text = tr(person.lines[n-1])
    _line += 1
    actor._line = _line
    actor.manager.speak(actor)


func _refresh() -> void:
    var unlocked: bool = int(record.sales) >= Market.MASTERY
    _progress.text = tr("Oferta especial liberada") if unlocked else tr("Confiança  %d / 2") % int(record.sales)
    for i in person.offers.size():
        var status := Market.status(game.inventory,record,person.offers,i)
        _actions[i].disabled = not status.is_empty()
        _actions[i].text = tr(status if status else "Trocar")
        _stock[i].text = "%d/%d" % [int(record.stock[i]),Market.STOCK]
        _balances[i].text = tr("Na mochila  %d") % game.inventory.count_of(person.offers[i][0])


func _buy(index: int) -> void:
    if not game.residents.production.unavailable(actor).is_empty():
        _close()
        return
    if Market.trade(game.inventory,record,person.offers,index):
        _message.text = tr("Troca concluída.") + "  +" + str(int(person.offers[index][3])) + " " + tr(Market.DATA.items[str(int(person.offers[index][2]))])
        Sfx.play("open",-8.0)
    _refresh()


func _close() -> void:
    if is_queued_for_deletion():
        return
    hide()
    get_tree().paused = false
    game.set_gameplay(true)
    queue_free()
