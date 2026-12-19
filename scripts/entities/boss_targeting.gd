extends RefCounted
## Regras comuns de mira. Cada chefe define sua arena e volumes de acerto.


static func target_available(world: Variant, target: Variant, bounds: AABB, creative_practice: bool, require_finite := false) -> bool:
    if not is_instance_valid(world) or not is_instance_valid(target) or target.is_queued_for_deletion():
        return false
    if target.get("spectator") == true or (not creative_practice and target.get("creative") == true):
        return false
    var position: Vector3 = target.global_position
    if (require_finite and not position.is_finite()) or not bounds.has_point(position):
        return false
    var stats: Variant = target.get("stats")
    return not stats is Object or stats.get("dead") != true


static func raycast_distance(boss: Node3D, volumes: Array, origin: Vector3, direction: Vector3, max_distance: float) -> float:
    if not is_finite(max_distance) or max_distance <= 0.0:
        return -1.0
    if not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
        return -1.0
    var a := boss.to_local(origin)
    var b := boss.to_local(origin + direction.normalized() * max_distance)
    var nearest := INF
    for volume: AABB in volumes:
        if volume.has_point(a):
            return 0.0
        var hit: Variant = volume.intersects_segment(a, b)
        if hit != null:
            nearest = minf(nearest, origin.distance_to(boss.to_global(hit)))
    return nearest if is_finite(nearest) else -1.0
