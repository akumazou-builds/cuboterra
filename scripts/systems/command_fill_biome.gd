extends RefCounted
## Biomas nativos usam uma coluna inteira, não células 3D de bioma.
const Locate = preload("res://scripts/systems/command_locate_biome.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const USAGE := "/fillbiome <x1 0 z1> <x2 127 z2> <biome> [replace <biome>]"
const LIMIT := 64
const COORD_LIMIT := 1000000


static func apply(game: Node, args: PackedStringArray, point: Callable) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games or game.spectator or not game.creative or game.stats.dead:
        return _text("Alterar biomas requer um mundo solo no Criativo.")
    if args.size() not in [8, 10] or (args.size() == 10 and args[8] != "replace"):
        return _text("Uso: %s") % USAGE
    var start: Vector3 = point.call(args, 1, game.player.global_position)
    var finish: Vector3 = point.call(args, 4, game.player.global_position)
    if not start.is_finite() or not finish.is_finite():
        return _text("Coordenadas inválidas para alterar biomas.")
    if maxf(maxf(absf(start.x), absf(finish.x)), maxf(absf(start.z), absf(finish.z))) > COORD_LIMIT:
        return _text("Coordenadas inválidas para alterar biomas.")
    var bottom := minf(start.y, finish.y)
    var top := maxf(start.y, finish.y)
    if bottom < 0.0 or bottom >= 1.0 or top < Chunk.HEIGHT - 1 or top >= Chunk.HEIGHT:
        return _text("Cuboterra exige a coluna inteira de bioma, da altura 0 até 127.")
    var lo := Vector2i(floori(minf(start.x, finish.x)), floori(minf(start.z, finish.z)))
    var hi := Vector2i(floori(maxf(start.x, finish.x)), floori(maxf(start.z, finish.z)))
    if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) > LIMIT:
        return _text("O limite é de %d colunas por comando.") % LIMIT
    var target := Locate.resolve(args[7].to_lower())
    var match_id := Locate.resolve(args[9].to_lower()) if args.size() == 10 else -1
    if target < 0 or (args.size() == 10 and match_id < 0):
        return _text("Bioma desconhecido. Veja /help locate.")
    var changed: int = game.world.fill_biome_columns(lo, hi, target, match_id)
    if changed == -1:
        return _text("Use apenas colunas carregadas na área de simulação.")
    if changed == -2:
        return _text("Limite de colunas de bioma alteradas neste mundo atingido.")
    return _text("Bioma %s aplicado em %d colunas.") % [_text(Ids.BIOME_NAMES[target]), changed]


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
