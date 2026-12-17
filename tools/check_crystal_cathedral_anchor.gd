extends SceneTree
## Reuso da sonda das Raízes; sem cena, saves ou escrita nos chunks gerados.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Cathedral = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")

const SEED := 1557406479
const REGION := Vector2i(-4, 3)
const DROP := 1.0
const HEADROOM := 2.0
const NEAR_ENTRANCE := Vector3i(-420, 24, 421)
const ENTRANCE_CEILING := Vector3i(-420, 35, 421)

var candidate := Vector3i(-41, 29, -35)
var voxels := {}
var denied := {}
var reads: Array[Vector3i] = []
var checks := 0
var failures := 0
var chunks := {}
var before_digests := {}
var terrain: RefCounted


func check(ok: bool, title: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)


func place_limits(floor_y: int, ceiling_y: int) -> void:
    voxels.clear()
    denied.clear()
    voxels[Vector3i(candidate.x, floor_y, candidate.z)] = Ids.STONE
    voxels[Vector3i(candidate.x, ceiling_y, candidate.z)] = Ids.STONE


func block_at(x: int, y: int, z: int) -> int:
    var cell := Vector3i(x, y, z)
    reads.append(cell)
    return voxels.get(cell, Ids.AIR)


func permit(cell: Vector3i) -> bool:
    return not denied.has(cell)


func probe(headroom := HEADROOM, drop := DROP) -> Dictionary:
    reads.clear()
    return Anchor.find(candidate, block_at, permit, headroom, drop)


func block_digest(data: PackedByteArray) -> String:
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    context.update(data)
    return context.finish().hex_encode()


func chunk_of(x: int, z: int) -> Vector2i:
    return Vector2i(x >> 4, z >> 4)


func terrain_at(x: int, y: int, z: int) -> int:
    var key := chunk_of(x, z)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        terrain.generate_chunk(chunk)
        chunks[key] = chunk.blocks
        before_digests[key] = block_digest(chunk.blocks)
    return chunks[key][(x & 15) + ((z & 15) << 4) + (y << 8)]


func terrain_without(x: int, y: int, z: int, removed: Vector3i) -> int:
    return Ids.AIR if Vector3i(x, y, z) == removed else terrain_at(x, y, z)


func planned_at(start: Vector3i, read: Callable, allowed: Callable, ceiling: int) -> Dictionary:
    var guarded := func(cell: Vector3i) -> bool: return cell.y <= ceiling and allowed.call(cell)
    var hit := Anchor.find(start, read, guarded, HEADROOM, DROP)
    # Mesmo contrato da decoração: pedra reconstruída mais abaixo também
    # não substitui a face geométrica selecionada pelo gerador.
    return hit if not hit.is_empty() and hit.support.y == ceiling else {}


func on_ready_column(cell: Vector3i, key: Vector2i, center: Vector3i, radius: int) -> bool:
    var offset := Vector2i(cell.x - center.x, cell.z - center.z)
    return cell.y >= 4 and cell.y < 126 and Vector2i(cell.x >> 4, cell.z >> 4) == key \
        and offset.length_squared() <= radius * radius


func validate_generated() -> void:
    terrain = Terrain.new(SEED, 1.0, false, 2)
    var plan := Cathedral.plan(terrain, REGION)
    var center: Vector3i = plan.get("center", Vector3i.ZERO)
    check(center == Vector3i(-430, 22, 425) and (Network._mix(REGION.x, REGION.y, SEED ^ 6821) & 7) == 0,
        "planejador da Catedral escolhe o salão raro e alto em coordenadas negativas")
    if plan.is_empty():
        return
    var supports: Dictionary = plan.get("supports", {})
    check(supports.size() == plan.candidates.size() and supports.get(NEAR_ENTRANCE) == ENTRANCE_CEILING.y,
        "cada candidato tem uma face de teto fixada sem depender de metadados do save")
    var qualified := 0
    var tallest := 0.0
    var deterministic := true
    var near: Dictionary = {}
    for start: Vector3i in plan.candidates:
        var key := chunk_of(start.x, start.z)
        var allowed := on_ready_column.bind(key, center, mini(18, int(plan.radius)))
        var ceiling: int = supports.get(start, -1)
        var hit := planned_at(start, terrain_at, allowed, ceiling)
        if hit.is_empty():
            continue
        if start == NEAR_ENTRANCE:
            near = hit
        var support: Vector3i = hit.support
        var floor_cell: Vector3i = hit.floor
        tallest = maxf(tallest, hit.clearance)
        qualified += int(terrain_at(support.x, support.y, support.z) == Ids.STONE
            and terrain_at(floor_cell.x, floor_cell.y, floor_cell.z) in Anchor.NATURAL_FLOORS
            and hit.cell + Vector3i.UP == support and hit.clearance >= HEADROOM
            and hit.position == Vector3(support) + Vector3(0.5, 0.0, 0.5))
        for dep: Vector3i in hit.cells:
            if dep != support and dep != floor_cell:
                deterministic = deterministic and terrain_at(dep.x, dep.y, dep.z) == Ids.AIR
        deterministic = deterministic and planned_at(start, terrain_at, allowed, ceiling) == hit
    check(qualified >= 6 and deterministic and tallest >= 20.0,
        "Salão gerado sem edits: %d agulhas elegíveis e %.1f blocos de folga máxima" % [qualified, tallest])
    check(not near.is_empty() and near.support == ENTRANCE_CEILING
        and near.floor == Vector3i(-420, 9, 421) and near.clearance == 24.0,
        "candidato da borda de chegada reproduz STONE original, piso e 24 blocos livres")
    var key_at_entry := chunk_of(NEAR_ENTRANCE.x, NEAR_ENTRANCE.z)
    var permit_entry := on_ready_column.bind(key_at_entry, center, mini(18, int(plan.radius)))
    check(planned_at(NEAR_ENTRANCE, terrain_without.bind(ENTRANCE_CEILING), permit_entry,
        int(supports.get(NEAR_ENTRANCE, -1))).is_empty(),
        "ler chunk com apoio minerado não realoca a agulha após recarga, mesmo sem histórico da sessão")
    var unchanged := true
    for key: Vector2i in chunks:
        unchanged = unchanged and block_digest(chunks[key]) == before_digests[key]
    check(not chunks.is_empty() and unchanged, "sondas não modificam nenhum byte dos chunks gerados (SHA-256)")
    print("CATEDRAL seed=", SEED, " region=", REGION, " center=", center,
        " elegíveis=", qualified, " folga máxima=", tallest)


