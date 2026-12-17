extends SceneTree
## Cache de malha do indicador, sem gerar terreno ou abrir mundo.
const Visual = preload("res://scripts/entities/ferrum_visual.gd")
const ORIGINS := [Vector3(-193.5, 9.0, 571.5), Vector3(-192.5, 9.0, 574.5), Vector3(-195.5, 10.0, 574.5)]
const RADIUS := 1.10
var failures := 0
var passes := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
    passes += int(ok)


func _rotate(i: int) -> PackedVector3Array:
    return PackedVector3Array([ORIGINS[i % 3], ORIGINS[(i + 1) % 3], ORIGINS[(i + 2) % 3]])


func _ids(board: Visual.PatternVisual) -> PackedInt64Array:
    var ids := PackedInt64Array()
    for m in board._mesh_cache:
        ids.append(m.get_instance_id())
    return ids


func _radii_and_number_tags(board: Visual.PatternVisual, points: PackedVector3Array, radius: float) -> bool:
    var arrays := board.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var which: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var marks := [0, 0, 0]
    for i in vertices.size():
        var mark := int(which[i].x)
        if mark < 0 or mark > 2:
            return false
        var p := board.global_transform * vertices[i] - points[mark]
        if p.y < 0.02 or p.y > 0.055 or Vector2(p.x, p.z).length() > radius + 0.0001:
            return false
        if int(which[i].y) == 2 and p.z > radius * 0.63:
            marks[mark] += 1
    return marks == [4, 8, 12]


func _cycle(board: Visual.PatternVisual) -> void:
    var ids := PackedInt64Array()
    var maximum := 0
    var stable := true
    var same_arrays := true
    var bounds := true
    var expected: Array[Array] = []
    for i in 3:
        # Referência óbvia: a malha não cacheada para a mesma ordem original.
        expected.append(Visual.PatternVisual._draw(_rotate(i), RADIUS).surface_get_arrays(0))
    for i in 36:
        var order := _rotate(i)
        board.set_pattern(order, RADIUS, 1.10, 0.56)
        var id := board.mesh.get_instance_id()
        if i < 3:
            stable = stable and id not in ids and board._mesh_cache.size() == i + 1
            ids.append(id)
        else:
            stable = stable and id == ids[i % 3] and board._mesh_cache.size() == 3
        maximum = maxi(maximum, board._mesh_cache.size())
        same_arrays = same_arrays and board.mesh.surface_get_arrays(0) == expected[i % 3]
        bounds = bounds and _radii_and_number_tags(board, order, RADIUS)
        bounds = bounds and board.mesh.get_surface_count() == 1 and board.get_child_count() == 0
        board.clear()
        stable = stable and not board.visible and board._mesh_cache.size() == mini(3, i + 1)
    _check(stable and maximum == 3 and ids.size() == 3,
        "36 anúncios cíclicos reutilizam os 3 primeiros IDs e clear conserva as 3 entradas")
    _check(same_arrays and bounds,
        "arrays iguais à montagem sem cache: a ordem dos números e raios no mundo não muda")


