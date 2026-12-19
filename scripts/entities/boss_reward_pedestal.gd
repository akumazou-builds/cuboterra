extends RefCounted
## Apresentação e caixa de uso dos troféus. Não carrega luz, colisão ou tick.
const Items = preload("res://scripts/systems/item_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")


static func build(cell: Vector3i, item_id: int, node_name: String, stone_color: Color,
        label_color: Color) -> Node3D:
    var pedestal := Node3D.new()
    pedestal.name = node_name
    pedestal.position = Vector3(cell) + Vector3(0.5, 0.0, 0.5)
    var plinth := MeshInstance3D.new()
    var shape := CylinderMesh.new()
    shape.top_radius = 0.30
    shape.bottom_radius = 0.33
    shape.height = 0.14
    shape.radial_segments = 8
    shape.rings = 0
    var stone := StandardMaterial3D.new()
    stone.albedo_color = stone_color
    stone.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shape.material = stone
    plinth.mesh = shape
    plinth.position.y = 0.07
    plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pedestal.add_child(plinth)
    var seal := Sprite3D.new()
    seal.position.y = 0.40
    seal.texture = Atlas.icon(Items.icon_tile(item_id))
    seal.pixel_size = 0.018
    seal.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
    seal.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    seal.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
    seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pedestal.add_child(seal)
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.text = String(TranslationServer.translate("%s\nBotão direito para coletar")) % Items.item_name(item_id)
    label.position.y = 0.91
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.pixel_size = 0.008
    label.font_size = 36
    label.modulate = label_color
    pedestal.add_child(label)
    return pedestal


static func in_view(pedestal: Node3D, origin: Vector3, direction: Vector3, reach: float,
        target: Dictionary) -> bool:
    var box := AABB(pedestal.global_position - Vector3(0.36, 0.0, 0.36), Vector3(0.72, 0.73, 0.72))
    var limit: float = minf(reach, float(target.get("dist", reach)))
    return limit > 0.0 and box.intersects_segment(origin, origin + direction * limit) != null


## O nó deixa de aparecer no mesmo quadro em que o encontro o descarta.
static func dismiss(pedestal: Node3D) -> void:
    if is_instance_valid(pedestal):
        pedestal.hide()
        pedestal.queue_free()
