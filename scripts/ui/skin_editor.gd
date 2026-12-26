extends CenterContainer
signal applied(profile: Dictionary)
signal closed
const UI = preload("res://scripts/ui/ui_theme.gd")
const Appearance = preload("res://scripts/player/appearance.gd")
const Player = preload("res://scripts/player/player_controller.gd")
var draft := Appearance.read_profile()
var actor := Player.new()
var stage := SubViewport.new()
var canvas := TextureRect.new()
var part := OptionButton.new()
var brush := ColorPickerButton.new()
var mirror := CheckBox.new()
var tool := OptionButton.new()
var status := UI.label("",14,UI.AMBER)
var colors := []
var locks := []
var outfit := OptionButton.new()
var cut := OptionButton.new()
var beard := OptionButton.new()
var gloves := CheckBox.new()
var history := []
var future := []
var sheet: Image
var pending := false
var dialog := FileDialog.new()
var library := preload("res://scripts/player/skin_library.gd").new()
var profile_list := ItemList.new()
var profile_name := LineEdit.new()
var deletion := ConfirmationDialog.new()
var deletion_target := ""
const PAINT_TOOLS := ["Lápis", "Borracha", "Conta-gotas", "Balde"]
const TAB_KEYS := ["Aparência", "Vestuário", "Pintura", "Perfis"]

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var panel := PanelContainer.new()
    add_child(panel)
    var body := VBoxContainer.new()
    panel.add_child(body)
    theme = UI.get_theme()
    UI.banner(body,"Personalizar personagem",128)
    var row := HBoxContainer.new()
    body.add_child(row)
    row.add_theme_constant_override("separation",18)
    var left := VBoxContainer.new()
    row.add_child(left)
    _preview(left)
    var tabs := TabContainer.new()
    tabs.custom_minimum_size = Vector2(460,482)
    row.add_child(tabs)
    var options := VBoxContainer.new()
    options.name = "Aparência"
    tabs.add_child(options)
    var grid := GridContainer.new()
    grid.columns = 3
    options.add_child(grid)
    for i in Appearance.LABELS.size():
        grid.add_child(UI.label(Appearance.LABELS[i]))
        var swatch := ColorPickerButton.new()
        swatch.edit_alpha = false
        swatch.custom_minimum_size = Vector2(164,31)
        swatch.color_changed.connect(_color.bind(i))
        grid.add_child(swatch)
        colors.append(swatch)
        var lock := CheckBox.new()
        lock.text = "Fixar"
        grid.add_child(lock)
        locks.append(lock)
    for item in [["Corte",cut,Appearance.CUTS],["Barba",beard,Appearance.BEARDS]]:
        grid.add_child(UI.label(item[0]))
        for label in item[2]:
            item[1].add_item(label)
        grid.add_child(item[1])
        grid.add_child(Control.new())
    cut.item_selected.connect(func(i): draft.cut=i; _request())
    beard.item_selected.connect(func(i): draft.beard=i; _request())
    gloves.text = "Luvas de couro"
    gloves.toggled.connect(func(on): draft.gloves=on; _request())
    options.add_child(gloves)
    _button(options,"Sortear cores livres",_randomize)
    var wardrobe := VBoxContainer.new()
    wardrobe.name = "Vestuário"
    tabs.add_child(wardrobe)
    wardrobe.add_child(UI.label("Peça principal",18,UI.AMBER))
    for name_text in Appearance.OUTFITS:
        outfit.add_item(name_text)
    outfit.item_selected.connect(func(i): draft.outfit=i; _request())
    wardrobe.add_child(outfit)
    wardrobe.add_child(UI.label("Estilos prontos",18,UI.AMBER))
    var catalog := GridContainer.new()
    catalog.columns = 2
    wardrobe.add_child(catalog)
    for preset in Appearance.PRESETS:
        _button(catalog,preset[0],_preset.bind(preset))
    wardrobe.add_child(UI.label("As cores fixadas e a pintura são mantidas.",14,UI.TEXT_DIM))
    _paint_tab(tabs)
    _profiles_tab(tabs)
    _refresh_locale(tabs)
    Settings.language_changed.connect(_refresh_locale.bind(tabs))
    body.add_child(status)
    var actions := HBoxContainer.new()
    body.add_child(actions)
    _button(actions,"Cancelar",cancel)
    _button(actions,"Restaurar",_reset)
    _button(actions,"Importar PNG",_file.bind(false))
    _button(actions,"Exportar PNG",_file.bind(true))
    _button(actions,"Aplicar",_save)
    dialog.access = FileDialog.ACCESS_FILESYSTEM
    dialog.filters = PackedStringArray(["*.png ; Appearance Cuboterra"])
    dialog.file_selected.connect(_selected)
    add_child(dialog)
    _sync()


