extends RefCounted
## Curated game checks with local in-memory fixtures. Never pass live-world
## data to an assertion, load a user script, or mutate the current scene.

const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Crafting = preload("res://scripts/systems/crafting_system.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const USAGE := "/test run <cuboterra:id> [1–4]"
const IDS := ["cuboterra:craft_sticks", "cuboterra:craft_full_cursor", "cuboterra:chunk_column", "cuboterra:diagnostic_failure"]
const RUNS := ["1", "2", "3", "4"]


static func apply(game: Node, args: PackedStringArray) -> String:
    if (not game.started or game._leaving or game._lan_mode or game.hunger_games
            or game.solo_spectator or game.player.spectator or game.stats.dead):
        return _tr("Comando indisponível. Use /help.")
    if args.size() not in [3, 4] or args[1] != "run":
        return _tr("Uso: %s") % USAGE
    if args[2] not in IDS:
        return _tr("Teste desconhecido. Veja /help test.")
    if args.size() == 4 and args[3] not in RUNS:
        return _tr("O número de repetições deve ser de 1 a 4.")
    var count := int(args[3]) if args.size() == 4 else 1
    var result := run_probe(args[2], count)
    var summary := _tr("Teste %s: %d/%d passaram, %d falharam · %d µs.") % [
        args[2], result.passed, count, result.failed, result.elapsed_us]
    if result.failed == 0:
        return summary
    var first: Dictionary = result.first_failure
    return summary + "\n" + _tr("Primeira falha (execução %d) · %s: esperado %s, obtido %s.") % [
        first.run, _tr(first.label), str(first.expected), str(first.actual)]


static func run_probe(id: String, count: int = 1) -> Dictionary:
    # Independently bound the harness, even if another native caller uses it.
    if id not in IDS or count < 1 or count > RUNS.size():
        return {}
    var started := Time.get_ticks_usec()
    var passed := 0
    var first := {}
    for i in count:
        var outcome := _probe(id)
        if outcome.is_empty():
            passed += 1
        elif first.is_empty():
            first = outcome
            first["run"] = i + 1
    return {"passed": passed, "failed": count - passed, "elapsed_us": Time.get_ticks_usec() - started,
        "first_failure": first}


static func _probe(id: String) -> Dictionary:
    match id:
        "cuboterra:craft_sticks":
            return _craft_sticks(4)
        "cuboterra:craft_full_cursor":
            return _craft_full_cursor()
        "cuboterra:chunk_column":
            return _chunk_column()
        "cuboterra:diagnostic_failure":
            # Deliberate failing witness: the unchanged native recipe yields
            # four, so expecting five demonstrates actual failure reporting.
            return _craft_sticks(5)
    return _different("ID registrado", true, false)


static func _different(label: String, expected: Variant, actual: Variant) -> Dictionary:
    return {} if expected == actual else {"label": label, "expected": expected, "actual": actual}


static func _craft_sticks(expected: int) -> Dictionary:
    # Two planks vertically in a 2x2. One slot has a spare plank.
    var grid: Array = [Stack.new(Ids.PLANKS, 2), null, Stack.new(Ids.PLANKS, 1), null]
    var match_data := Crafting.match_grid(grid, 2)
    var matched_id := int(match_data.get("id", -1))
    if matched_id != Ids.STICK or not ItemDB.is_valid(matched_id):
        return _different("ID da receita registrado no catálogo", Ids.STICK, matched_id if ItemDB.is_valid(matched_id) else -1)
    var made = Crafting.take_grid(grid, 2, null)
    if made == null or made.id != Ids.STICK:
        return _different("ID do resultado retirado", Ids.STICK, -1 if made == null else made.id)
    var error := _different("quantidade de gravetos", expected, made.count)
    if not error.is_empty():
        return error
    var remaining := Vector2i(-1 if grid[0] == null else grid[0].count, 0 if grid[2] == null else grid[2].count)
    return _different("ingredientes restantes", Vector2i(1, 0), remaining)


static func _craft_full_cursor() -> Dictionary:
    var grid: Array = [null, Stack.new(Ids.PLANKS, 1), null, Stack.new(Ids.PLANKS, 1)]
    var matched_id := int(Crafting.match_grid(grid, 2).get("id", -1))
    if matched_id != Ids.STICK:
        return _different("ID da receita registrado no catálogo", Ids.STICK, matched_id)
    var limit := ItemDB.max_stack(Ids.STICK)
    var cursor := Stack.new(Ids.STICK, limit)
    var made = Crafting.take_grid(grid, 2, cursor)
    if made != null:
        return _different("retirada com cursor cheio", false, true)
    if cursor.count != limit:
        return _different("gravetos no cursor cheio", limit, cursor.count)
    var remaining := Vector2i(0 if grid[1] == null else grid[1].count, 0 if grid[3] == null else grid[3].count)
    return _different("ingredientes restantes", Vector2i.ONE, remaining)


static func _chunk_column() -> Dictionary:
    var chunk := Chunk.new(-3, 2)
    chunk.allocate()
    var column := 255      # local X=15, Z=15, adjacent to both chunk boundaries.
    var stone := column + (10 << 8)
    var leaves := column + (13 << 8)
    chunk.blocks[stone] = Ids.STONE
    chunk.blocks[leaves] = Ids.LEAVES
    chunk.recompute_column(15, 15)
    var before := Vector4i(chunk.top_hard[column], chunk.top_soft[column], chunk.top_occupied[column], chunk.ymax)
    var error := _different("topos antes da retirada", Vector4i(10, 13, 13, 13), before)
    if not error.is_empty():
        return error
    chunk.blocks[leaves] = Ids.AIR
    chunk.update_edited_column(15, 15, 13, Ids.LEAVES, Ids.AIR)
    var after := Vector4i(chunk.top_hard[column], chunk.top_soft[column], chunk.top_occupied[column], chunk.ymax)
    return _different("topos após retirar as folhas", Vector4i(10, 0, 10, 10), after)


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
