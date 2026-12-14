extends RefCounted
## RGB8 comprimido no mesmo formato dos quadros. Cache limitado por desenho.
static var cache := {}


static func texture(art: String) -> ImageTexture:
    if art.is_empty() or art.length()>66000:
        return null
    if cache.has(art):
        return cache[art]
    var bytes := Marshalls.base64_to_raw(art)
    if bytes.is_empty():
        return null
    var pixels := bytes.decompress(49152,FileAccess.COMPRESSION_DEFLATE)
    if pixels.size()!=49152:
        return null
    var image := Image.create_from_data(128,128,false,Image.FORMAT_RGB8,pixels)
    var result := ImageTexture.create_from_image(image)
    if cache.size()>=16:
        cache.erase(cache.keys()[0])
    cache[art] = result
    return result


static func apply(item: MeshInstance3D, art: String) -> void:
    var panel := item.get_node_or_null("Brasao") as MeshInstance3D
    var paint := texture(art)
    if paint==null:
        if panel!=null:
            panel.hide()
            panel.material_override = null
        return
    if panel==null:
        panel = MeshInstance3D.new()
        panel.name = "Brasao"
        var face := QuadMesh.new()
        face.size = Vector2(.50,.50)
        panel.mesh = face
        panel.position = Vector3(0,.05,-.034)
        panel.rotation.y = PI
        panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        item.add_child(panel)
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    mat.albedo_texture = paint
    panel.material_override = mat
    panel.show()
