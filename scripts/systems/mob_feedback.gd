extends RefCounted
## Nenhum material compartilhado do atlas é modificado.
static var _red: StandardMaterial3D

static func flash(visual: Node3D) -> void:
    if _red == null:
        _red = StandardMaterial3D.new()
        _red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        _red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        _red.albedo_color = Color(1.0, 0.035, 0.025, 0.58)
    var parts := visual.find_children("*", "MeshInstance3D", true, false)
    for part in parts:
        part.material_overlay = _red
    var tween := visual.create_tween()
    tween.tween_interval(0.19)
    tween.tween_callback(func():
        for part in parts:
            if is_instance_valid(part):
                part.material_overlay = null)


static func fall(actor: Node3D, radius: float) -> void:
    actor.set_physics_process(false)
    var tween := actor.create_tween()
    tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
    tween.tween_property(actor, "rotation:z", PI * 0.49, 0.34)
    tween.parallel().tween_property(actor, "position:y", actor.position.y + radius, 0.34)
    tween.tween_interval(0.12)
    tween.tween_property(actor, "scale", Vector3.ONE * 0.01, 0.18)
    tween.tween_callback(actor.queue_free)
