extends Node3D
## Progresso do mundo. Os três bits baixos registram as visitas, o quarto o resgate.
const UI = preload("res://scripts/ui/ui_theme.gd")
const Ids = preload("res://scripts/core/ids.gd")
const COMPLETE := 7
const CLAIMED := 15
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/trail.json"))
static var MODELS: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/trail_models.json"))
const Cove = preload("res://scripts/living/cove.gd")
var game: Node
const Vigil = preload("res://scripts/living/vigil.gd")
var vigil := Vigil.new()
var _rotor: MultiMeshInstance3D
var _gems: Array[MultiMeshInstance3D] = []
var _next_check := 0.0
var _welcome := true
var _descent_seen := false
var _journal: Window
const Book = preload("res://scripts/living/descent.gd")
const Page = preload("res://scripts/ui/descent_page.gd")
var following := false
var returning := false
var _guide: PanelContainer
var _caption: Label
var _arrow: Polygon2D
var _face: TextureRect
var _guide_target := Vector3.ZERO


static func _point(a: Array) -> Vector3:
    return Vector3(a[0],a[1],a[2])


static func _near(p: Vector3, site: Dictionary) -> bool:
    return p.distance_squared_to(_point(site.at)) <= site.radius * site.radius


static func visits(mask: int, feet: Vector3) -> int:
    for i in DATA.sites.size():
        if _near(feet,DATA.sites[i]):
            mask |= 1 << i
    return mask


func setup(session: Node) -> void:
    game = session
    var cove := Cove.new()
    add_child(cove)
    cove.setup(game)
    add_child(vigil)
    vigil.setup(_model)
    _rotor = _model(MODELS.rotor,false)
    _rotor.position = _point(DATA.hub) + Vector3(1.26,.5,.5)
    _rotor.rotation.x = .46
    for at: Array in DATA.crystals:
        var gem := _model(MODELS.geode,true)
        gem.position = _point(at) + Vector3(.5,1,.5)
        _gems.append(gem)


func _model(parts: Array, luminous: bool) -> MultiMeshInstance3D:
    var inst := MultiMeshInstance3D.new()
    var mesh := MultiMesh.new()
    mesh.transform_format = MultiMesh.TRANSFORM_3D
    mesh.use_colors = true
    mesh.mesh = BoxMesh.new()
    mesh.instance_count = parts.size()
    for i in parts.size():
        var part: Array = parts[i]
        var basis := Basis.from_scale(Vector3(part[3],part[4],part[5])).rotated(Vector3.RIGHT,part[6])
        mesh.set_instance_transform(i,Transform3D(basis,_point(part)))
        mesh.set_instance_color(i,Color(part[7]))
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.vertex_color_is_srgb = true
    if luminous:
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    inst.material_override = material
    inst.multimesh = mesh
    inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    inst.visible = false
    add_child(inst)
    return inst


func _attached(at: Array, id: int, p: Vector3, reach: float) -> bool:
    return p.distance_squared_to(_point(at)) < reach * reach and game.world.get_block(at[0],at[1],at[2]) == id


func _process(delta: float) -> void:
    if not game.started:
        return
    if _rotor.visible and Settings.mill_sails:
        _rotor.rotation.x += delta * .38
    if following and is_instance_valid(_guide) and _guide.visible:
        var to: Vector3 = _guide_target - game.player.global_position
        _arrow.rotation = atan2(to.x,-to.z)+game.player.rotation.y
    _next_check -= delta
    if _next_check > 0:
        return
    _next_check = .2
    var p: Vector3 = game.player.global_position
    vigil.refresh(game.meta,p.distance_squared_to(_point(DATA.home.at))<48.*48.)
    _rotor.visible = _attached(DATA.hub,Ids.TIMBER,p,100)
    for i in _gems.size():
        var a: Array = DATA.crystals[i]
        _gems[i].visible = _attached(a,Ids.COPPER_ORE,p,32) and game.world.get_block(a[0],a[1]+1,a[2]) == Ids.AIR
    if following:
        _update_guide(p)
    if game.spectator or not game.player.input_enabled:
        return
    var old := int(game.meta.get("lanterns",0))
    var mask := visits(old,p)
    if mask != old:
        game.meta["lanterns"] = mask
        for i in DATA.sites.size():
            if (old ^ mask) & (1 << i):
                game.hud.add_message(tr(DATA.sites[i].name) + "   ·   J",true)
        Sfx.play("open",-8.0)
    elif p.y < 50. and not _descent_seen:
        _descent_seen = true
        if not following:
            game.hud.add_message("J   ·   "+tr("Diário da Descida"),true)
    elif _welcome and mask != CLAIMED:
        game.hud.add_message("J   ·   " + tr("Rota das Lanternas"),true)
    _welcome = false


