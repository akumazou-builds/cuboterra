extends SceneTree
## Testa planejamento e a estimativa de alcance de uma parede em voxels reais.
const Plan = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Anchor = preload("res://scripts/voxel/rust_gallery_anchor.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const REGION := Vector2i(-2, 4)
const CENTER := Vector3i(-197, 14, 574)
const SAFE_FEET := Vector3i(-197, 8, 574)
const ARRIVAL := Vector3i(-195, 10, 568)
const MINE_FEET := Vector3i(-193, 11, 582)
const SUPPORT := Vector3i(-191, 15, 584)

var generator = Terrain.new(SEED, 1.0, false, 2)
var chunks := {}
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _run() -> void:
    var layout := Plan.plan(generator, REGION)
    _check(layout.get("center") == CENTER and int(layout.get("radius", 0)) == 18,
        "região de referência contém Galerias com raio limitado")
    if layout.is_empty():
        quit(1)
        return
    _check(layout == Plan.plan(generator, REGION), "planta determinística")
    _check(Plan.plan(Terrain.new(SEED, 2.0, false, 2), REGION).get("center") == CENTER,
        "referência também existe na escala expandida")
    _check(Plan.plan(Terrain.new(SEED, 1.0, false, 0), REGION).is_empty(), "sem rede não há Galerias")
    _check(Plan.plan(generator, Vector2i(-2, 2)).is_empty(), "não ocupa região da Mina")
    _check(not Roots.plan(generator, Vector2i(-2, 3)).is_empty() and Plan.plan(generator, Vector2i(-2, 3)).is_empty(),
        "não sobrepõe Grutas e Dona Brota")
    _check(_stand(SAFE_FEET) and _stand(ARRIVAL), "piso seco no centro e na chegada da galeria")
    var valid := true
    var anchors := {}
    for candidate: Dictionary in layout.candidates:
        var cell: Vector3i = candidate.cell
        var direction: Vector3i = candidate.direction
        var axis_gap := absi(cell.z - CENTER.z) if direction.x != 0 else absi(cell.x - CENTER.x)
        var key := Vector2i(cell.x >> 4, cell.z >> 4)
        if direction.y != 0 or direction.length_squared() != 1 or axis_gap < 5:
            valid = false
        var anchor := Anchor.find(cell, direction, _block_at, _allowed.bind(key, layout.radius))
        if not anchor.is_empty():
            anchors[anchor.support] = true
    _check(valid, "candidatos em paredes fora dos eixos de chegada")
    _check(anchors.size() == 4 and anchors.has(SUPPORT), "quatro âncoras com dependências no mesmo chunk")
    _check(_mining_access(), "piso acessível e raio real atingem suporte da marca")

    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _allowed(p: Vector3i, key: Vector2i, radius: int) -> bool:
    var gap := Vector2i(p.x - CENTER.x, p.z - CENTER.z)
    return Vector2i(p.x >> 4, p.z >> 4) == key and gap.length_squared() <= radius * radius


func _block_at(x: int, y: int, z: int) -> int:
    var key := Vector2i(x >> 4, z >> 4)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        chunk.state = 1
        chunks[key] = chunk
    return chunks[key].blocks[(x & 15) + ((z & 15) << 4) + (y << 8)]


func _block(cell: Vector3i) -> int:
    return _block_at(cell.x, cell.y, cell.z)


func _stand(cell: Vector3i) -> bool:
    return (_block(cell) == Ids.AIR and _block(cell + Vector3i.UP) == Ids.AIR
        and BlockDB.is_solid_block(_block(cell + Vector3i.DOWN)))


func _mining_access() -> bool:
    var path: Array[Vector3i] = [ARRIVAL, Vector3i(-194, 10, 568), Vector3i(-193, 10, 568)]
    for z in range(569, 583):
        path.append(Vector3i(-193, 9 if z <= 579 else (10 if z <= 581 else 11), z))
    for i in path.size():
        var cell := path[i]
        if not _stand(cell):
            return false
        if i > 0:
            var d := cell - path[i - 1]
            if (absi(d.x) + absi(d.z) != 1 or absi(d.y) > 1
                    or (d.y > 0 and _block(path[i - 1] + Vector3i.UP * 2) != Ids.AIR)
                    or (d.y < 0 and _block(cell + Vector3i.UP * 2) != Ids.AIR)):
                return false
    if path.back() != MINE_FEET:
        return false
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world._solid_tbl = BlockDB.SOLID
    world.chunks = chunks
    var from := Vector3(MINE_FEET) + Vector3(0.5, 1.62, 0.5)
    var aim := Vector3(SUPPORT) + Vector3.ONE * 0.5
    var hit: Dictionary = world.raycast(from, (aim - from).normalized(), 5.0)
    world.free()
    return hit.get("pos") == SUPPORT
