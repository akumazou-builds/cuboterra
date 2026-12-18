extends RefCounted
## RGB8 comprimido no mesmo formato dos quadros. Cache limitado por desenho.
const ShieldMesh = preload("res://scripts/player/shield_mesh.gd")

# Mesma ordem de renderização das mãos. A pintura é amostrada na própria
# malha, sem uma placa desenhada por cima da mão no modo primeira pessoa.
const VIEW_SHADER := """
shader_type spatial;
render_mode unshaded;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D shield_paint : source_color, filter_nearest, repeat_disable;
uniform bool show_shield_paint = false;
uniform float view_light = 1.0;

void vertex() {
    vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
    clip.z = mix(clip.z, clip.w, 0.96);
    POSITION = clip;
}

void fragment() {
    vec4 texel = texture(atlas, UV);
    if (show_shield_paint && UV2.x >= 0.0) {
        texel = texture(shield_paint, UV2);
    }
    if (texel.a < 0.5) {
        discard;
    }
    ALBEDO = texel.rgb * mix(0.32, 1.0, COLOR.b) * max(view_light, 0.52);
}
"""

static var cache := {}
static var _view_shader: Shader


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
    var paint := texture(art)
    var mat: StandardMaterial3D
    if paint != null:
        mat = StandardMaterial3D.new()
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
        mat.albedo_texture = paint
    _set_face(item, "Brasao", ShieldMesh.FRONT_SIZE, ShieldMesh.FRONT_CENTER, PI, mat)
    _set_face(item, "InsigniaInterna", ShieldMesh.BACK_SIZE, ShieldMesh.BACK_CENTER, 0.0, mat)


static func apply_view(item: MeshInstance3D, art: String) -> void:
    var view := item.material_override as ShaderMaterial
    if view == null:
        return
    var paint := texture(art)
    if _view_shader == null or view.shader != _view_shader:
        if paint == null:
            return
        var atlas: Variant = view.get_shader_parameter("atlas")
        var light: Variant = view.get_shader_parameter("view_light")
        if _view_shader == null:
            _view_shader = Shader.new()
            _view_shader.code = VIEW_SHADER
        view.shader = _view_shader
        view.set_shader_parameter("atlas", atlas)
        if light != null:
            view.set_shader_parameter("view_light", light)
    view.set_shader_parameter("shield_paint", paint)
    view.set_shader_parameter("show_shield_paint", paint != null)


static func _set_face(item: MeshInstance3D, label: StringName, size: Vector2, at: Vector3,
        yaw: float, mat: StandardMaterial3D) -> void:
    var panel := item.get_node_or_null(NodePath(label)) as MeshInstance3D
    if mat == null:
        if panel != null:
            panel.hide()
            panel.material_override = null
        return
    if panel == null:
        panel = MeshInstance3D.new()
        panel.name = label
        var face := QuadMesh.new()
        face.size = size
        panel.mesh = face
        panel.position = at
        panel.rotation.y = yaw
        panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        item.add_child(panel)
    panel.material_override = mat
    panel.show()