func _initialize() -> void:
    place_limits(27, 31)
    var floor_cell := Vector3i(candidate.x, 27, candidate.z)
    var support := Vector3i(candidate.x, 31, candidate.z)
    var under := support + Vector3i.DOWN
    var hit := probe()
    check(not hit.is_empty() and hit.support == support and hit.cell == under
        and hit.position == Vector3(-40.5, 31.0, -34.5), "agulha nasce na face inferior sem salto de um voxel")
    check(not hit.is_empty() and hit.floor == floor_cell and hit.clearance == 2.0,
        "queda de um bloco em vão de três preserva exatamente dois de passagem")
    check(not hit.is_empty() and hit.cells == [floor_cell, floor_cell + Vector3i.UP,
        candidate, under, support], "dependências completas do piso firme ao teto para invalidar por edição")
    check(probe(2.01).is_empty() and probe(HEADROOM, 1.01).is_empty(),
        "queda maior ou margem de passagem maior recusam a folga-limite")
    check(probe() == hit and voxels.size() == 2, "repetição estável, sem criar bloco, minério ou apoio")
    check(Anchor.find(candidate, block_at, Callable(), HEADROOM, DROP).is_empty(),
        "não aceita sonda sem política de construção, rota e edições")
    for drop: float in [0.0, -0.01, INF, NAN]:
        check(probe(HEADROOM, drop).is_empty() and reads.is_empty(),
            "queda inválida não sonda o mundo: %s" % drop)

    for cell: Vector3i in [floor_cell, floor_cell + Vector3i.UP, candidate, under, support]:
        var previous: int = voxels.get(cell, Ids.AIR)
        for liquid: int in [Ids.WATER, Ids.FLOW_FIRST, Ids.FLOW_FALLING]:
            voxels[cell] = liquid
            check(probe().is_empty(), "água em %s bloqueia a agulha (ID %d)" % [cell, liquid])
        if previous == Ids.AIR:
            voxels.erase(cell)
        else:
            voxels[cell] = previous
    for cell: Vector3i in [floor_cell, under, support]:
        denied[cell] = true
        check(probe().is_empty(), "política da rota/edição recusa dependência, inclusive substituição de pedra %s" % cell)
        denied.clear()
    for kind: int in [Ids.IRON_ORE, Ids.DIAMOND_ORE, Ids.DEBORITE_ORE, Ids.BRICKS, Ids.POLISHED_STONE, Ids.PLANKS, -1]:
        voxels[support] = kind
        check(probe().is_empty(), "teto não é pedra natural pura (nem disfarça veio ou construção): %d" % kind)

    voxels[support + Vector3i.UP] = Ids.STONE
    voxels.erase(support)
    denied[support] = true
    check(probe().is_empty(), "política local de edição bloqueia realocação quando o apoio é removido")
    denied.clear()
    hit = probe()
    check(not hit.is_empty() and hit.support == support + Vector3i.UP,
        "controle de reprodução: helper genérico isolado acha pedra acima de apoio que virou ar")
    check(planned_at(candidate, block_at, permit, support.y).is_empty(),
        "face prevista impede realocação para o teto acima após perder o histórico da sessão")
    place_limits(24, 31)
    voxels[under] = Ids.STONE
    check(not probe().is_empty() and planned_at(candidate, block_at, permit, support.y).is_empty(),
        "pedra construída abaixo da face prevista não recebe agulha embora tenha folga")

    place_limits(29 - Anchor.MAX_DOWN, 29 + Anchor.MAX_UP)
    hit = probe()
    var unique := {}
    for at: Vector3i in reads:
        unique[at] = true
    check(not hit.is_empty() and hit.clearance == 28.0 and reads.size() == 31 and unique.size() == reads.size(),
        "salão alto até o limite: 31 leituras únicas, nenhuma varredura fora da coluna")
    place_limits(27, 30)
    check(probe().is_empty(), "um corredor de apenas dois blocos perde folga e nunca recebe agulha")
    place_limits(29 - Anchor.MAX_DOWN - 1, 29 + Anchor.MAX_UP)
    check(probe().is_empty() and reads.size() == 31, "piso muito profundo encerra no orçamento")
    place_limits(29 - Anchor.MAX_DOWN, 29 + Anchor.MAX_UP + 1)
    check(probe().is_empty() and reads.size() == 15, "teto muito alto encerra no orçamento sem consultar piso")

    validate_generated()
    print("Âncoras das Catedrais: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))