func ring_bell() -> bool:
    if game.spectator or not _near(game.player.global_position,DATA.home) or Book.read(game.meta).count(3)!=7:
        return false
    vigil.refresh(game.meta,true)
    if not vigil.ring():
        return false
    _close()
    following = false
    returning = false
    if is_instance_valid(_guide):
        _guide.hide()
    game.hud.add_message(tr("As sete luzes voltaram à Vila das Flores."),true)
    return true


func claim() -> bool:
    if game.spectator or int(game.meta.get("lanterns",0)) != COMPLETE or not _near(game.player.global_position,DATA.home):
        return false
    var id := int(DATA.reward[0])
    var amount := int(DATA.reward[1])
    if not game.inventory.can_add(id,amount):
        return false
    game.meta["lanterns"] = CLAIMED
    game.inventory.add_item(id,amount)
    if not game.save_game():
        game.hud.add_message(tr("Não foi possível salvar tudo. O jogo vai tentar novamente."),true)
    return true


func open() -> void:
    if is_instance_valid(_journal) or game.spectator:
        return
    var mask := int(game.meta.get("lanterns",0))
    _journal = Window.new()
    add_child(_journal)
    _journal.title = tr("Rota das Lanternas")
    _journal.theme = UI.get_theme()
    _journal.process_mode = Node.PROCESS_MODE_ALWAYS
    _journal.transient = true
    _journal.exclusive = true
    _journal.unresizable = true
    _journal.close_requested.connect(_close)
    _journal.window_input.connect(func(event: InputEvent):
        if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_J):
            _close())
    var frame := PanelContainer.new()
    frame.add_theme_stylebox_override("panel",UI.box(UI.BG_DARK,UI.BORDER,2,16))
    _journal.add_child(frame)
    frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var tabs := TabContainer.new()
    tabs.name = "Journal"
    frame.add_child(tabs)
    tabs.add_theme_stylebox_override("panel",UI.box(UI.BG_DARK,UI.BORDER,0,7))
    var rows := VBoxContainer.new()
    rows.add_theme_constant_override("separation",8)
    tabs.add_child(rows)
    tabs.set_tab_title(0,tr("Rota das Lanternas"))
    var page := Page.new()
    page.name = "Descent"
    tabs.add_child(page)
    tabs.set_tab_title(1,tr("Diário da Descida"))
    var progress := Book.read(game.meta)
    var pos: Vector3 = game.player.global_position
    var at_home := progress.count(3)==7 and _near(pos,DATA.home)
    page.setup(progress,following,_toggle_guide,_close,game.creative,returning,
        ring_bell if at_home else Callable(),vigil.is_processing())
    tabs.current_tab = 1 if following or pos.y<50. or at_home else 0
    _journal.title = tabs.get_tab_title(tabs.current_tab)
    tabs.tab_changed.connect(func(i: int): _journal.title=tabs.get_tab_title(i))
    var count := 0
    for i in DATA.sites.size():
        count += (mask >> i) & 1
    rows.add_child(UI.label(tr("Rota das Lanternas") + "     %d / 3" % count,22,UI.AMBER))
    for i in DATA.sites.size():
        var site: Dictionary = DATA.sites[i]
        var found := bool(mask & (1 << i))
        var card := PanelContainer.new()
        card.add_theme_stylebox_override("panel",UI.box(UI.PANEL_LIGHT if found else UI.PANEL,UI.BORDER,0,9))
        rows.add_child(card)
        var lines := VBoxContainer.new()
        card.add_child(lines)
        lines.add_child(UI.label(("✓   " if found else "0%d   " % (i+1)) + tr(site.name),17,UI.ACCENT if found else UI.AMBER))
        lines.add_child(UI.label(tr(site.hint),15,UI.TEXT_DIM))
    var seen := Cove.count(int(game.meta.get("turtles",0)))
    rows.add_child(UI.label(tr("Enseada das Tartarugas")+"     %d / 3" % seen,17,UI.AMBER))
    var tip := "Volte à enseada à noite para ver as lanternas." if seen==3 else "No píer da ponte, mire nas três tartarugas."
    if not Settings.coast_animals and seen<3:
        tip = "Ative Tartarugas e peixes em Efeitos."
    rows.add_child(UI.label(tr(tip),14,UI.TEXT_DIM))
    var ready := mask == COMPLETE and _near(game.player.global_position,DATA.home)
    var message := UI.label(tr("Recompensa entregue." if mask == CLAIMED else "Volte à praça da vila com as três descobertas."),15,UI.ACCENT)
    rows.add_child(message)
    var foot := HBoxContainer.new()
    rows.add_child(foot)
    var take := UI.button(tr("Receber 12 lingotes de ferro"),325,40)
    take.disabled = not ready
    take.pressed.connect(func():
        if claim():
            take.disabled = true
            message.text = tr("Recompensa entregue.")
            Sfx.play("open",-6.0)
        else:
            message.text = tr("Libere espaço na mochila."))
    foot.add_child(take)
    var back := UI.button(tr("Voltar"),130,40)
    back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    back.pressed.connect(_close)
    foot.add_child(back)
    game.set_gameplay(false)
    get_tree().paused = true
    _journal.popup_centered(Vector2i(688,526))


