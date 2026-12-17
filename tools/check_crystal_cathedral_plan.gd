extends SceneTree
## Confere a altura e a passagem real de uma Catedral, sem salvar mundo.
const Plan = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Cave = preload("res://scripts/voxel/cave_network.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const REGION := Vector2i(-4, 3)
const CENTER := Vector3i(-430, 22, 425)
const APPROACH := Vector3i(-411, 12, 424)
const ARRIVAL := Vector3i(-420, 10, 421)
const SUPPORT := Vector3i(-420, 35, 421)
const BASE_KEYS := [Vector2i(-27, 26), Vector2i(-28, 26), Vector2i(-27, 27),
    Vector2i(-14, 27), Vector2i(-13, 35), Vector2i(-13, 21), Vector2i(-10, 21)]
# Registro do gerador original bffd25b, antes de consultar Catedrais.
const BASE_HASH := {
    1: "4d22ab7c4def60e4369069b9675c8d999974da364cdee0d8b25ce4324608cbf1",
    2: "ba55f6a81af7b802d4974272886037e46cc55def0b48cbb7404e585f291d8f01",
}

var generator = Terrain.new(SEED, 1.0, false, 2)
var chunks := {}
var failures := 0
var removed_support := Vector3i.ZERO


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _run() -> void:
    var spec := Plan.plan(generator, REGION)
    _check(spec.get("center") == CENTER and spec.get("radius") == 15, "salão raro de referência aprovado")
    if spec.is_empty():
        quit(1)
        return
    _check(spec == Plan.plan(generator, REGION, true), "fast path após as outras variantes preserva a seleção")
    _check(spec == Plan.plan(generator, REGION), "planejamento determinístico")
    _check(Plan.plan(Terrain.new(SEED, 1.0, false, 0), REGION).is_empty(), "sem rede não há Catedral")
    _check(Plan.plan(generator, Vector2i(-2, 2), true).is_empty(), "exclui Mina também no fast path")
    var rare_roots := Vector2i(-2, -3)
    _check((Cave._mix(rare_roots.x, rare_roots.y, SEED ^ 6821) & 7) == 0
        and not Roots.plan(generator, rare_roots).is_empty() and Plan.plan(generator, rare_roots).is_empty(),
        "Gruta das Raízes tem prioridade até em salão raro")
    _check(not Roots.plan(generator, Vector2i(-2, 3)).is_empty() and Plan.plan(generator, Vector2i(-2, 3)).is_empty()
        and not Rust.plan(generator, Vector2i(-2, 4)).is_empty() and Plan.plan(generator, Vector2i(-2, 4)).is_empty(),
        "preserva as duas outras variantes de referência")

    var low := CENTER.y
    var high := CENTER.y
    while block_at(CENTER.x, low - 1, CENTER.z) == Ids.AIR:
        low -= 1
    while block_at(CENTER.x, high + 1, CENTER.z) == Ids.AIR:
        high += 1
    _check(low == 9 and high == 35, "coluna central tem 27 blocos reais de ar")
    var valid := true
    var anchors := {}
    var supports: Dictionary = spec.supports
    for cell: Vector3i in spec.candidates:
        if absi(cell.x - CENTER.x) < 4 or absi(cell.z - CENTER.z) < 4:
            valid = false
        var key := Vector2i(cell.x >> 4, cell.z >> 4)
        var anchor := Anchor.find(cell, block_at, _allowed.bind(key), 2.0, 0.85)
        if not anchor.is_empty() and float(anchor.clearance) > 20.0 and anchor.support.y == supports.get(cell, -1):
            anchors[anchor.support] = cell
    _check(valid and anchors.size() == 8 and anchors.has(SUPPORT), "oito suportes naturais conferem com a previsão")
    var fixed_probe: Vector3i = Vector3i(SUPPORT.x, CENTER.y + 2, SUPPORT.z)
    var fixed_key := Vector2i(fixed_probe.x >> 4, fixed_probe.z >> 4)
    removed_support = SUPPORT
    var shifted := Anchor.find(fixed_probe, block_at, _allowed.bind(fixed_key), 2.0, 0.85)
    _check(supports.get(fixed_probe) == SUPPORT.y
        and (shifted.is_empty() or shifted.support.y != supports.get(fixed_probe)),
        "retirar apoio não permite subir cristal ao próximo bloco")
    removed_support = Vector3i.ZERO
    _check(_approach(), "trajeto seco pela galeria leste até debaixo de um cristal")

    for layout: int in [1, 2]:
        var test_gen = Terrain.new(SEED, 1.0, false, layout)
        _check(not Plan.plan(test_gen, REGION).is_empty() and _fingerprint(test_gen) == BASE_HASH[layout],
            "layout %d preserva bytes do gerador anterior" % layout)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _allowed(p: Vector3i, key: Vector2i) -> bool:
    var delta := Vector2i(p.x - CENTER.x, p.z - CENTER.z)
    return p.y >= 4 and Vector2i(p.x >> 4, p.z >> 4) == key and delta.length_squared() <= 225


func block_at(x: int, y: int, z: int) -> int:
    if Vector3i(x, y, z) == removed_support:
        return Ids.AIR
    var key := Vector2i(x >> 4, z >> 4)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        chunks[key] = chunk.blocks
    return chunks[key][(x & 15) + ((z & 15) << 4) + (y << 8)]


func _block(p: Vector3i) -> int:
    return block_at(p.x, p.y, p.z)


func _approach() -> bool:
    var cells: Array[Vector3i] = []
    for x in range(APPROACH.x, ARRIVAL.x - 1, -1):
        cells.append(Vector3i(x, 12 if x >= -411 else (11 if x >= -416 else 10), 424))
    for z in range(423, ARRIVAL.z - 1, -1):
        cells.append(Vector3i(ARRIVAL.x, ARRIVAL.y, z))
    for i in cells.size():
        var p := cells[i]
        if _block(p) != Ids.AIR or _block(p + Vector3i.UP) != Ids.AIR                 or not Blocks.is_solid_block(_block(p + Vector3i.DOWN)):
            return false
        if i > 0:
            var d := p - cells[i - 1]
            if d.y > 0 or d.y < -1 or absi(d.x) + absi(d.z) != 1:
                return false
            if d.y < 0 and _block(p + Vector3i.UP * 2) != Ids.AIR:
                return false
    return cells.front() == APPROACH and cells.back() == ARRIVAL


func _fingerprint(test_gen) -> String:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    for k: Vector2i in BASE_KEYS:
        var chunk := Chunk.new(k.x, k.y)
        test_gen.generate_chunk(chunk)
        h.update(chunk.blocks)
        h.update(chunk.biomes)
    return h.finish().hex_encode()
