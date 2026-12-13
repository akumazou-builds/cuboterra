extends TextureRect
## Retrato independente do mundo, atualizado apenas ao equipar ou girar.
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

var viewport: SubViewport
var model: Node3D
var _hands: Array[MeshInstance3D] = []
var _armor: Array[MeshInstance3D] = []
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
    for part in model.find_children("*", "MeshInstance3D", true, false):
        if part.material_override == player.world.mat_opaque:
            part.material_override = _atlas_material
    for leg in player._avatar_legs:
        _counterpart(player._avatar, leg).rotation = Vector3.ZERO
    var face: Node3D = _counterpart(player._avatar, player._avatar_head)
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
    if model == null:
        _build(player)
    _atlas_material.albedo_texture = Atlas.get_texture()
    var index := 0
    for item in [player._held_world, player._left_world_item]:
        var copy: MeshInstance3D = _hands[index]
        copy.mesh = item.mesh
        copy.transform = item.transform
        var arm: Node3D = copy.get_parent().get_parent()
        arm.rotation = Vector3(0.48 if item.mesh != null else 0.0, 0, 0.14 if index == 0 else -0.14)
        index += 1
    index = 0
    for pieces in player._armor:
        for part in pieces:
            _armor[index].visible = part.visible
            _armor[index].material_override = part.material_override
            index += 1
    viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        model.rotation.y = wrapf(model.rotation.y + event.relative.x * 0.018, 0.0, TAU)
        viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
        accept_event()