func _exit_tree() -> void:
    if is_instance_valid(actor):
        actor.free()


func _refresh_locale(tabs: TabContainer) -> void:
    for i in TAB_KEYS.size():
        tabs.set_tab_title(i, tr(TAB_KEYS[i]))
    for entry in [[cut, Appearance.CUTS], [beard, Appearance.BEARDS], [outfit, Appearance.OUTFITS], [part, Appearance.PARTS], [tool, PAINT_TOOLS]]:
        var option: OptionButton = entry[0]
        var keys: Array = entry[1]
        for i in keys.size():
            option.set_item_text(i, tr(keys[i]))
    profile_name.placeholder_text = tr("Nome do perfil")
    deletion.title = tr("Excluir perfil")
    deletion.get_ok_button().text = tr("Excluir")
    deletion.get_cancel_button().text = tr("Cancelar")


func _button(parent: Control, title: String, action: Callable) -> void:
    var button := UI.button(title,100,34)
    button.pressed.connect(action)
    parent.add_child(button)


func _preview(parent: Control) -> void:
    stage.size = Vector2i(560,840)
    stage.own_world_3d = true
    stage.transparent_bg = true
    stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
    add_child(stage)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 2.32
    camera.position = Vector3(0,1.36,4)
    camera.rotation.x = -.1
    stage.add_child(camera)
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    actor._build_avatar(mat)
    actor.remove_child(actor._avatar)
    stage.add_child(actor._avatar)
    actor._avatar.show()
    actor._avatar.rotation.y = PI-.32
    actor._avatar_head.position.y = actor.EYE_STAND
    var preview := TextureRect.new()
    preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    preview.custom_minimum_size = Vector2(280,420)
    preview.texture = stage.get_texture()
    preview.gui_input.connect(_rotate)
    parent.add_child(preview)
    parent.add_child(UI.label("Arraste para girar",16,UI.TEXT_DIM))


func _rotate(event: InputEvent) -> void:
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        actor._avatar.rotation.y += event.relative.x*.018
        stage.render_target_update_mode = SubViewport.UPDATE_ONCE


func _sync() -> void:
    for i in colors.size():
        colors[i].color = Color(draft.colors[i])
    outfit.select(draft.outfit)
    cut.select(draft.cut)
    beard.select(draft.beard)
    gloves.set_pressed_no_signal(draft.gloves)
    _request()


func _color(value: Color, index: int) -> void:
    draft.colors[index] = value.to_html(false)
    _request()


func _preset(preset: Array) -> void:
    for i in 3:
        var slot: int = [3,4,6][i]
        if not locks[slot].button_pressed:
            draft.colors[slot] = preset[i+1]
    draft.cut = preset[4]
    draft.beard = preset[5]
    draft.outfit = preset[6]
    _sync()


func _randomize() -> void:
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    for i in colors.size():
        if not locks[i].button_pressed:
            var hue := rng.randf_range(.035,.09) if i<2 else rng.randf()
            draft.colors[i] = Color.from_hsv(hue,rng.randf_range(.25,.66),rng.randf_range(.33,.95)).to_html(false)
    _sync()


func _request() -> void:
    if not pending:
        pending = true
        _refresh.call_deferred()


