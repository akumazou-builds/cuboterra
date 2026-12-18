extends SceneTree
## Exercita a fila real com chunks montados em memória, sem perfil ou arquivos de mundo.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
var failures := 0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _run() -> void:
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    w._last_focus_chunk = Vector2i.ZERO
    w.render_distance = 8
    for z in range(-10, 11):
        for x in range(-10, 11):
            var k := Vector2i(x, z)
            var ch := Chunk.new(x, z)
            ch.root = Node3D.new()
            w.add_child(ch.root)
            ch.state = 1
            ch.meshed = true
            ch.dirty_mask = 0
            ch.surface_only = w._want_surface_only(k, ch)
            w.chunks[k] = ch
    var measurements := PackedInt64Array()
    for repeat in range(360):
        var started := Time.get_ticks_usec()
        for key in w.chunks:
            w._try_queue_mesh(key)
        if repeat >= 20:
            measurements.append(Time.get_ticks_usec() - started)
    measurements.sort()
    print("FRONTIER chunks=", w.chunks.size(), " batches=", measurements.size(),
        " p50_us=", measurements[measurements.size() >> 1], " p95_us=", measurements[floori(measurements.size()*.95)],
        " max_us=", measurements[-1])
    _check(w._mesh_queue.is_empty(), "limpos no mesmo detalhe não entram na fila")
    var key := Vector2i.ZERO
    var c = w.chunks[key]
    c.dirty_mask = 2
    w._try_queue_mesh(key)
    w._try_queue_mesh(key)
    _check(w._mesh_queue == [key] and c.dirty_mask == 2, "edição preserva a seção e o pedido não duplica")
    w._mesh_queue.clear()
    c.dirty_mask = 0
    c.surface_only = true
    var neighbor = w.chunks[Vector2i.RIGHT]
    neighbor.state = 0
    w._try_queue_mesh(key)
    _check(w._mesh_queue.is_empty() and c.dirty_mask == 0, "troca de detalhe espera o vizinho")
    neighbor.state = 1
    w._try_queue_mesh(key)
    _check(w._mesh_queue == [key] and c.dirty_mask == 255, "troca de detalhe recalcula todas as seções")
    w._mesh_queue.clear()
    c.dirty_mask = 0
    c.meshed = false
    w._try_queue_mesh(key)
    _check(w._mesh_queue == [key] and c.dirty_mask == 255, "primeira malha continua entrando na fila")
    w.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    quit(int(failures > 0))
