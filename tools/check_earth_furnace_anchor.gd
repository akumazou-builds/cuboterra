extends SceneTree
## Executar com Godot --headless --path . --script tools/check_earth_furnace_anchor.gd
const Anchor = preload("res://scripts/voxel/earth_furnace_anchor.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Plan = preload("res://scripts/voxel/earth_furnace_plan.gd")

const SEED := 1557406479
const REGION := Vector2i(-1, 4)
const HALL := Vector3i(-86, 19, 560)
const CHUNK_EDGE := Vector3i(-80, 14, 557)

# Inicia na borda de um chunk negativo: nenhuma leitura pode cruzá-la.
const CELL := Vector3i(-16, 12, -17)
const SUPPORT := CELL + Vector3i.DOWN
const COLUMN := [SUPPORT, CELL, CELL + Vector3i.UP, CELL + Vector3i.UP * 2]

var mock := {}
var real_chunks := {}
var excluded := Vector3i.ZERO
var reads: Array[Vector3i] = []
var checks := 0
var failures := 0


func verify(ok: bool, title: String) -> void:
    checks += 1
    if not ok:
        failures += 1
    print("PASS " if ok else "FAIL ", title)


func lookup(x: int, y: int, z: int) -> int:
    var position := Vector3i(x, y, z)
    reads.append(position)
    return mock.get(position, -1)


func allowed(position: Vector3i) -> bool:
    return position != excluded


func probe(site: Dictionary) -> Dictionary:
    reads.clear()
    return Anchor.find(site, lookup, allowed)


func mock_column(floor_id: int = Ids.STONE, start: Vector3i = CELL) -> void:
    mock = {
        start + Vector3i.DOWN: floor_id,
        start: Ids.AIR,
        start + Vector3i.UP: Ids.AIR,
        start + Vector3i.UP * 2: Ids.AIR,
    }


func verify_mock() -> void:
    var site := {"cell": CELL, "support": SUPPORT}
    mock_column()
    var result := probe(site)
    verify(result.get("cell") == CELL and result.get("support") == SUPPORT,
        "o apoio rochoso coincide exatamente com a posição planejada")
    verify(result.get("cells") == COLUMN and reads == COLUMN,
        "quatro dependências em ordem e uma única leitura por voxel no mesmo chunk")
    var materials_ok := true
    for ore in [Ids.COAL_ORE, Ids.IRON_ORE, Ids.GOLD_ORE, Ids.DIAMOND_ORE,
            Ids.COPPER_ORE, Ids.DEBORITE_ORE, Ids.PLATINUM_ORE]:
        mock_column(ore)
        materials_ok = materials_ok and probe(site) == result
    verify(materials_ok, "veios naturais firmes também são apoio, sem trocar nenhum ID")

    var unstable_rejected := true
    for block in [Ids.SAND, Ids.GRAVEL, Ids.SAND_BLOCK, Ids.DIRT, Ids.BEDROCK,
            Ids.BRICKS, Ids.POLISHED_STONE, Ids.PLANKS, Ids.WATER, -1]:
        mock_column(block)
        unstable_rejected = unstable_rejected and probe(site).is_empty() and reads == [SUPPORT]
    verify(unstable_rejected, "cascalho, areia, construção, fonte, vazio de dados ou outro apoio não rochoso rejeitados")

    mock_column(Ids.AIR)
    mock[SUPPORT + Vector3i.DOWN] = Ids.STONE
    mock[CELL + Vector3i.RIGHT + Vector3i.DOWN] = Ids.STONE
    verify(probe(site).is_empty() and reads == [SUPPORT],
        "escavação do apoio não migra para pedra abaixo ou ao lado")

    var fluids_rejected := true
    var water_ids := [Ids.WATER]
    water_ids.append_array(range(Ids.FLOW_FIRST, Ids.FLOW_FALLING + 1))
    for i in range(1, COLUMN.size()):
        for fluid: int in water_ids:
            mock_column()
            mock[COLUMN[i]] = fluid
            fluids_rejected = fluids_rejected and probe(site).is_empty() and reads == COLUMN.slice(0, i + 1)
    verify(fluids_rejected, "fonte, corrente e queda de água bloqueiam todo o vão, da base à cabeça")

    var clearance_ok := true
    for i in range(1, COLUMN.size()):
        for blocked in [Ids.STONE, Ids.TORCH, Ids.PLANKS, -1]:
            mock_column()
            mock[COLUMN[i]] = blocked
            clearance_ok = clearance_ok and probe(site).is_empty()
    verify(clearance_ok, "sólidos, tocha e dados ausentes não contam como ar seco")

    mock_column()
    var denied_ok := true
    for dependency: Vector3i in COLUMN:
        excluded = dependency
        denied_ok = denied_ok and probe(site).is_empty() and reads.is_empty()
    excluded = Vector3i.ZERO
    verify(denied_ok and probe(site) == result,
        "qualquer edição, rota reservada ou voxel não permitido impede a leitura completa")

    var invalid_ok := true
    for malformed in [{}, {"cell": CELL}, {"cell": Vector3(CELL), "support": SUPPORT},
            {"cell": CELL, "support": SUPPORT + Vector3i.LEFT},
            {"cell": CELL, "support": SUPPORT + Vector3i.DOWN}]:
        invalid_ok = invalid_ok and probe(malformed).is_empty() and reads.is_empty()
    verify(invalid_ok, "propostas incompletas, deslocadas ou não inteiras não consultam o mundo")
    verify(Anchor.find(site, Callable(), allowed).is_empty() \
        and Anchor.find(site, lookup, Callable()).is_empty(),
        "sem dados prontos e política explícita a sonda não cria visual")

    var bounds_ok := true
    for y in [-1, 0, Chunk.HEIGHT - 2, Chunk.HEIGHT - 1, Chunk.HEIGHT]:
        var pos := Vector3i(CELL.x, y, CELL.z)
        bounds_ok = bounds_ok and probe({"cell": pos, "support": pos + Vector3i.DOWN}).is_empty() and reads.is_empty()
    verify(bounds_ok, "nenhuma consulta abaixo do mundo ou acima do teto do chunk")
    var edges_ok := true
    for y in [1, Chunk.HEIGHT - 3]:
        var pos := Vector3i(CELL.x, y, CELL.z)
        mock_column(Ids.STONE, pos)
        edges_ok = edges_ok and not probe({"cell": pos, "support": pos + Vector3i.DOWN}).is_empty() and reads.size() == 4
    verify(edges_ok, "a coluna completa funciona nas duas alturas válidas extremas")


func chunk_of(x: int, z: int) -> Vector2i:
    return Vector2i(x >> 4, z >> 4)


func voxel_index(x: int, y: int, z: int) -> int:
    return (x & 15) + ((z & 15) << 4) + (y << 8)


func terrain_at(x: int, y: int, z: int) -> int:
    reads.append(Vector3i(x, y, z))
    var key := chunk_of(x, z)
    if not real_chunks.has(key):
        return -1
    return real_chunks[key][voxel_index(x, y, z)]


func digest(bytes: PackedByteArray) -> PackedByteArray:
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    context.update(bytes)
    return context.finish()


func verify_generated() -> void:
    var terrain := Terrain.new(SEED, 1.0, false, 2, 1)
    var plan := Plan.plan(terrain, REGION)
    var sites: Array = plan.get("candidates", [])
    verify(plan.get("center") == HALL and sites.size() == 8,
        "plano real seleciona oito flancos secos no salão (-86, 19, 560)")
    if sites.is_empty():
        return

    var before := {}
    var edge_site := {}
    for site: Dictionary in sites:
        var cell: Vector3i = site.cell
        var key := chunk_of(cell.x, cell.z)
        if not real_chunks.has(key):
            var chunk := Chunk.new(key.x, key.y)
            terrain.generate_chunk(chunk)
            real_chunks[key] = chunk.blocks
            before[key] = digest(chunk.blocks)
        if cell == CHUNK_EDGE:
            edge_site = site

    var all_valid := true
    var all_local := true
    for site: Dictionary in sites:
        var cell: Vector3i = site.cell
        var key := chunk_of(cell.x, cell.z)
        var same_column_chunk := func(position: Vector3i) -> bool:
            return chunk_of(position.x, position.z) == key
        reads.clear()
        var hit := Anchor.find(site, terrain_at, same_column_chunk)
        all_valid = all_valid and hit.get("cell") == cell and hit.get("support") == site.support
        all_local = all_local and hit.get("cells", []) == reads and reads.size() == 4
        for dependency in reads:
            all_local = all_local and dependency.x == cell.x and dependency.z == cell.z
    verify(all_valid and not edge_site.is_empty() and real_chunks.size() >= 2,
        "as oito âncoras são válidas no terreno gerado, incluindo uma fronteira de chunk")
    verify(all_local, "quatro leituras locais por âncora real, sem dependência cruzando a borda")

    var unchanged := true
    for key in before:
        unchanged = unchanged and before[key] == digest(real_chunks[key])
    verify(unchanged, "SHA-256 dos chunks gerados não muda com as sondas")
    if edge_site.is_empty():
        return
    var support: Vector3i = edge_site.support
    var key := chunk_of(support.x, support.z)
    var only_own_chunk := func(position: Vector3i) -> bool:
        return chunk_of(position.x, position.z) == key
    var original: PackedByteArray = real_chunks[key]
    var chipped := original.duplicate()
    var offset := voxel_index(support.x, support.y, support.z)
    chipped[offset] = Ids.AIR
    real_chunks[key] = chipped
    var stable_below := terrain_at(support.x, support.y - 1, support.z) in Anchor.NATURAL_SUPPORTS
    reads.clear()
    var after_mining := Anchor.find(edge_site, terrain_at, only_own_chunk)
    verify(original[offset] == Ids.STONE and stable_below and after_mining.is_empty() and reads == [support],
        "ao minerar só a rocha prevista, a próxima camada rochosa não substitui a âncora")

    chipped[offset] = original[offset]
    var wet := voxel_index(CHUNK_EDGE.x, CHUNK_EDGE.y + 1, CHUNK_EDGE.z)
    chipped[wet] = Ids.FLOW_FALLING
    real_chunks[key] = chipped
    verify(Anchor.find(edge_site, terrain_at, only_own_chunk).is_empty(),
        "uma queda de água na altura da cabeça invalida a âncora construída sobre a rocha")
    real_chunks[key] = original
    verify(Anchor.find(edge_site, terrain_at, only_own_chunk).get("support") == support
        and digest(real_chunks[key]) == before[key], "terreno intacto readmite somente o mesmo apoio")


func _initialize() -> void:
    run.call_deferred()


func run() -> void:
    verify_mock()
    verify_generated()
    print("earth_furnace_anchor: %d/%d checks" % [checks - failures, checks])
    quit(0 if failures == 0 else 1)
