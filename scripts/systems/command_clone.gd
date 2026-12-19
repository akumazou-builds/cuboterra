extends RefCounted
## Cópia conservadora de blocos comuns. Não copia entidades ou dados de estruturas.

const Ids = preload("res://scripts/core/ids.gd")
const MAX_CELLS := 128
const MAX_XZ := 1000000.0
const USAGE := "Uso: /clone <início xyz> <fim xyz> <destino xyz> [masked|filtered <bloco>|replace] [normal]"
const BLOCKS := [Ids.DIRT, Ids.STONE, Ids.COBBLE, Ids.LOG_OAK, Ids.PLANKS,
    Ids.POLISHED_STONE, Ids.BRICKS, Ids.GLASS, Ids.CONCRETE]


## Resolve posições e nomes com o mesmo parser dos outros comandos de construção.
static func apply(game: Node, args: PackedStringArray, parse_point: Callable, resolve_block: Callable) -> String:
    if (not game.started or game._leaving or game._lan_mode or game.hunger_games
            or game.solo_spectator or not game.creative):
        return _tr("A clonagem de blocos só funciona no Criativo solo.")
    if args.size() < 10 or args.size() > 13:
        return _tr(USAGE)
    var filter_id := -1
    var replace_air := false
    var end_args := 10
    if args.size() > 10:
        if args[10] in ["masked", "replace"]:
            replace_air = args[10] == "replace"
            end_args = 11
        elif args[10] == "filtered" and args.size() >= 12:
            filter_id = int(resolve_block.call(args[11]))
            if filter_id not in BLOCKS:
                return _tr("O filtro deve ser um bloco de construção simples.")
            end_args = 12
        else:
            return _tr(USAGE)
    if args.size() != end_args and (args.size() != end_args + 1 or args[end_args] != "normal"):
        return _tr(USAGE)

    var origin: Vector3 = game.player.global_position.floor()
    var a: Vector3 = parse_point.call(args, 1, origin)
    var b: Vector3 = parse_point.call(args, 4, origin)
    var c: Vector3 = parse_point.call(args, 7, origin)
    if not _valid_point(a) or not _valid_point(b) or not _valid_point(c):
        return _tr("Coordenadas da clonagem fora dos limites.")
    var source_min := Vector3i(a.min(b).floor())
    var source_max := Vector3i(a.max(b).floor())
    var target_min := Vector3i(c.floor())
    var dimensions := source_max - source_min + Vector3i.ONE
    if dimensions.x * dimensions.y * dimensions.z > MAX_CELLS:
        return _tr("A região de origem pode ter no máximo %d blocos.") % MAX_CELLS
    var target_max := target_min + dimensions - Vector3i.ONE
    if not _valid_point(Vector3(target_max)):
        return _tr("Coordenadas da clonagem fora dos limites.")
    if _overlaps(source_min, source_max, target_min, target_max):
        return _tr("Origem e destino não podem se sobrepor.")

    var edits: Dictionary[Vector3i, int] = {}
    var originals: Dictionary[Vector3i, int] = {}
    # Snapshot e validação integral em trabalho limitado, sem carregar chunks.
    # Exige seleção acima do terreno de base e destino inteiramente a céu aberto.
    for dx in range(dimensions.x):
        for dz in range(dimensions.z):
            var sx := source_min.x + dx
            var sz := source_min.z + dz
            var tx := target_min.x + dx
            var tz := target_min.z + dz
            if (not game.world.is_simulation_active(sx, sz)
                    or source_min.y <= game.world.generator.height_at(sx, sz)):
                return _tr("A origem deve estar carregada e acima do terreno natural.")
            if not game.world.is_simulation_active(tx, tz) or target_min.y <= game.world.generator.height_at(tx, tz):
                if replace_air:
                    return _tr("O destino de replace deve estar carregado e acima do terreno natural.")
                return _tr("O destino deve estar vazio, carregado e a céu aberto.")
            if not replace_air and target_min.y <= game.world.column_top(tx, tz):
                return _tr("O destino deve estar vazio, carregado e a céu aberto.")
            for dy in range(dimensions.y):
                var src := Vector3i(sx, source_min.y + dy, sz)
                var dst := Vector3i(tx, target_min.y + dy, tz)
                if _blocked(game, src) or _blocked(game, dst):
                    return _tr("Uma célula da seleção está ocupada ou protegida.")
                var original_id: int = game.world.get_block(dst.x, dst.y, dst.z)
                if original_id != Ids.AIR:
                    if not replace_air:
                        return _tr("O destino deve estar vazio, carregado e a céu aberto.")
                    if original_id not in BLOCKS:
                        return _tr("O destino de replace contém um bloco especial.")
                var id: int = game.world.get_block(src.x, src.y, src.z)
                if (not replace_air and id == Ids.AIR) or (filter_id >= 0 and id != filter_id):
                    continue
                if id != Ids.AIR and id not in BLOCKS:
                    return _tr("A origem contém um bloco especial. Use um filtro de bloco simples.")
                if id != original_id:
                    edits[dst] = id
                    originals[dst] = original_id
    if edits.is_empty():
        return _tr("Nenhum bloco correspondente foi encontrado na origem.")

    var written: Array[Vector3i] = []
    for cell: Vector3i in edits:
        # Sinais síncronos de uma célula anterior podem alterar as próximas.
        if (not _destination_unchanged(game, cell, originals[cell], replace_air)
                or not game.world.set_block(cell.x, cell.y, cell.z, edits[cell])):
            var rollback_complete := true
            for i in range(written.size() - 1, -1, -1):
                var previous: Vector3i = written[i]
                # Não sobrescreva blocos de terceiros nem desfaça apoios que passaram
                # a ter uma ocupação protegida durante a notificação de edição.
                if game.world.get_block(previous.x, previous.y, previous.z) != edits[previous]:
                    continue
                if not game.world.is_simulation_active(previous.x, previous.z) or _blocked(game, previous):
                    rollback_complete = false
                    continue
                rollback_complete = game.world.set_block(previous.x, previous.y, previous.z, originals[previous]) and rollback_complete
            if not rollback_complete:
                return _tr("A clonagem foi interrompida; blocos que se tornaram protegidos não foram desfeitos.")
            return _tr("A clonagem foi interrompida por uma alteração no terreno.")
        written.append(cell)
    return _tr("Blocos clonados: %d.") % written.size()


