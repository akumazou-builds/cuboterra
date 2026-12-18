extends RefCounted
## Checkpoints opcionais dos comandos solo; não mudam a origem do gerador.
const Ids = preload("res://scripts/core/ids.gd")
const WORLD_KEY := "command_world_spawn"
const PLAYER_KEY := "command_player_spawn"
const MAX_HORIZONTAL := 1000000
const MIN_Y := 1
const MAX_Y := 126


static func execute(game: Node, command: String, args: PackedStringArray) -> String:
    if command != "setworldspawn" and command != "spawnpoint":
        return ""
    if game.get("_lan_mode") or game.get("hunger_games") or game.get("spectator") or not game.get("started"):
        return _text("Pontos de retorno só podem ser alterados em mundos solo de Sobrevivência ou Criativo.")
    var personal := command == "spawnpoint"
    var first := 2 if personal and args.size() > 1 and args[1] == "@s" else 1
    var origin: Vector3 = game.player.global_position
    var point := origin
    if args.size() == first + 3:
        point = Vector3(_coordinate(args[first], origin.x),
            _coordinate(args[first + 1], origin.y), _coordinate(args[first + 2], origin.z))
    elif args.size() != first:
        return _text("Uso: /spawnpoint [@s] [<x> <y> <z>]") if personal else _text("Uso: /setworldspawn [<x> <y> <z>]")
    if not point.is_finite() or absf(point.x) > MAX_HORIZONTAL or absf(point.z) > MAX_HORIZONTAL or point.y < MIN_Y or point.y >= MAX_Y + 1:
        return _text("Coordenadas inválidas para o ponto de retorno.")
    var cell := Vector3i(point.floor())
    if not is_safe(game.world, game.player.body, cell):
        return _text("O ponto de retorno precisa de piso seco e firme e espaço livre em um trecho carregado.")
    var key := PLAYER_KEY if personal else WORLD_KEY
    game.meta[key] = [cell.x, cell.y, cell.z]
    var template := "Ponto de retorno pessoal definido em %d, %d, %d." if personal else "Ponto inicial do mundo definido em %d, %d, %d."
    return _text(template) % [cell.x, cell.y, cell.z]


static func candidates(meta: Dictionary, use_personal: bool) -> Array[Vector3i]:
    var out: Array[Vector3i] = []
    for key in [PLAYER_KEY, WORLD_KEY] if use_personal else [WORLD_KEY]:
        var raw = meta.get(key)
        if not raw is Array or raw.size() != 3:
            continue
        # JSON de Godot pode devolver inteiros como floats.
        var valid := true
        for value in raw:
            if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value)) > MAX_HORIZONTAL or int(value) != value:
                valid = false
                break
        if not valid or raw[1] < MIN_Y or raw[1] > MAX_Y:
            continue
        var point := Vector3i(int(raw[0]), int(raw[1]), int(raw[2]))
        if not point in out:
            out.append(point)
    return out


static func feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.02, 0.5)


static func is_safe(world, body, cell: Vector3i) -> bool:
    var chunk = world.chunks.get(Vector2i(cell.x >> 4, cell.z >> 4))
    if chunk == null or chunk.state != 1 or chunk.storage_error != OK:
        return false
    var floor_id: int = world.get_block(cell.x, cell.y - 1, cell.z)
    if floor_id < 0 or Ids.is_water(floor_id) or Ids.is_stair(Ids.panel_base(floor_id)) or world.collision_height(cell.x, cell.y - 1, cell.z) < 1.0:
        return false
    for y in range(cell.y, cell.y + 2):
        var block: int = world.get_block(cell.x, y, cell.z)
        if block < 0 or Ids.is_water(block):
            return false
    return not body.overlaps(world, feet(cell))


static func _coordinate(token: String, origin: float) -> float:
    if token == "~":
        return origin
    if token.begins_with("~"):
        var offset := token.substr(1)
        return origin + float(offset) if offset.is_valid_float() else NAN
    return float(token) if token.is_valid_int() else NAN


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
