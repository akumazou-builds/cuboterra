extends RefCounted
## Desenho em lote usado pela praça, pelas geodas e pelos moinhos.
static func create(parent: Node, parts: Array, luminous := false) -> MultiMeshInstance3D:
    var inst := MultiMeshInstance3D.new()
    var mesh := MultiMesh.new()
    mesh.transform_format = MultiMesh.TRANSFORM_3D
    mesh.use_colors = true
    mesh.mesh = BoxMesh.new()
    mesh.instance_count = parts.size()
    for i in parts.size():
        var part: Array = parts[i]
        var basis := Basis.from_scale(Vector3(part[3],part[4],part[5])).rotated(Vector3.RIGHT,part[6])
        mesh.set_instance_transform(i,Transform3D(basis,Vector3(part[0],part[1],part[2])))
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
    parent.add_child(inst)
    return inst
