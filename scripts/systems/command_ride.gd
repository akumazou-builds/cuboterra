extends RefCounted
## Solo-only adapter to the native vehicle lifecycle. No passenger/save changes.
const Ids = preload("res://scripts/core/ids.gd")
const USAGE := "/ride @s <mount @e[type=horse|boat|minecart,limit=1,sort=nearest]|dismount>"
const REACH := 5.0

static func apply(game: Node, args: PackedStringArray) -> String:
    if game._lan_mode or game.hunger_games or not game.started or game._leaving or game.stats.dead or game.player.spectator or game.player.frozen or game.player.seated:
        return _tr("Comando indisponível. Use /help.")
    var player = game.player
    if args.size() == 3 and args[1] == "@s" and args[2] == "dismount":
        if not is_instance_valid(player.mount):
            return _tr("Você não está montado.")
        var exit := _safe_exit(game)
        if not exit.is_finite():
            return _tr("Não há chão seco e livre para desembarcar perto da montaria.")
        player.mount.end_ride()
        player.mount = null
        player.teleport(exit)
        return _tr("Você desmontou.")
    if args.size() != 4 or args[1] != "@s" or args[2] != "mount":
        return _tr("Uso: %s") % USAGE
    var kind := _selector(args[3])
    if kind.is_empty():
        return _tr("Uso: %s") % USAGE
    if is_instance_valid(player.mount):
        return _tr("Desmonte antes de montar em outro veículo.")
    var vehicle := _nearest(game, kind)
    if vehicle == null:
        return _tr("Nenhuma montaria desse tipo visível a até cinco blocos.")
    if not vehicle.start_ride(player):
        return _tr("Não foi possível montar: verifique a sela, o assento e o espaço.")
    return _tr("Você montou.")

static func _selector(raw: String) -> String:
    if not raw.begins_with("@e[") or not raw.ends_with("]"):
        return ""
    var filters := raw.substr(3, raw.length() - 4).split(",")
    if filters.size() != 3 or not filters.has("limit=1") or not filters.has("sort=nearest"):
        return ""
    for filter in filters:
        if filter.begins_with("type="):
            var value := filter.substr(5)
            if value.begins_with("minecraft:") or value.begins_with("cuboterra:"):
                value = value.get_slice(":", 1) if value.count(":") == 1 else ""
            return value if value in ["horse", "boat", "minecart"] else ""
    return ""

static func _nearest(game: Node, kind: String) -> Node3D:
    var player = game.player
    var origin: Vector3 = player.eye_position()
    var candidates: Array = game.railway._carts if kind == "minecart" else game.mobs.animals
    var limit := REACH
    var nearest: Node3D
    for actor in candidates:
        if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.is_visible_in_tree():
            continue
        if kind == "boat" and actor.kind != actor.Kind.BOAT:
            continue
        if kind == "horse" and actor.kind not in [actor.Kind.HORSE, actor.Kind.PONY]:
            continue
        var at: Vector3 = actor.body.pos
        if not game.world.is_simulation_active(floori(at.x), floori(at.z)):
            continue
        var center: Vector3 = at + Vector3.UP * actor.body.height * .5
        var distance := origin.distance_to(center)
        if distance > limit or (nearest != null and is_equal_approx(distance, limit)):
            continue
        if distance > .001 and not game.world.raycast(origin, (center - origin).normalized(), distance).is_empty():
            continue
        nearest = actor
        limit = distance
    return nearest

static func _safe_exit(game: Node) -> Vector3:
    var player = game.player
    var world = game.world
    var mount = player.mount
    var origin: Vector3 = mount.body.pos
    var feet: Vector3 = player.global_position
    if origin.distance_squared_to(feet) > 6.25:
        return Vector3.INF # The native ride step has not seated the player yet.
    var gap: float = mount.body.half_w + player.body.half_w + .2
    var x := Vector3(mount.global_basis.x.x, 0, mount.global_basis.x.z).normalized()
    var z := Vector3(-x.z, 0, x.x)
    for direction in [x, -x, z, -z, (x + z).normalized(), (x - z).normalized(), (-x + z).normalized(), (-x - z).normalized()]:
        for radius in [gap, gap + .55]:
            var beside: Vector3 = origin + direction * radius
            var bx := floori(beside.x)
            var bz := floori(beside.z)
            for by in [floori(origin.y), floori(origin.y) - 1, floori(origin.y) + 1]:
                var h: float = world.collision_height(bx, by, bz, beside.z - player.body.half_w, beside.x - player.body.half_w, 2.0 * player.body.half_w)
                if h <= 0.0 or Ids.is_water(world.get_block(bx, by, bz)):
                    continue
                beside.y = float(by) + h
                if beside.y - feet.y <= .60 and feet.y - beside.y <= 2.0 and _exit_clear(game, feet, beside):
                    return beside
    return Vector3.INF

static func _exit_clear(game: Node, origin: Vector3, at: Vector3) -> bool:
    var player = game.player
    var world = game.world
    var half: float = player.body.half_w
    for x in range(floori(at.x - half), floori(at.x + half) + 1):
        for z in range(floori(at.z - half), floori(at.z + half) + 1):
            if not world.is_simulation_active(x, z):
                return false
            for y in range(floori(at.y + .002), ceili(at.y + player.body.height)):
                if Ids.is_water(world.get_block(x, y, z)):
                    return false
    if player.body.overlaps(world, at) or world.contacts.contact(player.body, at) != null:
        return false
    # Lift at the seat only for a small step; do not jump up onto enclosure
    # walls. Move sideways at the higher feet height, then drop onto the floor.
    var raised := Vector3(origin.x, maxf(origin.y, at.y), origin.z)
    var above := Vector3(at.x, raised.y, at.z)
    return _clear_segment(world, player.body, origin, raised) \
        and _clear_segment(world, player.body, raised, above) \
        and _clear_segment(world, player.body, above, at)


static func _clear_segment(world, body, start: Vector3, finish: Vector3) -> bool:
    var steps := ceili(start.distance_to(finish) * 12.0)
    for i in range(1, steps + 1):
        var point := start.lerp(finish, float(i) / float(steps))
        if not world.is_simulation_active(floori(point.x), floori(point.z)) or body.overlaps(world, point):
            return false
    return true


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
