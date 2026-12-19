extends RefCounted
## Solo subset: choose an empty, dry surface column without loading chunks.
const Ids = preload("res://scripts/core/ids.gd")
const Spawn = preload("res://scripts/systems/command_spawn.gd")
const USAGE := "/spreadplayers <x> <z> <spreadDistance> <maxRange> false @s"
const MAX_RADIUS := 32.0
const MAX_COORDINATE := 1000000.0
static var _random := RandomNumberGenerator.new()


static func apply(game: Node, args: PackedStringArray, coordinate: Callable) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games or game.spectator or game.stats.dead:
        return _text("Comando indisponível. Use /help.")
    var player = game.player
    if player.spectator or player.frozen or player.seated or is_instance_valid(player.mount):
        return _text("Levante ou desmonte antes de espalhar jogadores.")
    if args.size() != 7 or args[5] != "false" or args[6] != "@s":
        return _text("Uso: %s") % USAGE
    var origin: Vector3 = player.global_position
    var x: float = coordinate.call(args[1], origin.x)
    var z: float = coordinate.call(args[2], origin.z)
    var distance: float = float(args[3]) if args[3].is_valid_float() else NAN
    var radius: float = float(args[4]) if args[4].is_valid_float() else NAN
    if not is_finite(distance) or not is_finite(radius) or radius < 1.0 or radius > MAX_RADIUS or distance < 0.0 or distance > radius:
        return _text("Use um raio de 1 a 32 blocos e uma separação de 0 até esse raio.")
    if not is_finite(x) or not is_finite(z) or absf(x) + radius > MAX_COORDINATE or absf(z) + radius > MAX_COORDINATE:
        return _text("Centro inválido para espalhar jogadores.")
    # Spread distance separates *different* players; with @s only it has no
    # effect. Exclude the current column so success always relocates the player.
    var columns: Array[Vector2i] = []
    var original := Vector2i(floori(origin.x), floori(origin.z))
    for wx in range(ceili(x - radius - .5), floori(x + radius - .5) + 1):
        for wz in range(ceili(z - radius - .5), floori(z + radius - .5) + 1):
            var column := Vector2i(wx, wz)
            if column != original and game.world.is_simulation_active(wx, wz):
                columns.append(column)
    # Lazy Fisher–Yates: no repeats, no terrain RNG mutation and no possibility
    # of falsely failing because a valid column was not randomly sampled.
    while not columns.is_empty():
        var pick := _random.randi_range(0, columns.size() - 1)
        var column := columns[pick]
        columns[pick] = columns.back()
        columns.pop_back()
        var place := _destination(game, column)
        if place.is_finite():
            player.teleport(place)
            return _text("Espalhado para %.1f, %.1f, %.1f.") % [place.x, place.y, place.z]
    return _text("Não há superfície seca, livre e carregada nesse raio.")


static func _destination(game: Node, column: Vector2i) -> Vector3:
    var world = game.world
    var body = game.player.body
    var y: int = world.ground_y(column.x, column.y) + 1
    if y < 2 or y > 126:
        return Vector3.INF
    var cell := Vector3i(column.x, y, column.y)
    var above := cell + Vector3i.UP
    if world.get_block(cell.x, cell.y, cell.z) != Ids.AIR or world.get_block(above.x, above.y, above.z) != Ids.AIR:
        return Vector3.INF
    if world.get_block(cell.x, cell.y - 1, cell.z) in [Ids.SAND, Ids.GRAVEL, Ids.CEMENT] or not Spawn.is_safe(world, body, cell):
        return Vector3.INF
    var at := Spawn.feet(cell)
    var border = body.movement_border
    if border != null and border.active and border.restrict_step(Vector3(border.center.x, at.y, border.center.y), at) != at:
        return Vector3.INF
    if game.industrial_actor_blocked(cell) or game.industrial_actor_blocked(above) or world.contacts.contact(body, at) != null:
        return Vector3.INF
    return at


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
