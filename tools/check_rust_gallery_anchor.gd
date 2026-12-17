extends SceneTree
## Fixtures de parede e terreno gerado. Sem controlador, cenas ou saves.
const Anchor = preload("res://scripts/voxel/rust_gallery_anchor.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")

var start := Vector3i(-41, 20, -42)
var direction := Vector3i.RIGHT
var blocks := {}
var denied := {}
var reads: Array[Vector3i] = []
var permitted: Array[Vector3i] = []
var checks := 0
var failures := 0
var terrain_chunks := {}
var terrain: RefCounted


func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)


func probe() -> Dictionary:
    reads.clear()
    permitted.clear()
    return Anchor.find(start, direction, block_at, allowed_cell)


func block_at(x: int, y: int, z: int) -> int:
    var cell := Vector3i(x, y, z)
    reads.append(cell)
    return blocks.get(cell, Ids.AIR)


func allowed_cell(cell: Vector3i) -> bool:
    permitted.append(cell)
    return not denied.has(cell)


func terrain_at(x: int, y: int, z: int) -> int:
    var key := Vector2i(x >> 4, z >> 4)
    if not terrain_chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        terrain.generate_chunk(chunk)
        terrain_chunks[key] = chunk.blocks
    return terrain_chunks[key][(x & 15) + ((z & 15) << 4) + (y << 8)]


func same_chunk(cell: Vector3i, key: Vector2i) -> bool:
    return Vector2i(cell.x >> 4, cell.z >> 4) == key


func _test_generated() -> void:
    var seed_value := 1557406479
    terrain = Terrain.new(seed_value, 1.0, false, 2)
    var center := Network.center(-2, 3, seed_value)
    var anchors := {}
    var natural := true
    for step in range(6, 25):
        for side: int in [-7, 7]:
            for normal: Vector3i in Anchor.CARDINALS:
                var offset := normal * step + Vector3i(-normal.z, 0, normal.x) * side
                var candidate := center + offset
                var permit := same_chunk.bind(Vector2i(candidate.x >> 4, candidate.z >> 4))
                var hit := Anchor.find(candidate, normal, terrain_at, permit)
                if hit.is_empty():
                    continue
                var wall_id := terrain_at(hit.support.x, hit.support.y, hit.support.z)
                natural = natural and (wall_id == Ids.STONE or wall_id == Ids.IRON_ORE)
                natural = natural and terrain_at(hit.cell.x, hit.cell.y, hit.cell.z) == Ids.AIR
                natural = natural and hit.cell + normal == hit.support
                natural = natural and Anchor.find(candidate, normal, terrain_at, permit) == hit
                anchors[hit.support] = true
    check(anchors.size() >= 4 and natural,
        "Salão real da semente 1557406479: %d paredes secas no chunk certo e determinísticas" % anchors.size())


func _initialize() -> void:
    var wall := start + direction
    blocks[wall] = Ids.STONE
    var hit := probe()
    check(not hit.is_empty() and hit.cell == start and hit.support == wall,
        "Parede adjacente: célula do ar e suporte absolutos (XZ negativo)")
    check(not hit.is_empty() and hit.cells == reads and permitted == reads and reads.size() == 6,
        "Dependências incluem apenas caminho, suporte e quatro bordas da face")
    check(probe() == hit and blocks.size() == 1, "Âncora é determinística e não escreve voxels")
    check(Anchor.find(start, direction, block_at, Callable()).is_empty(),
        "Sem política de proveniência não há âncora")
    for normal: Vector3i in [Vector3i.ZERO, Vector3i.UP, Vector3i.DOWN, Vector3i(1, 0, 1), Vector3i(2, 0, 0)]:
        direction = normal
        check(probe().is_empty() and reads.is_empty() and permitted.is_empty(),
            "Vetores não cardinais ou verticais não sondam a grade: %s" % normal)
    for normal: Vector3i in Anchor.CARDINALS:
        blocks.clear()
        direction = normal
        blocks[start + direction * 3] = Ids.IRON_ORE
        hit = probe()
        check(not hit.is_empty() and hit.cell + direction == hit.support
            and hit.support == start + direction * 3 and blocks[hit.support] == Ids.IRON_ORE,
            "Cardinal %s: ferro real intacto; a mancha fica do lado do ar" % normal)
    direction = Vector3i.RIGHT
    blocks.clear()
    wall = start + direction * Anchor.MAX_STEPS
    blocks[wall] = Ids.STONE
    hit = probe()
    check(not hit.is_empty() and hit.support == wall and reads.size() == Anchor.MAX_STEPS + 5
        and hit.cells == reads and permitted == reads and reads.count(wall) == 1,
        "O quarto passo é válido: teto de nove leituras e sem reler o suporte")
    blocks.erase(wall)
    blocks[wall + direction] = Ids.STONE
    check(probe().is_empty() and reads.size() == Anchor.MAX_STEPS + 1 and not reads.has(wall + direction),
        "Sem parede no alcance, não sonda além do quarto passo")

    blocks[wall] = Ids.STONE
    var obstruction := start + direction
    for id: int in [Ids.WATER, Ids.FLOW_FIRST, Ids.FLOW_FALLING, Ids.BRICKS, Ids.COBBLE,
            Ids.POLISHED_STONE, Ids.PLANKS, Ids.COPPER_ORE, Ids.GOLD_ORE, -1]:
        blocks[obstruction] = id
        check(probe().is_empty() and reads.size() == 2 and reads[-1] == obstruction,
            "Primeira obstrução é terminal, não mascara outro material: %d" % id)
    blocks.erase(obstruction)
    blocks[start] = Ids.STONE
    check(probe().is_empty() and reads.size() == 1, "A origem precisa ser ar")
    blocks.erase(start)

    var face := wall - direction
    var tangent := Vector3i(-direction.z, 0, direction.x)
    for edge: Vector3i in [face + Vector3i.UP, face + Vector3i.DOWN, face + tangent, face - tangent]:
        for id: int in [Ids.WATER, Ids.FLOW_FALLING]:
            blocks[edge] = id
            check(probe().is_empty(), "Recusa água encostada na borda da face %s (%d)" % [edge, id])
        blocks.erase(edge)
    blocks[face + Vector3i.DOWN] = Ids.STONE
    check(not probe().is_empty(), "Uma borda sólida não cobre uma mancha interna à face")
    for cell: Vector3i in [start, obstruction, face, wall, face + Vector3i.UP, face - tangent]:
        denied[cell] = true
        check(probe().is_empty() and permitted[-1] == cell and not reads.has(cell),
            "Não sonda célula excluída por rota, edição ou chunk ausente: %s" % cell)
        denied.clear()

    denied[wall] = true
    blocks.erase(wall)
    check(probe().is_empty() and not reads.has(wall + direction),
        "Mineração do suporte não realoca mancha atrás de uma célula editada")
    denied.clear()
    for y: int in [-1, 0, Chunk.HEIGHT - 1, Chunk.HEIGHT]:
        start.y = y
        check(probe().is_empty() and reads.is_empty(), "Não testa bordas fora da grade: Y=%d" % y)
    _test_generated()
    print("Âncoras Ferruginosas: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
