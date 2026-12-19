extends RefCounted
## Inicia a superfície comum sem compartilhar o estado mutável entre modelos.


static func triangles(material: Material) -> SurfaceTool:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_material(material)
    return surface


static func add_triangle(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
    s.set_color(tint)
    s.set_normal((c - a).cross(b - a).normalized())
    s.add_vertex(a)
    s.add_vertex(b)
    s.add_vertex(c)
