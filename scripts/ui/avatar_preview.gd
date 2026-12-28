extends TextureRect
## Retrato independente do mundo, atualizado apenas ao equipar ou girar.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

var _revision := -1
var _hair: Array[MeshInstance3D] = []
var viewport: SubViewport
var model: Node3D
var face: Node3D
var _last_look := Vector2.INF
var _hands: Array[MeshInstance3D] = []
var _armor: Array[MeshInstance3D] = []
var _extras := []
var _atlas_material := StandardMaterial3D.new()


func _init() -> void:
    custom_minimum_size = Vector2(164, 184)
    expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    tooltip_text = self.tr("Arraste para girar")
    self.mouse_default_cursor_shape = Control.CURSOR_DRAG


# duplicate() troca os nomes automáticos. A hierarquia conserva a ordem dos filhos.
func _counterpart(source: Node, part: Node) -> Node:
    if part == source:
        return model
    return _counterpart(source, part.get_parent()).get_child(part.get_index())


func _build(player: Node) -> void:
    viewport = SubViewport.new()
    viewport.size = Vector2i(328, 368)
    viewport.own_world_3d = true
    viewport.transparent_bg = true
    viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    add_child(viewport)
    texture = viewport.get_texture()
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 2.28
    camera.position = Vector3(0, 1.35, 4)
    camera.rotation.x = -0.10
    viewport.add_child(camera)
    model = player._avatar.duplicate(0)
    model.transform = Transform3D.IDENTITY
    model.rotation.y = PI - 0.32
    model.show()
    viewport.add_child(model)
    _atlas_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _atlas_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
    var skin := StandardMaterial3D.new()
    skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    skin.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    skin.albedo_texture = player.skin_texture
    for piece in [player._collar]+player._shoes:
        _extras.append([piece,_counterpart(player._avatar,piece)])
    for piece in player._hair_parts:
        _hair.append(_counterpart(player._avatar,piece))
    for part in model.find_children("*", "MeshInstance3D", true, false):
        if part.material_override == player.world.mat_skin:
            part.material_override = skin
        elif part.material_override == player.world.mat_opaque:
            part.material_override = _atlas_material
    for joint in player._elbows + player._knees:
        _counterpart(player._avatar,joint.upper).mesh = joint.rest
        _counterpart(player._avatar,joint.lower).hide()
        _counterpart(player._avatar,joint.pivot).rotation = Vector3.ZERO
    for leg in player._avatar_legs:
        var limb := _counterpart(player._avatar, leg) as Node3D
        limb.rotation = Vector3.ZERO
        limb.scale = Vector3.ONE
    for arm in player._avatar_arms:
        _counterpart(player._avatar,arm).position.y = 1.34
    _counterpart(player._avatar,player._face_box).mesh = player._blink_meshes[0]
    face = _counterpart(player._avatar, player._avatar_head)
    face.position.y = player.EYE_STAND
    face.rotation = Vector3.ZERO
    for item in [player._held_world, player._left_world_item]:
        var copy: MeshInstance3D = _counterpart(player._avatar, item)
        copy.material_override = _atlas_material
        copy.get_parent().rotation = Vector3.ZERO
        _hands.append(copy)
    for pieces in player._armor:
        for part in pieces:
            _armor.append(_counterpart(player._avatar, part))


func sync(player: Node) -> void:
    if _revision != player.skin_revision:
        if viewport != null:
            viewport.queue_free()
            _hands.clear()
            _armor.clear()
            _hair.clear()
            _extras.clear()
        _revision = player.skin_revision
        _build(player)
    for pair in _extras:
        pair[1].visible = pair[0].visible
    for i in _hair.size():
        _hair[i].visible = player._hair_parts[i].visible
    _atlas_material.albedo_texture = Atlas.get_texture()
    var index := 0
    for item in [player._held_world, player._left_world_item]:
        var copy: MeshInstance3D = _hands[index]
        copy.mesh = item.mesh
        copy.transform = item.transform
        copy.material_override = item.material_override if item.material_override is StandardMaterial3D else _atlas_material
        preload("res://scripts/player/shield_art.gd").apply(copy,player.right_art if index==0 else player.left_art)
        var arm: Node3D = copy.get_parent().get_parent().get_parent()
        arm.rotation = Vector3(0.48 if item.mesh != null else 0.0, 0, 0.14 if index == 0 else -0.14)
        index += 1
    index = 0
    for pieces in player._armor:
        for part in pieces:
            _armor[index].mesh = part.mesh
            _armor[index].visible = part.visible
            _armor[index].material_override = part.material_override
            index += 1
    viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func follow(pointer: Vector2) -> void:
    if model == null:
        return
    var diff := pointer - (global_position + size * Vector2(.5,.23))
    var yaw := atan(diff.x / 210.0)
    var pitch := -atan(diff.y / 260.0)
    var turn := PI + yaw * .30
    var look := Vector3(clampf(pitch,-.52,.50), yaw * .65, 0)
    var pose := Vector2(look.x,look.y)
    if pose == _last_look:
        return
    _last_look = pose
    model.rotation.y = turn
    face.rotation = look
    viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func reset_pose() -> void:
    _last_look = Vector2.INF
    if model != null:
        model.rotation.y = PI - .32
        face.rotation = Vector3.ZERO


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        _last_look = Vector2.INF
        model.rotation.y = wrapf(model.rotation.y + event.relative.x * 0.018, 0.0, TAU)
        viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
        accept_event()
