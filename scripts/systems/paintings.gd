extends Node3D

const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const PALETTE := ["ead8ad","342622","805233","af392c","ce743e","dbaa46","536033","315449","355677","603d60","908577","fff4cd"]
var frames := {}
var pigment := 1
var previous := Vector2i(-1, -1)


func use(actor, target: Dictionary, item: int) -> bool:
    var pos: Vector3i = target.pos
    var face: Vector3i = target.normal
    if face.y != 0 or face == Vector3i.ZERO:
        return false
    var key := Vector4i(pos.x, pos.y, pos.z, face.x + 2 * face.z)
    if item == Ids.SHIELD and frames.has(key):
        var stack = actor.inventory.get_stack(actor.active_slot())
        var frame: Dictionary = frames[key]
        if frame.rgb.is_empty():
            frame.rgb = Marshalls.raw_to_base64(frame.image.get_data().compress(FileAccess.COMPRESSION_DEFLATE))
        stack.art = frame.rgb
        actor.inventory.changed.emit()
        actor.message.emit("Pintura copiada para o escudo.")
        return true
    if item == Ids.BRUSH and frames.has(key):
        edit(frames[key])
        return true
    if item != Ids.PAINTING or frames.has(key) or not Blocks.is_solid_block(target.id):
        return false
    var front := pos + face
    if actor.world.get_block(front.x, front.y, front.z) != Ids.AIR:
        return false
    var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
    image.fill(Color(PALETTE[0]))
    hang(key, face, image)
    if not actor.creative:
        actor.inventory.consume_from_slot(actor.active_slot(), 1)
    return true


func hang(key: Vector4i, face: Vector3i, image: Image) -> void:
    var frame := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(0.98, 0.98, 0.05)
    frame.mesh = box
    var wood := StandardMaterial3D.new()
    wood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    wood.albedo_color = Color("754326")
    frame.material_override = wood
    frame.position = Vector3(key.x, key.y, key.z) + Vector3.ONE * 0.5 + Vector3(face) * 0.526
    frame.rotation.y = atan2(face.x, face.z)
    frame.visibility_range_end = 96.0
    add_child(frame)
    var canvas := MeshInstance3D.new()
    var quad := QuadMesh.new()
    quad.size = Vector2.ONE * 0.88
    canvas.mesh = quad
    canvas.position.z = 0.027
    canvas.visibility_range_end = 96.0
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    mat.albedo_texture = ImageTexture.create_from_image(image)
    canvas.material_override = mat
    frame.add_child(canvas)
    frames[key] = {"node": frame, "image": image, "texture": mat.albedo_texture, "rgb": ""}


func take(actor, target: Dictionary) -> bool:
    if target.is_empty():
        return false
    var p: Vector3i = target.pos
    var n: Vector3i = target.normal
    var key := Vector4i(p.x, p.y, p.z, n.x + 2 * n.z)
    if not frames.has(key):
        return false
    remove_frame(key)
    if not actor.creative:
        actor._give_harvest(Ids.PAINTING, 1)
    return true


func remove_frame(key: Vector4i) -> void:
    frames[key].node.queue_free()
    frames.erase(key)


func support_changed(pos: Vector3i, _old: int, id: int) -> void:
    if frames.is_empty():
        return
    for face in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
        var wall: Vector3i = pos if not Blocks.is_solid_block(id) else pos - face
        var key := Vector4i(wall.x, wall.y, wall.z, face.x + 2 * face.z)
        if frames.has(key):
            remove_frame(key)
            get_parent().drops.spawn(Vector3(wall) + Vector3.ONE * 0.5 + Vector3(face), Ids.PAINTING, 1)


func edit(frame: Dictionary) -> void:
    var game := get_parent().get_parent()
    game.set_gameplay(false)
    get_tree().paused = true
    previous = Vector2i(-1, -1)
    var dialog := AcceptDialog.new()
    dialog.title = "Ateliê • 128 × 128"
    dialog.ok_button_text = "Concluir"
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
    for key in frames:
        var frame: Dictionary = frames[key]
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
        var bytes: PackedByteArray = Marshalls.base64_to_raw(str(entry.get("rgb","")))
        if bytes.is_empty() or frames.has(key):
            continue
        var data := bytes.decompress(49152, FileAccess.COMPRESSION_DEFLATE)
        if data.size() == 49152:
            var face := Vector3i(key.w,0,0) if absi(key.w) == 1 else Vector3i(0,0,signi(key.w))
            hang(key, face, Image.create_from_data(128,128,false,Image.FORMAT_RGB8,data))
            frames[key].rgb = str(entry.rgb)