func _refresh() -> void:
    pending = false
    sheet = Appearance.compose(draft)
    actor.apply_skin(draft,sheet)
    stage.render_target_update_mode = SubViewport.UPDATE_ONCE
    var region := AtlasTexture.new()
    region.atlas = actor.skin_texture
    region.region = Rect2(part.selected*32,0,32,32)
    canvas.texture = region


func _paint_tab(tabs: TabContainer) -> void:
    var panel := VBoxContainer.new()
    panel.name = "Pintura"
    tabs.add_child(panel)
    var bar := HBoxContainer.new()
    panel.add_child(bar)
    for label in Appearance.PARTS:
        part.add_item(label)
    part.item_selected.connect(func(_i): _request())
    bar.add_child(part)
    for label in PAINT_TOOLS:
        tool.add_item(label)
    bar.add_child(tool)
    brush.edit_alpha = false
    brush.color = UI.AMBER
    brush.custom_minimum_size.x = 64
    bar.add_child(brush)
    var center := CenterContainer.new()
    panel.add_child(center)
    canvas.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    canvas.custom_minimum_size = Vector2(320,320)
    canvas.gui_input.connect(_draw_pixel)
    center.add_child(canvas)
    var bottom := HBoxContainer.new()
    panel.add_child(bottom)
    mirror.text = "Espelhar"
    bottom.add_child(mirror)
    _button(bottom,"Desfazer",_undo.bind(history,future))
    _button(bottom,"Refazer",_undo.bind(future,history))
    panel.add_child(UI.label("A borracha revela a cor original da peça.",14,UI.TEXT_DIM))


func _undo(source: Array, target: Array) -> void:
    if not source.is_empty():
        target.append(draft.paint)
        draft.paint = source.pop_back()
        _request()


func _record() -> void:
    history.append(draft.paint.duplicate())
    if history.size()>24:
        history.pop_front()
    future.clear()


func _draw_pixel(event: InputEvent) -> void:
    var click: bool = event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT
    if not click and not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and tool.selected<2):
        return
    if sheet == null or not Rect2(Vector2.ZERO,canvas.size).has_point(event.position):
        return
    var pos := Vector2i(event.position / canvas.size * 32.0)
    pos.x += part.selected*32
    var original := sheet.get_pixelv(pos)
    if tool.selected==2:
        brush.color = original
        return
    if click:
        _record()
    var queue := [pos]
    var visited := {}
    while not queue.is_empty():
        var at: Vector2i = queue.pop_back()
        if visited.has(at) or at.y<0 or at.y>=32 or at.x<part.selected*32 or at.x>=(part.selected+1)*32:
            continue
        visited[at] = true
        if tool.selected==3:
            if sheet.get_pixelv(at) != original:
                continue
            for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
                queue.append(at+d)
        var k := at.x+at.y*256
        _put(k)
        if mirror.button_pressed:
            _put(k+31-2*(at.x%32))
    _request()


func _put(k: int) -> void:
    if tool.selected==1:
        draft.paint.erase(k)
    else:
        draft.paint[k] = brush.color


func _file(exporting: bool) -> void:
    dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if exporting else FileDialog.FILE_MODE_OPEN_FILE
    dialog.current_file = "Cuboterra.png" if exporting else ""
    dialog.popup_centered_ratio(.76)


func _selected(path: String) -> void:
    if dialog.file_mode==FileDialog.FILE_MODE_SAVE_FILE:
        status.text = "PNG exportado." if Appearance.compose(draft).save_png(path)==OK else "Não foi possível escrever o PNG."
        return
    status.text = "Escolha um PNG de 256 × 256 px com até 1 MB."
    var file := FileAccess.open(path,FileAccess.READ)
    if file==null or file.get_length()>1048576 or file.get_length()<24:
        return
    file.big_endian = true
    file.seek(16)
    if file.get_32()!=256 or file.get_32()!=256:
        return
    file.seek(0)
    var image := Image.new()
    if image.load_png_from_buffer(file.get_buffer(file.get_length()))!=OK or image.get_size()!=Vector2i(256,256):
        return
    _record()
    draft.paint.clear()
    for k in 8192:
        var pixel := image.get_pixel(k%256,k/256)
        if pixel.a>.5:
            draft.paint[k] = Color(pixel,1.0)
    status.text = "Pintura importada. Use a borracha para revelar as cores de base."
    _request()