func _invalidation(board: Visual.PatternVisual) -> void:
    var previous := _ids(board)
    var order := _rotate(0)
    var shifted := order.duplicate()
    # A diferença é intencionalmente menor que o epsilon relativo.
    shifted[2] += Vector3(0.00024, 0.0, 0.0)
    _check(order[2].is_equal_approx(shifted[2]) and order[2] != shifted[2],
        "fixture modela centros absolutos diferentes dentro do epsilon aproximado")
    board.set_pattern(shifted, RADIUS)
    var exact_center := board._mesh_cache.size() == 1 and board.mesh.get_instance_id() not in previous
    var mesh_shifted := board.mesh.get_instance_id()
    var change_radius := RADIUS + 0.000001
    board.clear()
    board.set_pattern(shifted, change_radius)
    var exact_radius := board.mesh.get_instance_id() != mesh_shifted and board._cache_radius == change_radius
    _check(exact_center and is_equal_approx(change_radius, RADIUS) and exact_radius and board._mesh_cache.size() == 1,
        "mudança de centro ou raio invalida por igualdade exata, inclusive abaixo do epsilon")

    var current := board.mesh.get_instance_id()
    for i in shifted.size():
        shifted[i] += Vector3(18.0, -2.0, 15.0)
    board.set_pattern(shifted, change_radius)
    _check(board._mesh_cache.size() == 1 and board.mesh.get_instance_id() != current
        and _radii_and_number_tags(board, shifted, change_radius), "translação absoluta da família também descarta a anterior")
    board.set_pattern(order, RADIUS)
    var first := board.mesh.get_instance_id()
    order[0].x += 0.3
    _check(board._cache_family[0] == ORIGINS[0] and board._order_cache[0][0] == ORIGINS[0]
        and board._points[0] == ORIGINS[0], "arrays de entrada não são retidos por referência mutável")
    # Uma família tem seis permutações matemáticas, mas o jogo só emite três
    # rotações; até numa chamada adversa de teste o cache não cresce.
    for i in range(1, 3):
        board.set_pattern(_rotate(i), RADIUS)
    var after := _ids(board)
    var odd := PackedVector3Array([ORIGINS[0], ORIGINS[2], ORIGINS[1]])
    board.set_pattern(odd, RADIUS)
    _check(first in after and first not in _ids(board) and board._mesh_cache.size() == 3
        and _radii_and_number_tags(board, odd, RADIUS), "quarta ordem adversa despeja a mais antiga, sem misturar algarismos")


func _lifecycle(host: Node3D, board: Visual.PatternVisual) -> void:
    var fresh := Visual.PatternVisual.new()
    host.add_child(fresh)
    fresh.set_pattern(_rotate(0), RADIUS)
    board.set_pattern(_rotate(0), RADIUS)
    _check(fresh.mesh != board.mesh and fresh._mesh_cache.size() == 1 and board._mesh_cache.size() == 3,
        "outra instância monta seu cache local na mesma arena")
    fresh.free()
    var handles: Array[WeakRef] = []
    for m in board._mesh_cache:
        handles.append(weakref(m))
    var previous := _ids(board)
    board.impact(0, ORIGINS[0], RADIUS)
    var active: bool = board._animation != null and board._animation.is_running()
    board.visibility_changed.connect(func():
        if board._releasing:
            board.set_pattern(_rotate(2), RADIUS))
    host.remove_child(board)
    _check(active and board.mesh == null and board._points.is_empty() and board._radius == 0.0 and not board.visible
        and board._mesh_cache.is_empty() and board._order_cache.is_empty() and board._cache_family.is_empty()
        and board._cache_radius == 0.0 and board._animation == null and board.next_index == -1,
        "sair da árvore limpa mesh, chaves, raio e Tween, mesmo com callback reentrante")
    await process_frame
    var released := true
    for weak in handles:
        released = released and weak.get_ref() == null
    _check(released, "sem referências a malhas da família após remover o nó")
    host.add_child(board)
    board.set_pattern(_rotate(0), RADIUS)
    _check(board.visible and board.mesh != null and board.mesh.get_instance_id() not in previous
        and board._mesh_cache.size() == 1 and board.next_index == 0 and board._current == -1,
        "re-adicionar a mesma instância recompõe o primeiro aviso sem estado antigo")
    var latest: WeakRef = weakref(board.mesh)
    board.queue_free()
    await process_frame
    await process_frame
    _check(not is_instance_valid(board) and latest.get_ref() == null and get_processed_tweens().is_empty(),
        "liberar o nó descarta a última malha e não deixa Tween ativo")


func _run() -> void:
    var host := Node3D.new()
    host.position = Vector3(21.0, -5.0, 31.0)
    host.rotation.y = 0.71
    root.add_child(host)
    var board := Visual.PatternVisual.new()
    host.add_child(board)
    _cycle(board)
    _invalidation(board)
    await _lifecycle(host, board)
    host.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    print("Ferrúm cache: %d passaram, %d falharam" % [passes, failures])
    quit(int(failures != 0))
