extends SceneTree
## Checagem geométrica dos pontos, separada do percurso com Input no jogo.
const Journey = preload("res://tools/phase5_journey_route.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")

var generator = Terrain.new(Journey.SEED, 1.0, false, 2)
var chunks := {}
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _run() -> void:
    var legs := [Journey.surface_to_mine(generator), Journey.mine_to_grotto(),
        Journey.grotto_to_rust(), Journey.rust_to_wall()]
    var labels := ["superfície à Mina", "Mina à Gruta", "Gruta à Galeria", "Galeria ao veio"]
    for i in legs.size():
        var leg: Array[Vector3i] = legs[i]
        _check(leg.size() >= 2 and _accessible(leg, i == 2), labels[i])
        if i > 0:
            _check(legs[i - 1].back() == leg.front(), "ligação contínua: " + labels[i])
    _check(_ray_from(legs.back().back()), "raio real de mineração alcança o apoio do veio")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _accessible(route: Array[Vector3i], strict_headroom: bool) -> bool:
    var rises := 0
    for i in route.size():
        var p := route[i]
        if (_block(p) != Ids.AIR or _block(p + Vector3i.UP) != Ids.AIR
                or not BlockDB.is_solid_block(_block(p + Vector3i.DOWN))):
            print("Piso ou folga inválido em ", p)
            return false
        if i == 0:
            continue
        var prev := route[i - 1]
        var d := p - prev
        if absi(d.x) + absi(d.z) != 1 or absi(d.y) > 1:
            print("Passo não cardinal/modesto: ", prev, " -> ", p)
            return false
        if d.y > 0:
            rises += 1
            if _block(prev + Vector3i.UP * 2) != Ids.AIR:
                return false
            if strict_headroom and _block(p + Vector3i.UP * 2) != Ids.AIR:
                return false
        elif d.y < 0 and _block(p + Vector3i.UP * 2) != Ids.AIR:
            return false
    print("Passos: ", route.size() - 1, ", subidas de um bloco: ", rises)
    return true


func _block(p: Vector3i) -> int:
    var key := Vector2i(p.x >> 4, p.z >> 4)
    if not chunks.has(key):
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        chunk.state = 1
        chunks[key] = chunk
    return chunks[key].blocks[(p.x & 15) + ((p.z & 15) << 4) + (p.y << 8)]


func _ray_from(cell: Vector3i) -> bool:
    _block(Journey.RUST_SUPPORT)
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world.chunks = chunks
    world._solid_tbl = BlockDB.SOLID
    var from := Vector3(cell) + Vector3(0.5, 1.62, 0.5)
    var to := Vector3(Journey.RUST_SUPPORT) + Vector3.ONE * 0.5
    var hit: Dictionary = world.raycast(from, (to - from).normalized(), 5.0)
    world.free()
    return hit.get("pos") == Journey.RUST_SUPPORT