static func _destination_unchanged(game: Node, cell: Vector3i, original_id: int, replace_air: bool) -> bool:
    return (game.world.is_simulation_active(cell.x, cell.z)
        and (replace_air or cell.y > game.world.column_top(cell.x, cell.z))
        and game.world.get_block(cell.x, cell.y, cell.z) == original_id
        and not _blocked(game, cell))


static func _blocked(game: Node, cell: Vector3i) -> bool:
    return (game.world.mine_barriers.has(cell)
        or game.industrial_actor_blocked(cell)
        or (is_instance_valid(game.railway) and game.railway._tracks.has(cell))
        or (is_instance_valid(game.industry) and game.industry.kit_at(cell) != 0))


static func _valid_point(p: Vector3) -> bool:
    return p.is_finite() and absf(p.x) <= MAX_XZ and absf(p.z) <= MAX_XZ and p.y >= 1.0 and p.y < 127.0


static func _overlaps(a_min: Vector3i, a_max: Vector3i, b_min: Vector3i, b_max: Vector3i) -> bool:
    return (a_min.x <= b_max.x and a_max.x >= b_min.x
        and a_min.y <= b_max.y and a_max.y >= b_min.y
        and a_min.z <= b_max.z and a_max.z >= b_min.z)


static func _tr(message: String) -> String:
    return String(TranslationServer.translate(message))
