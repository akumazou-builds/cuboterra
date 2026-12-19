extends RefCounted
## One small generated feature, using the native mushroom builder as a
## scratch stencil. Only occupied cells of that stencil can be written.

const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const FEATURE := "cuboterra:giant_mushroom"
const USAGE := "/place feature cuboterra:giant_mushroom [x y z]"
const MAX_XZ := 1_000_000.0
const RADIUS := 2
const CAP_BLOCKS := 30
const SOIL := [Ids.GRASS, Ids.DIRT, Ids.MYCELIUM]
const RESTRICTED := "A colocação de elementos naturais só funciona no Criativo solo."
const UNKNOWN := "Elemento desconhecido. Use cuboterra:giant_mushroom."
const BOUNDS := "Coordenadas de /place fora do limite de construção."
const GROUND := "O cogumelo precisa de grama, terra ou micélio exposto no solo carregado."
const BLOCKED := "O cogumelo precisa de espaço livre, carregado e a céu aberto."
const ABORTED := "A colocação foi desfeita após uma alteração no terreno."
const PARTIAL := "A colocação foi interrompida; células protegidas não foram desfeitas."


static func apply(game: Node, args: PackedStringArray, parse_point: Callable, edit_blocked: Callable) -> String:
    if (not game.started or game._leaving or game._lan_mode or game.hunger_games
            or game.solo_spectator or game.player.spectator or not game.creative):
        return _tr(RESTRICTED)
    if args.size() not in [3, 6] or args[1] != "feature":
        return _tr("Uso: %s") % USAGE
    if args[2] != FEATURE:
        return _tr(UNKNOWN)
    var origin: Vector3 = game.player.global_position.floor()
    var point: Vector3 = parse_point.call(args, 3, origin) if args.size() == 6 else origin
    if not point.is_finite() or absf(point.x) > MAX_XZ - RADIUS or absf(point.z) > MAX_XZ - RADIUS or point.y < 1.0 or point.y >= 127.0:
        return _tr(BOUNDS)
    var foot := Vector3i(point.floor())
    if not game.world.is_simulation_active(foot.x, foot.z):
        return _tr(BLOCKED)
    var ground_id: int = game.world.get_block(foot.x, foot.y - 1, foot.z)
    if ground_id not in SOIL:
        return _tr(GROUND)
    var generator = game.world.generator
    var variant: int = generator._hash3(foot.x >> 2, foot.z >> 2, 101)
    var height: int = generator.tree_height(Ids.BIOME_FUNGI, variant)
    if height < 3 or height > 6 or foot.y + height + 1 > 126:
        return _tr(BOUNDS)
    var edits := _native_shape(generator, foot, variant, height)
    if edits.size() != CAP_BLOCKS + height:
        return _tr(BLOCKED)

    # Validate the complete shape before editing anything. Check terrain
    # height once per column. A mushroom cannot be built under a roof.
    var columns: Dictionary[Vector2i, bool] = {}
    for cell: Vector3i in edits:
        if not _ready_air(game, cell, edit_blocked):
            return _tr(BLOCKED)
        var column := Vector2i(cell.x, cell.z)
        if not columns.has(column):
            if cell.y <= generator.height_at(cell.x, cell.z):
                return _tr(BLOCKED)
            columns[column] = true

    var written: Array[Vector3i] = []
    for cell: Vector3i in edits:
        if not _ready_air(game, cell, edit_blocked):
            return _rollback(game, edits, written, edit_blocked)
        var revision: int = game.world.terrain_revision
        if not game.world.set_block(cell.x, cell.y, cell.z, edits[cell]):
            return _rollback(game, edits, written, edit_blocked)
        written.append(cell)
        # set_block publishes signals synchronously. Abort if a listener
        # edited terrain during the write. Its edits do not belong to us.
        if game.world.terrain_revision != revision + 1 or game.world.get_block(cell.x, cell.y, cell.z) != edits[cell]:
            return _rollback(game, edits, written, edit_blocked)
    return _tr("Cogumelo gigante colocado: %d blocos.") % written.size()


static func _native_shape(generator, foot: Vector3i, variant: int, height: int) -> Dictionary[Vector3i, int]:
    var scratch := PackedByteArray()
    scratch.resize(Chunk.VOLUME)
    var x0 := foot.x - RADIUS
    var z0 := foot.z - RADIUS
    # The native builder only expects a local indexing origin; it never
    # inspects loaded chunks. This unaligned origin keeps the shape whole.
    generator._build_tree(scratch, x0, z0, foot.x, foot.z, foot.y, Ids.BIOME_FUNGI, variant)
    var edits: Dictionary[Vector3i, int] = {}
    # Ascending Y keeps column_top checks valid for the command's own writes.
    for y in range(foot.y, foot.y + height + 2):
        for z in range(RADIUS * 2 + 1):
            for x in range(RADIUS * 2 + 1):
                var id: int = scratch[x + (z << 4) + (y << 8)]
                if id == Ids.MUSHROOM_STEM or id == Ids.MUSHROOM_CAP:
                    edits[Vector3i(x0 + x, y, z0 + z)] = id
    return edits


static func _ready_air(game: Node, cell: Vector3i, edit_blocked: Callable) -> bool:
    return (game.world.is_simulation_active(cell.x, cell.z)
        and cell.y > game.world.column_top(cell.x, cell.z)
        and game.world.get_block(cell.x, cell.y, cell.z) == Ids.AIR
        and not edit_blocked.call(cell))


static func _rollback(game: Node, edits: Dictionary[Vector3i, int], written: Array[Vector3i], edit_blocked: Callable) -> String:
    var complete := true
    for i in range(written.size() - 1, -1, -1):
        var cell: Vector3i = written[i]
        var actual: int = game.world.get_block(cell.x, cell.y, cell.z)
        if actual < 0:
            complete = false
        elif actual == edits[cell]:
            if not game.world.is_simulation_active(cell.x, cell.z) or edit_blocked.call(cell):
                complete = false
                continue
            complete = game.world.set_block(cell.x, cell.y, cell.z, Ids.AIR) and complete
            if game.world.get_block(cell.x, cell.y, cell.z) == edits[cell]:
                complete = false
    return _tr(ABORTED) if complete else _tr(PARTIAL)


static func _tr(message: String) -> String:
    return String(TranslationServer.translate(message))
