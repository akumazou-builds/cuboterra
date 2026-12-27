extends MultiMeshInstance3D
## Cubos da fauna ambiente. A capacidade é fixa e as cores usam a convenção de cada modelo.
var _count := 0
var _root := Transform3D.IDENTITY


func _setup_batch(capacity: int, srgb: bool) -> void:
    multimesh = MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.use_colors = true
    multimesh.mesh = BoxMesh.new()
    multimesh.instance_count = capacity
    multimesh.visible_instance_count = 0
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var mat := StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = srgb
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material_override = mat


func _box(p: Vector3, size: Vector3, tint: Color, roll := 0.0) -> void:
    var basis := Basis.from_scale(size)
    if roll != 0.0:
        basis = Basis(Vector3.BACK,roll)*basis
    multimesh.set_instance_transform(_count,_root*Transform3D(basis,p))
    multimesh.set_instance_color(_count,tint)
    _count += 1
