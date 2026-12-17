extends SceneTree
## Em pedra maciça, comprova caminhos com duas células livres entre salões
## dos dois lados de X=0 e Z=0, sem depender da rede de ruídos preexistente.

const Network = preload("res://scripts/voxel/cave_network.gd")
const Ids = preload("res://scripts/core/ids.gd")
const STEPS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK, Vector3i.UP, Vector3i.DOWN]
var heights := PackedInt32Array()
var stone := PackedByteArray()
var failures := 0


func _chunk(cx: int, cz: int, world_seed: int) -> PackedByteArray:
    var blocks := stone.duplicate()
    Network.carve(blocks, heights, cx << 4, cz << 4, world_seed)
    return blocks


func _open(chunks: Dictionary, p: Vector3i) -> bool:
    if p.y < 4 or p.y >= 56:
        return false
    var key := Vector2i(p.x >> 4, p.z >> 4)
    if not chunks.has(key):
        return false
    var blocks: PackedByteArray = chunks[key]
    var i := (p.x & 15) + ((p.z & 15) << 4) + (p.y << 8)
    return blocks[i] == Ids.AIR and blocks[i + 256] == Ids.AIR


func _connected(chunks: Dictionary, start: Vector3i, goal: Vector3i) -> bool:
    if not _open(chunks, start):
        return false
    var seen := {start: true}
    var pending: Array[Vector3i] = [start]
    while not pending.is_empty():
        var p: Vector3i = pending.pop_back()
        if p == goal:
            return true
        var best := -1
        var distance := 2147483647
        for step: Vector3i in STEPS:
            var next := p + step
            if seen.has(next) or not _open(chunks, next):
                continue
            seen[next] = true
            pending.append(next)
            var d := (next - goal).length_squared()
            if d < distance:
                distance = d
                best = pending.size() - 1
        if best >= 0:
            var nearest := pending[best]
            pending[best] = pending.back()
            pending[-1] = nearest
    return false


func _test(world_seed: int) -> void:
    var chunks := {}
    for cz in range(-6, 6):
        for cx in range(-6, 6):
            if cx >= 0 and cz >= 0:
                continue
            chunks[Vector2i(cx, cz)] = _chunk(cx, cz, world_seed)
    var a := Network.center(-1, -1, world_seed)
    var b := Network.center(0, -1, world_seed)
    var c := Network.center(-1, 0, world_seed)
    if not _connected(chunks, a, b) or not _connected(chunks, a, c):
        push_error("Galeria interrompida na semente %d" % world_seed)
        failures += 1
    for p: Vector3i in [c, b, a]:
        var cx := p.x >> 4
        var cz := p.z >> 4
        if chunks[Vector2i(cx, cz)] != _chunk(cx, cz, world_seed):
            push_error("Dependência da ordem na semente %d" % world_seed)
            failures += 1


func _protected() -> void:
    var p := Network.center(0, 0, 1)
    var x := p.x & 15
    var z := p.z & 15
    var base := x + (z << 4)
    var blocks := stone.duplicate()
    heights.fill(p.y + 8)
    blocks[base + ((p.y - 2) << 8)] = Ids.WATER
    blocks[base + ((p.y - 1) << 8)] = Ids.BEDROCK
    var before := blocks.duplicate()
    Network.carve(blocks, heights, p.x & ~15, p.z & ~15, 1)
    if blocks[base + (p.y << 8)] != Ids.AIR:
        push_error("Centro do salão não escavado")
        failures += 1
    for i in range(blocks.size()):
        var y := i >> 8
        if blocks[i] != before[i] and (before[i] != Ids.STONE or y < 4 or y > p.y):
            push_error("Proteção de água, rocha ou superfície violada")
            failures += 1
            break


func _initialize() -> void:
    heights.resize(256)
    heights.fill(64)
    stone.resize(32768)
    stone.fill(Ids.STONE)
    for world_seed in range(1, 99):
        _test(world_seed)
    _test(121126)
    _test(1557406479)
    _protected()
    print("Rede subterrânea em rocha uniforme, 100 sementes, 200 rotas, falhas: ", failures)
    quit(1 if failures else 0)
