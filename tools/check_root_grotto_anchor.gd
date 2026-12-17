extends SceneTree
## Fixtures de coluna e terreno gerado, sem saves, relógios ou nós de decoração.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")

var candidate := Vector3i(-33, 40, -17)
var voxels := {}
var disallowed := {}
var read_cells := {}
var reads := 0
var permits := 0
var failures := 0
var checks := 0
var terrain_chunks := {}
var terrain: RefCounted


func check(ok: bool, title: String) -> void:
    checks += 1
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func block_at(x: int, y: int, z: int) -> int:
    reads += 1
    var cell := Vector3i(x, y, z)
    read_cells[cell] = true
    return voxels.get(cell, Ids.AIR)


func permit(cell: Vector3i) -> bool:
    permits += 1
    return not disallowed.has(cell)


func probe(headroom := 2.0, drop := 0.7) -> Dictionary:
    reads = 0
    permits = 0
    read_cells.clear()
    return Anchor.find(candidate, block_at, permit, headroom, drop)


func prepare(top: int, ground: int) -> void:
    voxels.clear()
    disallowed.clear()
    candidate.y = 40
    voxels[Vector3i(candidate.x, top, candidate.z)] = Ids.STONE
    voxels[Vector3i(candidate.x, ground, candidate.z)] = Ids.DIRT


func terrain_at(x: int, y: int, z: int) -> int:
    var key := Vector2i(x >> 4, z >> 4)
    if not terrain_chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        terrain.generate_chunk(chunk)
        terrain_chunks[key] = chunk.blocks
    return terrain_chunks[key][(x & 15) + ((z & 15) << 4) + (y << 8)]


func _test_generated() -> void:
    var seed_value := 1557406479
    terrain = Terrain.new(seed_value, 1.0, false, 2)
    var center := Network.center(-2, 3, seed_value)
    var anchors := 0
    var valid := true
    for dx in [-6, 0, 6]:
        for dz in [-6, 0, 6]:
            var start := center + Vector3i(dx, 2, dz)
            var hit := Anchor.find(start, terrain_at, permit)
            if hit.is_empty():
                continue
            anchors += 1
            valid = valid and terrain_at(hit.support.x, hit.support.y, hit.support.z) == Ids.STONE
            valid = valid and hit.clearance >= 2.0 and hit.floor.y < start.y
            for cell: Vector3i in hit.cells:
                if cell != hit.floor and cell != hit.support:
                    valid = valid and terrain_at(cell.x, cell.y, cell.z) == Ids.AIR
            valid = valid and Anchor.find(start, terrain_at, permit) == hit
    check(anchors > 0 and valid, "Âncoras no salão gerado da semente 1557406479 são secas, naturais e determinísticas")


func _initialize() -> void:
    prepare(45, 35)
    var support := Vector3i(-33, 45, -17)
    var ground := Vector3i(-33, 35, -17)
    var hit := probe()
    check(not hit.is_empty() and hit.support == support and hit.floor == ground,
        "Coord. negativas: teto e piso absolutos corretos")
    check(not hit.is_empty() and hit.cell == support + Vector3i.DOWN and hit.position == Vector3(-32.5, 45.0, -16.5),
        "Posição na face de pedra sobre a célula vazia (sem deslocamento de um voxel)")
    check(not hit.is_empty() and is_equal_approx(hit.clearance, 8.3) and hit.cells.size() == 11
        and hit.cells[0] == ground and hit.cells[-1] == support and reads == 11 and permits == 11,
        "Folga e dependências incluem todo o vão, teto e piso")
    check(probe() == hit and voxels.size() == 2, "Repetição dá a mesma âncora sem mudar o terreno")
    check(Anchor.find(candidate, block_at, Callable()).is_empty(), "Sem política de proveniência, não ancora")
    disallowed[candidate] = true
    check(probe().is_empty() and reads == 0, "Candidato excluído pela rota não lê voxels")
    disallowed.clear()
    for forbidden: Vector3i in [support, support + Vector3i.DOWN, ground, ground + Vector3i.UP]:
        disallowed[forbidden] = true
        check(probe().is_empty(), "Dependência alterada ou em rota é recusada: %s" % forbidden)
        disallowed.erase(forbidden)

    voxels[support] = Ids.AIR
    voxels[support + Vector3i.UP] = Ids.STONE
    disallowed[support] = true
    check(probe().is_empty(), "Não realoca a âncora acima de teto removido pelo jogador")
    disallowed.clear()
    voxels.erase(support + Vector3i.UP)
    for ceiling_type in [Ids.PLANKS, Ids.BRICKS, Ids.IRON_ORE]:
        voxels[support] = ceiling_type
        check(probe().is_empty(), "Não ancora em construção nem cobre veio: %d" % ceiling_type)
    voxels[support] = Ids.STONE
    voxels[ground] = Ids.COBBLE
    check(probe().is_empty(), "Piso construído não equivale a rocha natural")
    voxels[ground] = Ids.DIRT
    for liquid_cell: Vector3i in [candidate, candidate + Vector3i.UP, ground + Vector3i.UP]:
        for liquid in [Ids.WATER, Ids.FLOW_FIRST, Ids.FLOW_FALLING]:
            voxels[liquid_cell] = liquid
            check(probe().is_empty(), "Água no vão impede âncora: %d a Y%d" % [liquid, liquid_cell.y])
        voxels.erase(liquid_cell)
    voxels[candidate] = -1
    check(probe().is_empty() and reads == 1, "Chunk não carregado não equivale a ar")
    voxels.erase(candidate)

    prepare(42, 38)
    check(not probe(2.0, 1.0).is_empty(), "Folga de dois blocos medida até a ponta visual")
    check(probe(2.0, 1.01).is_empty(), "Raiz que invade folga de cabeça não é colocada")
    prepare(41, 38)
    check(probe().is_empty(), "Corredor seco estreito é recusado")
    check(probe(1.5, 0.2).is_empty() and reads == 0, "Não reduz folga abaixo da altura em pé")
    check(probe(2.0, INF).is_empty() and reads == 0, "Queda visual inválida não sonda voxels")

    prepare(40 + Anchor.MAX_UP, 40 - Anchor.MAX_DOWN)
    hit = probe()
    check(not hit.is_empty() and reads == 1 + Anchor.MAX_UP + Anchor.MAX_DOWN and read_cells.size() == reads,
        "Limite exato e nenhuma releitura na coluna")
    prepare(40 + Anchor.MAX_UP + 1, 35)
    check(probe().is_empty() and reads == 1 + Anchor.MAX_UP, "Não atravessa o limite superior da sonda")
    prepare(45, 40 - Anchor.MAX_DOWN - 1)
    check(probe().is_empty() and reads == 1 + 5 + Anchor.MAX_DOWN, "Não atravessa o limite inferior da sonda")
    prepare(127, 122)
    candidate.y = 126
    check(not probe().is_empty() and not read_cells.has(Vector3i(candidate.x, 128, candidate.z)),
        "Sonda de limite mundial não lê fora da grade")
    candidate.y = 127
    check(probe().is_empty() and reads == 0, "Sem teto dentro da grade, não cria âncora")
    _test_generated()
    print("Âncoras das Grutas: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