func _close() -> void:
    if not is_instance_valid(_journal) or _journal.is_queued_for_deletion():
        return
    _journal.hide()
    _journal.queue_free()
    get_tree().paused = false
    game.set_gameplay(true)


func _toggle_guide(to_village := false) -> void:
    following = not following or returning != to_village
    returning = following and to_village
    if following:
        _update_guide(game.player.global_position)
    elif is_instance_valid(_guide):
        _guide.hide()
    _close()


func _update_guide(p: Vector3) -> void:
    var states := Book.read(game.meta)
    var arrived: bool = returning and _near(p,DATA.home)
    if arrived or (not returning and states[6]==3) or game.spectator:
        following = false
        returning = false
        if is_instance_valid(_guide):
            _guide.hide()
        if arrived:
            var welcome := "Abra o diário na praça para tocar o sino." if states.count(3)==7 else "Você chegou à praça da vila."
            game.hud.add_message(tr(welcome),true)
        return
    if not is_instance_valid(_guide):
        _guide = PanelContainer.new()
        _guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _guide.add_theme_stylebox_override("panel",UI.box(Color("#201a14eb"),UI.BORDER,2,7))
        UI.place(_guide,1,0,-296,76,-14,138)
        game.hud.add_child(_guide)
        var row := HBoxContainer.new()
        _guide.add_child(row)
        _face = TextureRect.new()
        _face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        _face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        _face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
        _face.custom_minimum_size = Vector2(42,42)
        row.add_child(_face)
        _caption = UI.label("",14,UI.CREAM)
        _caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(_caption)
        var compass := Control.new()
        compass.custom_minimum_size = Vector2(34,40)
        row.add_child(compass)
        _arrow = Polygon2D.new()
        _arrow.polygon = PackedVector2Array([Vector2(0,-15),Vector2(11,11),Vector2(0,5),Vector2(-11,11)])
        _arrow.color = UI.AMBER
        _arrow.position = Vector2(17,22)
        compass.add_child(_arrow)
    var index := Book.next(states)
    var title := Book.boss(index)
    var hint := Book.action(index,states[index])
    if returning:
        _guide_target = Book.homeward(p,states[0]>=2,DATA.home.at)
        _face.texture = Book.home_icon()
        title = tr("Vila das Flores")
        hint = Book.home_hint(_guide_target)
    else:
        _guide_target = Book.waypoint(p,index,states[index])
        _face.texture = Book.portrait(index)
    _arrow.color = UI.ACCENT if returning else UI.AMBER
    var distance := roundi(_guide_target.distance_to(p))
    _arrow.visible = distance > 1
    _caption.text = "J   ·   " + title + "   /   " + str(distance) + " m\n" + tr(hint)
    _guide.show()