func _reset() -> void:
    history.clear()
    future.clear()
    draft = Appearance.defaults()
    _sync()


func _save() -> void:
    if Appearance.save_profile(draft)!=OK:
        status.text = "Falha ao salvar. Verifique o espaço disponível."
        return
    applied.emit(draft)
    cancel()


func cancel() -> void:
    closed.emit()
    queue_free()


func _profiles_tab(tabs: TabContainer) -> void:
    var box := VBoxContainer.new()
    box.name = "Perfis"
    tabs.add_child(box)
    box.add_child(UI.label("Minhas skins",18,UI.AMBER))
    profile_list.custom_minimum_size.y = 190
    profile_list.item_selected.connect(func(i): profile_name.text = profile_list.get_item_text(i))
    box.add_child(profile_list)
    profile_name.placeholder_text = "Nome do perfil"
    profile_name.max_length = 32
    box.add_child(profile_name)
    var row := HBoxContainer.new()
    box.add_child(row)
    _button(row,"Salvar cópia",_store_profile.bind(false))
    _button(row,"Renomear",_store_profile.bind(true))
    _button(row,"Excluir",_confirm_delete)
    _button(box,"Carregar no rascunho",_load_profile)
    box.add_child(UI.label("Carregar substitui o rascunho. Aplicar muda a skin ativa.",14,UI.TEXT_DIM))
    box.add_child(UI.label("Cancelar mantém as mudanças feitas na lista.",14,UI.TEXT_DIM))
    deletion.title = "Excluir perfil"
    deletion.ok_button_text = "Excluir"
    deletion.cancel_button_text = "Cancelar"
    deletion.confirmed.connect(_delete_profile)
    deletion.canceled.connect(func(): deletion_target = "")
    add_child(deletion)
    _profiles_refresh()
    if not library.readable:
        status.text = "Biblioteca inválida. O arquivo foi preservado."


func _profiles_refresh(selected: String = "") -> void:
    profile_list.clear()
    profile_name.text = selected
    for title: String in library.entries:
        var index := profile_list.add_item(title)
        profile_list.set_item_auto_translate_mode(index, Node.AUTO_TRANSLATE_MODE_DISABLED)
        if title == selected:
            profile_list.select(index)
            profile_list.ensure_current_is_visible()


func _profile_selected() -> String:
    var indices := profile_list.get_selected_items()
    return "" if indices.is_empty() else profile_list.get_item_text(indices[0])


func _store_profile(rename: bool) -> void:
    var previous := _profile_selected() if rename else ""
    if rename and previous.is_empty():
        status.text = "Selecione o perfil a renomear."
        return
    var title := profile_name.text.strip_edges()
    status.text = tr(library.store(title,library.copy_of(previous) if rename else draft,previous))
    if status.text.is_empty():
        _profiles_refresh(title)
        status.text = "Perfil renomeado." if rename else "Cópia salva."


func _load_profile() -> void:
    var saved := library.copy_of(_profile_selected())
    if saved.is_empty():
        status.text = "Selecione um perfil."
        return
    draft = saved
    history.clear()
    future.clear()
    _sync()
    status.text = "Rascunho carregado. Clique em Aplicar para usar."


func _confirm_delete() -> void:
    deletion_target = _profile_selected()
    if deletion_target.is_empty():
        status.text = "Selecione o perfil a excluir."
        return
    deletion.dialog_text = tr("Excluir “%s” permanentemente?") % deletion_target
    deletion.popup_centered()


func _delete_profile() -> void:
    status.text = tr(library.remove(deletion_target))
    deletion_target = ""
    if status.text.is_empty():
        _profiles_refresh()
        status.text = "Perfil excluído."
