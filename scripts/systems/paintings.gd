extends Node3D

const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const PALETTE := ["ead8ad","342622","805233","af392c","ce743e","dbaa46","536033","315449","355677","603d60","908577","fff4cd"]
const UI = preload("res://scripts/ui/ui_theme.gd")
const Catalog = preload("res://scripts/systems/village_painting_catalog.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const HOME_ART := ["bee_seal", "snow_marker", "village_bread", "forge", "quiet_lake", "ness_trace", "squirrel", "swamp", "mage", "wheat"]

var frames := {}
var _cell_owner := {}
var _village_frames := {}
var _removed_village_frames := {}
var _plans := {}
var _world
var _picker: AcceptDialog

var pigment := 1
var previous := Vector2i(-1, -1)


func use(actor, target: Dictionary, item: int) -> bool:
    var pos: Vector3i = target.pos
    var face: Vector3i = target.normal
    if face.y != 0 or face == Vector3i.ZERO:
        return false
    var key := Vector4i(pos.x, pos.y, pos.z, face.x + 2 * face.z)
    key = _cell_owner.get(key, key)
    if item == Ids.SHIELD and frames.has(key):
        var stack = actor.inventory.get_stack(actor.active_slot())
        var frame: Dictionary = frames[key]
        if frame.rgb.is_empty():
            var shield_image: Image = frame.image
            if shield_image.get_size() != Vector2i(128, 128):
                shield_image = shield_image.duplicate()
                shield_image.resize(128, 128, Image.INTERPOLATE_NEAREST)
            frame.rgb = Marshalls.raw_to_base64(shield_image.get_data().compress(FileAccess.COMPRESSION_DEFLATE))
        stack.art = frame.rgb
        actor.inventory.changed.emit()
        actor.message.emit(tr("Pintura copiada para o escudo."))
        return true
    if item == Ids.BRUSH and frames.has(key):
        if frames[key].preset.is_empty():
            edit(frames[key])
        else:
            actor.message.emit(tr("Use uma tela em branco para pintar com o pincel."))
        return true
    if item != Ids.PAINTING or frames.has(key) or not Blocks.is_solid_block(target.id):
        return false
    if _world != null and actor.player.sneaking:
        _choose_art(actor, key, face)
        return true
    var front := pos + face
    if actor.world.get_block(front.x, front.y, front.z) != Ids.AIR:
        return false
    var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
    image.fill(Color(PALETTE[0]))
    hang(key, face, image)
    if not actor.creative:
        actor.inventory.consume_from_slot(actor.active_slot(), 1)
    return true


func hang(key: Vector4i, face: Vector3i, image: Image, preset := "", village := false) -> void:
    var size: Vector2i = Vector2i.ONE if preset.is_empty() else Catalog.WORKS[preset][1]
    var side := Vector3i(face.z, 0, -face.x)
    var coverage := _coverage(key, face, size)
    for cell in coverage:
        if _cell_owner.has(cell):
            return
    for cell in coverage:
        _cell_owner[cell] = key

    var frame := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(size.x - 0.02, size.y - 0.02, 0.05)
    frame.mesh = box
    var wood := StandardMaterial3D.new()
    wood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    wood.albedo_color = Color("754326")
    frame.material_override = wood
    frame.position = Vector3(key.x, key.y, key.z) + Vector3.ONE * 0.5 + Vector3(face) * 0.526
    frame.position += Vector3(side) * ((size.x - 1) * 0.5) + Vector3.UP * ((size.y - 1) * 0.5)
    frame.rotation.y = atan2(face.x, face.z)
    frame.visibility_range_end = 96.0
    add_child(frame)
    var canvas := MeshInstance3D.new()
    var quad := QuadMesh.new()
    quad.size = Vector2(size) - Vector2.ONE * 0.12
    canvas.mesh = quad
    canvas.position.z = 0.027
    canvas.visibility_range_end = 96.0
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    mat.albedo_texture = ImageTexture.create_from_image(image)
    canvas.material_override = mat
    frame.add_child(canvas)
    frames[key] = {"node": frame, "image": image, "texture": mat.albedo_texture, "rgb": "",
        "preset": preset, "village": village, "coverage": coverage}



func take(actor, target: Dictionary) -> bool:
    if target.is_empty():
        return false
    var p: Vector3i = target.pos
    var n: Vector3i = target.normal
    var key := Vector4i(p.x, p.y, p.z, n.x + 2 * n.z)
    key = _cell_owner.get(key, key)
    if not frames.has(key):
        return false
    remove_frame(key, true)
    if not actor.creative:
        actor._give_harvest(Ids.PAINTING, 1)
    return true


func remove_frame(key: Vector4i, remember_removal := false) -> void:
    if not frames.has(key):
        return
    var frame: Dictionary = frames[key]
    if frame.village and remember_removal:
        _removed_village_frames[key] = true
    for cell in frame.coverage:
        _cell_owner.erase(cell)
    frame.node.queue_free()
    frames.erase(key)


static func _coverage(key: Vector4i, face: Vector3i, size: Vector2i) -> Array[Vector4i]:
    var cells: Array[Vector4i] = []
    for y in size.y:
        for x in size.x:
            cells.append(Vector4i(key.x + face.z*x, key.y + y, key.z - face.x*x, key.w))
    return cells


static func _chunk(pos: Vector3i) -> Vector2i:
    return Vector2i(pos.x >> 4, pos.z >> 4)


func _fit(key: Vector4i, face: Vector3i, size: Vector2i, home := false) -> bool:
    var owner := _chunk(Vector3i(key.x, key.y, key.z))
    for cell in _coverage(key, face, size):
        var wall := Vector3i(cell.x, cell.y, cell.z)
        var front := wall + face
        if _cell_owner.has(cell) or wall.y <= 0 or wall.y >= 128:
            return false
        if home and (_chunk(wall) != owner or _chunk(front) != owner):
            return false
        if not _world.is_simulation_active(wall.x, wall.z) or not _world.is_simulation_active(front.x, front.z):
            return false
        var id: int = _world.get_block(wall.x, wall.y, wall.z)
        if not _is_wall(id):
            return false
        if _world.get_block(front.x, front.y, front.z) != Ids.AIR:
            return false
    return true


static func _is_wall(id: int) -> bool:
    return Blocks.is_solid_block(id) and Blocks.shape_of(id) == Blocks.SHAPE_CUBE and Blocks.selection_box(id).size == Vector3.ONE


## An edit at the wall or immediately in front of any occupied face can
## remove a mural. Use the full coverage index, not just frame anchors.
func occupies_edit_cell(pos: Vector3i) -> bool:
    if _cell_owner.is_empty():
        return false
    for face: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
        var code := face.x + 2 * face.z
        var wall := pos - face
        if _cell_owner.has(Vector4i(pos.x, pos.y, pos.z, code)) or _cell_owner.has(Vector4i(wall.x, wall.y, wall.z, code)):
            return true
    return false


func support_changed(pos: Vector3i, _old: int, id: int) -> void:
    if frames.is_empty():
        return
    for face in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
        for wall: Vector3i in [pos, pos - face]:
            if wall == pos and _is_wall(id) or wall != pos and id == Ids.AIR:
                continue
            var cell := Vector4i(wall.x, wall.y, wall.z, face.x + 2 * face.z)
            if not _cell_owner.has(cell):
                continue
            var key: Vector4i = _cell_owner[cell]
            remove_frame(key, true)
            get_parent().drops.spawn(Vector3(wall) + Vector3.ONE * 0.5 + Vector3(face) * 0.52, Ids.PAINTING, 1)


func setup_village(world) -> void:
    _world = world
    world.simulation_activated.connect(_decorate_chunk)
    world.simulation_deactivated.connect(_undecorate_chunk)


func _village_plan(region: Vector2i) -> Dictionary:
    var town := Villages.plan(_world.generator, region)
    if town.is_empty():
        return {}
    var index := {}
    for plot: Array in town.plots.values():
        var role: String = town.roles[plot[2]]
        if role not in ["Casa", "Sobrado", "Prefeitura", "Taverna", "Ferraria", "Padaria", "Carpintaria"]:
            continue
        if int(town.get("enchanter_lot", -1)) == int(plot[2]):
            continue
        var a: Vector3i = plot[0]
        var front: Vector2i = plot[1]
        var face := Vector3i(front.x, 0, front.y)
        var side := Vector3i(front.y, 0, -front.x)
        var wall_center := a - 3 * face
        var preset: String = HOME_ART[posmod(int(plot[3]) * 3 + int(plot[2]), HOME_ART.size())]
        var size: Vector2i = Catalog.WORKS[preset][1]
        # Leva a tag do lote a uma âncora única, sem mudar blocos nem terreno.
        var wall := wall_center - side * (size.x >> 1) + Vector3i.UP * (3 - size.y)
        var key := Vector4i(wall.x, wall.y, wall.z, face.x + 2 * face.z)
        var chunk := _chunk(wall)
        if not index.has(chunk):
            index[chunk] = []
        index[chunk].append([key, face, size, preset])
        # Um novo ponto de decoração, sem trocar a obra antiga ou sua
        # chave de remoção em mundos que já têm quadros da primeira coleção.
        if int(plot[3]) % 3 != 0:
            continue
        var small: String = {"Ferraria":"hammer_sparks","Padaria":"orchard_apiary",
            "Taverna":"alchemist_desk","Carpintaria":"oak_squirrel"}.get(
            role, ["oak_squirrel","firefly_walk","orchard_apiary"][int(plot[3]) % 7 % 3])
        var width := 3 + int(plot[3]) % 2
        var side_wall := a - side * width + face * 2 + Vector3i.UP
        var side_key := Vector4i(side_wall.x, side_wall.y, side_wall.z, side.x + 2 * side.z)
        var side_chunk := _chunk(side_wall)
        if not index.has(side_chunk):
            index[side_chunk] = []
        index[side_chunk].append([side_key, side, Catalog.WORKS[small][1], small])
    return index


func _decorate_chunk(chunk: Vector2i) -> void:
    var region := Vector2i(chunk.x >> 4, chunk.y >> 4)
    if not _plans.has(region):
        # Bounded cache; queries occur only when a chunk activates.
        if _plans.size() >= 16:
            _plans.erase(_plans.keys()[0])
        _plans[region] = _village_plan(region)
    var plan: Dictionary = _plans[region]
    for record: Array in plan.get(chunk, []):
        var key: Vector4i = record[0]
        var face: Vector3i = record[1]
        var size: Vector2i = record[2]
        var preset: String = record[3]
        if _removed_village_frames.has(key) or not _fit(key, face, size, true):
            continue
        hang(key, face, Catalog.image(preset), preset, true)
        if not _village_frames.has(chunk):
            _village_frames[chunk] = []
        _village_frames[chunk].append(key)


func _undecorate_chunk(chunk: Vector2i) -> void:
    for key: Vector4i in _village_frames.get(chunk, []):
        if frames.has(key) and frames[key].village:
            remove_frame(key)
    _village_frames.erase(chunk)


func _choose_art(actor, key: Vector4i, face: Vector3i) -> void:
    if is_instance_valid(_picker):
        return
    var game := get_parent().get_parent()
    var slot: int = actor.active_slot()
    _picker = AcceptDialog.new()
    _picker.theme = UI.get_theme()
    _picker.title = tr("Escolher quadro")
    _picker.ok_button_text = tr("Pendurar")
    _picker.process_mode = Node.PROCESS_MODE_ALWAYS
    var column := VBoxContainer.new()
    _picker.add_child(column)
    var hint := Label.new()
    hint.text = tr("Use o canto inferior esquerdo de uma parede livre.")
    column.add_child(hint)
    var options := OptionButton.new()
    column.add_child(options)
    var ids: Array = []
    for id: String in Catalog.WORKS:
        var entry: Array = Catalog.WORKS[id]
        var size: Vector2i = entry[1]
        if _fit(key, face, size):
            ids.append(id)
            options.add_item("%s · %d × %d" % [tr(entry[0]), size.x, size.y])
    if ids.is_empty():
        _picker.free()
        actor.message.emit(tr("Não há espaço livre nessa face da parede."))
        return
    options.get_popup().max_size = Vector2i(520, 400)
    options.select(0)
    var preview := TextureRect.new()
    preview.texture = ImageTexture.create_from_image(Catalog.image(ids[0]))
    preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    preview.custom_minimum_size = Vector2(300, 192)
    column.add_child(preview)
    options.item_selected.connect(func(index: int):
        preview.texture = ImageTexture.create_from_image(Catalog.image(ids[index])))
    _picker.confirmed.connect(func():
        var id: String = ids[options.selected]
        var stack = actor.inventory.get_stack(slot)
        if stack != null and stack.id == Ids.PAINTING and _fit(key, face, Catalog.WORKS[id][1]):
            hang(key, face, Catalog.image(id), id)
            if not actor.creative:
                actor.inventory.consume_from_slot(slot, 1))
    _picker.visibility_changed.connect(func():
        if is_instance_valid(_picker) and not _picker.visible:
            get_tree().paused = false
            game.set_gameplay(true)
            _picker.queue_free()
            _picker = null)
    game.set_gameplay(false)
    get_tree().paused = true
    add_child(_picker)
    _picker.popup_centered()


func edit(frame: Dictionary) -> void:
    var game := get_parent().get_parent()
    game.set_gameplay(false)
    get_tree().paused = true
    previous = Vector2i(-1, -1)
    var dialog := AcceptDialog.new()
    dialog.theme = UI.get_theme()
    dialog.title = tr("Ateliê • 128 × 128")
    dialog.ok_button_text = tr("Concluir")
    dialog.process_mode = Node.PROCESS_MODE_ALWAYS
    var layout := VBoxContainer.new()
    dialog.add_child(layout)
    var view := TextureRect.new()
    view.texture = frame.texture
    view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    view.custom_minimum_size = Vector2.ONE * 384
    view.stretch_mode = TextureRect.STRETCH_SCALE
    view.gui_input.connect(draw_stroke.bind(view, frame))
    layout.add_child(view)
    var row := HBoxContainer.new()
    layout.add_child(row)
    var group := ButtonGroup.new()
    for i in PALETTE.size():
        var button := Button.new()
        button.toggle_mode = true
        button.button_group = group
        button.button_pressed = i == pigment
        button.custom_minimum_size = Vector2(28, 30)
        for state in ["normal", "hover", "pressed"]:
            var style := StyleBoxFlat.new()
            style.bg_color = Color(PALETTE[i])
            style.set_border_width_all(3 if state == "pressed" else 1)
            style.border_color = Color.WHITE if state != "normal" else Color.BLACK
            button.add_theme_stylebox_override(state, style)
        button.pressed.connect(func(): pigment = i)
        row.add_child(button)
    dialog.visibility_changed.connect(func():
        if not dialog.visible:
            get_tree().paused = false
            game.set_gameplay(true)
            dialog.queue_free()
    )
    add_child(dialog)
    dialog.popup_centered()


func draw_stroke(event: InputEvent, view: TextureRect, frame: Dictionary) -> void:
    if not event is InputEventMouse:
        return
    if event is InputEventMouseButton:
        previous = Vector2i(-1, -1)
    if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        return
    var pixel := Vector2i((event.position / view.size * 128.0).floor())
    if not Rect2i(0, 0, 128, 128).has_point(pixel):
        previous = Vector2i(-1, -1)
        return
    if previous.x < 0:
        previous = pixel
    var diff := (pixel - previous).abs()
    var steps := maxi(1, maxi(diff.x, diff.y))
    for i in range(steps + 1):
        var point := Vector2i(Vector2(previous).lerp(Vector2(pixel), float(i) / steps).round())
        frame.image.set_pixelv(point, Color(PALETTE[pigment]))
    frame.rgb = ""
    frame.texture.update(frame.image)
    previous = pixel


func save_to(out: Dictionary) -> void:
    for key: Vector4i in _removed_village_frames:
        out["removed_art" + str(key)] = {"type": 7, "wall": [key.x,key.y,key.z,key.w], "removed": true}
    for key in frames:
        var frame: Dictionary = frames[key]
        if frame.village:
            continue
        if not frame.preset.is_empty():
            out["art" + str(key)] = {"type": 7, "wall": [key.x,key.y,key.z,key.w], "preset": frame.preset}
            continue
        if frame.rgb.is_empty():
            var data: PackedByteArray = frame.image.get_data()
            frame.rgb = Marshalls.raw_to_base64(data.compress(FileAccess.COMPRESSION_DEFLATE))
        out["art" + str(key)] = {"type": 7, "wall": [key.x,key.y,key.z,key.w], "rgb": frame.rgb}


func restore(entities: Dictionary) -> void:
    for entry in entities.values():
        if not entry is Dictionary or entry.get("type") != 7:
            continue
        var a = entry.get("wall")
        if not a is Array or a.size() != 4 or not int(a[3]) in [-2,-1,1,2]:
            continue
        var key := Vector4i(int(a[0]),int(a[1]),int(a[2]),int(a[3]))
        if entry.get("removed", false) == true:
            _removed_village_frames[key] = true
            continue
        var face := Vector3i(key.w,0,0) if absi(key.w) == 1 else Vector3i(0,0,signi(key.w))
        var preset := str(entry.get("preset", ""))
        if Catalog.WORKS.has(preset) and not frames.has(key):
            hang(key, face, Catalog.image(preset), preset)
            continue
        var bytes: PackedByteArray = Marshalls.base64_to_raw(str(entry.get("rgb","")))
        if bytes.is_empty() or frames.has(key):
            continue
        var data := bytes.decompress(49152, FileAccess.COMPRESSION_DEFLATE)
        if data.size() == 49152:
            hang(key, face, Image.create_from_data(128,128,false,Image.FORMAT_RGB8,data))
            if frames.has(key):
                frames[key].rgb = str(entry.rgb)
