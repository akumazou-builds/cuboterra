extends RefCounted
## Geometria compartilhada pela cama e por quem deita. O +Y do modelo em pé
## aponta para a cabeceira e a face local -Z fica voltada para cima.
const MATTRESS_TOP := .41
const PILLOW_AT := Vector3(.18, MATTRESS_TOP, .11)
const PILLOW_SIZE := Vector3(.64, .09, .21)
const PILLOW_TOP := MATTRESS_TOP + PILLOW_SIZE.y
const PILLOW_ALONG := PILLOW_AT.z + PILLOW_SIZE.z * .5 - .5
const SUPPORT_GAP := .003


static func pillow_center(head: Vector3i, direction: Vector3) -> Vector3:
    return Vector3(head) + Vector3(.5, PILLOW_TOP, .5) + direction * PILLOW_ALONG


static func laid_on_bed(head: Vector3i, direction: Vector3, anatomy_head_y: float, back_depth: float, scale := 1.0) -> Transform3D:
    var basis := Basis(direction.cross(Vector3.UP), -direction, Vector3.DOWN)
    var anchor := pillow_center(head, direction) + direction * (anatomy_head_y * scale)
    anchor.y = head.y + MATTRESS_TOP + back_depth + SUPPORT_GAP
    return Transform3D(basis.scaled(Vector3.ONE * scale), anchor)


static func head_lift(back_depth: float, head_depth: float) -> float:
    return PILLOW_TOP - MATTRESS_TOP + head_depth - back_depth


static func rear_depth(mesh: MeshInstance3D) -> float:
    return (mesh.transform * mesh.get_aabb()).end.z
