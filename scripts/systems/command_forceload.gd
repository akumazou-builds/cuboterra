extends RefCounted
## Session-only data retention for already generated chunks.
const USAGE := "/forceload <add|remove> <x> <z> [<toX> <toZ>] · /forceload remove all · /forceload query [<x> <z>]"
const MAX_COORDINATE := 1000000.0
const MAX_CHUNKS := 4


static func apply(game: Node, args: PackedStringArray, coordinate: Callable) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games or game.spectator or game.stats.dead:
        return _text("Comando indisponível. Use /help.")
    if args.size() < 2:
        return _text("Uso: %s") % USAGE
    var world = game.world
    var origin: Vector3 = game.player.global_position
    match args[1]:
        "query":
            if args.size() == 2:
                var keys: Array = world.chunk_pins()
                keys.sort()
                var cells := PackedStringArray()
                for key: Vector2i in keys:
                    cells.append("[%d, %d]" % [key.x, key.y])
                return _text("Nenhum chunk retido nesta sessão.") if cells.is_empty() else _text("Chunks retidos nesta sessão: %s.") % ", ".join(cells)
            if args.size() != 4:
                return _text("Uso: %s") % USAGE
            var p := _point(coordinate, args[2], args[3], origin)
            if not p.is_finite():
                return _text("Coordenadas inválidas para reter chunks.")
            var key := _chunk(p)
            if not world.has_chunk_pin(key):
                return _text("O chunk [%d, %d] não está retido.") % [key.x, key.y]
            if world.chunk_pin_parked(key):
                return _text("Chunk [%d, %d] retido apenas como dados inativos.") % [key.x, key.y]
            return _text("Chunk [%d, %d] retido e dentro do streaming normal.") % [key.x, key.y]
        "add", "remove":
            if args[1] == "remove" and args.size() == 3 and args[2] == "all":
                var all: Array[Vector2i] = []
                for key: Vector2i in world.chunk_pins():
                    all.append(key)
                return _text("Retenções liberadas: %d.") % world.remove_chunk_pins(all)
            if args.size() not in [4, 6]:
                return _text("Uso: %s") % USAGE
            var start := _point(coordinate, args[2], args[3], origin)
            var finish := _point(coordinate, args[4], args[5], origin) if args.size() == 6 else start
            if not start.is_finite() or not finish.is_finite():
                return _text("Coordenadas inválidas para reter chunks.")
            var a := _chunk(start)
            var b := _chunk(finish)
            var min_x := mini(a.x, b.x)
            var max_x := maxi(a.x, b.x)
            var min_z := mini(a.y, b.y)
            var max_z := maxi(a.y, b.y)
            if (max_x - min_x + 1) * (max_z - min_z + 1) > MAX_CHUNKS:
                return _text("O limite é de quatro chunks retidos por sessão.")
            var selected: Array[Vector2i] = []
            for x in range(min_x, max_x + 1):
                for z in range(min_z, max_z + 1):
                    selected.append(Vector2i(x, z))
            if args[1] == "remove":
                return _text("Retenções liberadas: %d.") % world.remove_chunk_pins(selected)
            var added: int = world.add_chunk_pins(selected)
            if added == -1:
                return _text("Visite a área antes: só chunks já carregados e válidos podem ser retidos.")
            if added == -2:
                return _text("O limite é de quatro chunks retidos por sessão.")
            return _text("Retenções adicionadas nesta sessão: %d.") % added
    return _text("Uso: %s") % USAGE


static func _point(coordinate: Callable, x: String, z: String, base: Vector3) -> Vector2:
    var px: float = coordinate.call(x, base.x)
    var pz: float = coordinate.call(z, base.z)
    if not is_finite(px) or not is_finite(pz) or absf(px) > MAX_COORDINATE or absf(pz) > MAX_COORDINATE:
        return Vector2.INF
    # Use Double-backed scalar floor before conversion to Vector2 components.
    return Vector2(floori(px), floori(pz))


static func _chunk(point: Vector2) -> Vector2i:
    return Vector2i(int(point.x) >> 4, int(point.y) >> 4)


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
