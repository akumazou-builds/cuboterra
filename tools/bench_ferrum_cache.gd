extends "res://tools/bench_ferrum_cue.gd"
## Godot 4.7.2 --headless -s tools/bench_ferrum_cache.gd [-- --before-cache]
## Eventos e física do motor, nunca tempo de GPU/FPS. --before-cache só no commit dfa031c.
var _before_cache := false


func _cue_scenario(game: FerrumFixture) -> void:
    _before_cache = "--before-cache" in OS.get_cmdline_user_args()
    var world := game.world
    var system := game.ferrum_encounter
    var above := RUST_FEET + Vector3.UP * 64.0
    var none := _cue_tweens()
    var signals := _signal_counts(game)
    game.player.move(above, true)
    await process_frame
    var points := _ferrum_light_points()
    var lights := _lighting(world, points)
    var terrain := _terrain_hashes(world)
    _check(await _cue_idle(world) == Vector3i.ZERO and system.get_child_count() == 0, "Fora: zero consultas")
    game.player.move(RUST_FEET, true)
    await process_frame
    _check(await _cue_idle(world) == Vector3i.ZERO and not is_instance_valid(system.warning)
        and not is_instance_valid(system.boss), "Altar: zero consultas em repouso, nenhum aviso nem ator")
    if not _activate_ferrum(game):
        _check(false, "Ferrúm não ativou pelo uso real")
        return
    var actor: Node3D = system.boss
    var safe := _certified_safe_cells(world, system.arena)
    if safe.is_empty():
        _check(false, "O patamar não tem posição lateral certificada")
        return
    game.player.move(safe[0])
    var actual := await _physical_pattern(game, actor, none)
    if actual.is_empty():
        return
    print("FERRUM_CACHE_REAL ", actual)
    actor.set_physics_process(false)
    var physical_cue: Node3D = system.warning
    var physical_mesh: WeakRef = weakref(physical_cue.mesh)
    # Recolhe o aviso anterior para uma contagem realmente fria e depois envia 36
    # anúncios pela conexão real do controlador; chefe e fixture seguem os mesmos.
    system._remove_pattern()
    await process_frame
    _check(not is_instance_valid(physical_cue) and physical_mesh.get_ref() == null, "Aviso físico desaloca antes do A/B")
    var order: PackedVector3Array = actual.order
    var radius: float = actual.radius
    var collected := _cycle_orders(game, actor, order, radius, none)
    if collected.is_empty():
        return
    var cue := system.warning as MeshInstance3D
    var before: Vector3i = world.counters()
    _check(await _cue_idle(world) == Vector3i.ZERO and not cue.visible and _cue_tweens() == none,
        "Aviso oculto retém só a geometria, zero trabalho em repouso")
    if not _before_cache:
        await _probe_exact_family(game, actor, cue, order, radius, collected.refs, none)
    _check(world.counters() == before, "Teste de chaves/retirada do aviso não consulta o mundo")
    var cold := _fire(actor, system, order, radius)
    var retained := _watch_resources(cold)
    actor.cleared.emit()
    var suspended := await _cue_cancel_stress(game, actor, order, radius, safe[0], none)
    _check(suspended == Vector3i.ZERO and _live(retained) >= 1, "Suspender pausa o aviso sem perder a família")
    await _cue_dispose(game, actor, order, radius, signals, above, none)
    _check(_live(retained) == 0, "Ao invalidar e sair, as referências fracas das malhas somem")
    _check(points.size() == 42 and lights == _lighting(world, points) and terrain == _terrain_hashes(world)
        and world.desired_writes == 0 and world.lighting_writes == 0,
        "42 amostras de luz/spawn e terreno intactas")


func _cycle_orders(game: FerrumFixture, actor: Node3D, order: PackedVector3Array,
        radius: float, none: Dictionary) -> Dictionary:
    var system := game.ferrum_encounter
    var before: Vector3i = game.world.counters()
    var all_ids := {}
    var last_ids := [-1, -1, -1]
    var fingerprints := ["", "", ""]
    var refs: Array[WeakRef] = []
    var cold: Array[int] = []
    var warm: Array[int] = []
    var sizes: Array[int] = []
    var owner := 0
    var material := 0
    var first_builds := 0
    var later_builds := 0
    var max_refs := 0
    var topology := {}
    var surface_bytes := 0
    var unpacked_bytes := 0
    var deviations := {}
    for i in ROTATIONS:
        var key := i % 3
        var ordered := PackedVector3Array([order[key], order[(key + 1) % 3], order[(key + 2) % 3]])
        actor.phase = &"windup"
        var t := Time.get_ticks_usec()
        actor.telegraph.emit(ordered, radius, 1.10, 0.56)
        var elapsed := Time.get_ticks_usec() - t
        if i < 3:
            cold.append(elapsed)
        else:
            warm.append(elapsed)
        var cue := system.warning as MeshInstance3D
        if not is_instance_valid(cue) or not cue.mesh is ArrayMesh:
            _check(false, "Anúncio não criou uma ArrayMesh")
            return {}
        var m := cue.mesh as ArrayMesh
        var id := m.get_instance_id()
        if owner == 0:
            owner = cue.get_instance_id()
            material = cue.material_override.get_instance_id()
        if owner != cue.get_instance_id() or material != cue.material_override.get_instance_id():
            deviations["nó ou material"] = i
        var fingerprint := _fingerprint(cue)
        if fingerprints[key] == "":
            fingerprints[key] = fingerprint
        if fingerprint != fingerprints[key] or not _warning_discs_match(cue, ordered, radius):
            deviations["hash ou geometria"] = i
        if not all_ids.has(id):
            all_ids[id] = true
            refs.append(weakref(m))
            if i < 3:
                first_builds += 1
            else:
                later_builds += 1
        if not _before_cache and last_ids[key] != -1 and last_ids[key] != id:
            deviations["ID"] = i
        last_ids[key] = id
        var stored := _watch_resources(cue)
        max_refs = maxi(max_refs, stored.size())
        if _live(refs) != stored.size() or not stored.map(func(w: WeakRef) -> int:
                return w.get_ref().get_instance_id()).has(id):
            deviations["refs"] = i
        if (_count_drawn(system) != 1 or m.get_surface_count() != 1 or _tris(m) != 456
                or m.surface_get_array_len(0) > 543 or cue.get_child_count() != 0
                or cue.is_processing() or cue.is_physics_processing() or _cue_tweens() != none):
            deviations["visibilidade/topologia/processamento"] = i
        sizes.append(stored.size())
        if not topology.has(key):
            var encoded := _encoded_surface_bytes(m)
            var unpacked := _unpacked_surface_bytes(m)
            topology[key] = [m.surface_get_array_len(0), _tris(m), encoded, unpacked]
            surface_bytes = maxi(surface_bytes, encoded)
            unpacked_bytes = maxi(unpacked_bytes, unpacked)
        actor.cleared.emit()
        if _count_drawn(system) != 0 or _cue_tweens() != none:
            deviations["limpeza"] = i
        # Não reter uma referência forte durante a próxima chamada, nem no A nem no B.
        m = null
    var expected_later := ROTATIONS - 3 if _before_cache else 0
    var expected_refs := 1 if _before_cache else 3
    var expected_warm_sizes: Array[int] = []
    expected_warm_sizes.resize(ROTATIONS)
    expected_warm_sizes.fill(expected_refs)
    if not _before_cache:
        expected_warm_sizes[0] = 1
        expected_warm_sizes[1] = 2
    var reads: Vector3i = game.world.counters() - before
    _check(deviations.is_empty() and sizes == expected_warm_sizes and first_builds == 3
        and later_builds == expected_later and max_refs == expected_refs and reads == Vector3i.ZERO,
        "36 anúncios com chaves reais, um nó/mesh visível e sem scans; cardinalidade fria/quente verificada")
    _check(fingerprints[0] != fingerprints[1] and fingerprints[0] != fingerprints[2]
        and fingerprints[1] != fingerprints[2], "As três ordens têm geometria/transform distintos")
    print("FERRUM_CACHE_FINGERPRINT ", fingerprints, " vertices_tris_packed_unpacked=", topology)
    print("FERRUM_CACHE_ROTATIONS before=", _before_cache, " N=", ROTATIONS, " builds_first3=", first_builds,
        " builds_next33=", later_builds, " refs_max=", max_refs, " one_mesh_drawn=1 surfaces=1 tris=456 max_verts=543",
        " encoded_mesh_channel_B=", surface_bytes, " encoded_cached_channel_ceiling_B=", surface_bytes * max_refs,
        " unpacked_mesh_channel_B=", unpacked_bytes, " cold_us=", cold, " warm_p50_p95_us=", _percentiles(warm),
        " reads=", reads, " ref_counts=", sizes, " deviations=", deviations)
    return {"refs": refs}


func _count_drawn(system: Node3D) -> int:
    var out := 0
    for child: Node in system.get_children():
        if child.name.begins_with("ImpactosDeFerrum") and child is MeshInstance3D:
            out += int(child.is_visible_in_tree() and child.mesh != null)
    return out


func _fire(actor: Node3D, system: Node3D, order: PackedVector3Array, radius: float) -> MeshInstance3D:
    actor.phase = &"windup"
    actor.telegraph.emit(order, radius, 1.10, 0.56)
    return system.warning as MeshInstance3D


func _watch_resources(cue: MeshInstance3D) -> Array[WeakRef]:
    var out: Array[WeakRef] = []
    if _before_cache:
        if is_instance_valid(cue.mesh):
            out.append(weakref(cue.mesh))
    else:
        var current: Array = cue.get("_mesh_cache")
        for m: ArrayMesh in current:
            out.append(weakref(m))
    return out


func _live(resources: Array[WeakRef]) -> int:
    var out := 0
    for r: WeakRef in resources:
        out += int(r.get_ref() != null)
    return out


func _fingerprint(cue: MeshInstance3D) -> String:
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(var_to_bytes(cue.global_transform))
    hash.update(var_to_bytes(cue.mesh.surface_get_arrays(0)))
    return hash.finish().hex_encode()


func _encoded_surface_bytes(mesh: ArrayMesh) -> int:
    if not RenderingServer.has_method("mesh_get_surface"):
        return 0
    var packed: Dictionary = RenderingServer.call("mesh_get_surface", mesh.get_rid(), 0)
    var result := 0
    for k in ["vertex_data", "attribute_data", "skin_data", "index_data"]:
        var channel: PackedByteArray = packed.get(k, PackedByteArray())
        result += channel.size()
    return result


func _unpacked_surface_bytes(mesh: ArrayMesh) -> int:
    var channels := mesh.surface_get_arrays(0)
    var total := 0
    for channel in channels:
        if channel is PackedByteArray:
            total += channel.size()
        elif channel is PackedVector3Array:
            total += channel.size() * 12
        elif channel is PackedVector2Array:
            total += channel.size() * 8
        elif channel is PackedInt32Array:
            total += channel.size() * 4
    return total


func _probe_exact_family(game: FerrumFixture, actor: Node3D, cue: MeshInstance3D,
        order: PackedVector3Array, radius: float, old: Array[WeakRef], none: Dictionary) -> void:
    var system := game.ferrum_encounter
    var radii_shift := radius + 0.000001
    var previous_id := cue.mesh.get_instance_id()
    _fire(actor, system, order, radii_shift)
    _check(_live(old) == 0 and _watch_resources(cue).size() == 1 and cue.mesh.get_instance_id() != previous_id,
        "Raio vizinho, mesmo se quase igual, não colide com chave anterior")
    var radii := _watch_resources(cue)
    var copy := order.duplicate()
    copy[2] += Vector3.FORWARD * 0.000244140625
    _fire(actor, system, copy, radii_shift)
    _check(_live(radii) == 0 and _watch_resources(cue).size() == 1,
        "Alterar um único centro, mesmo muito pouco, limpa a família exata")
    var signature := _fingerprint(cue)
    var id := cue.mesh.get_instance_id()
    var same := copy.duplicate()
    copy[1] += Vector3(1.0, 0.0, 0.3)
    actor.cleared.emit()
    _fire(actor, system, same, radii_shift)
    _check(cue.mesh.get_instance_id() == id and _fingerprint(cue) == signature,
        "Mutar os pontos do emissor depois do anúncio não muda a chave nem sua malha")
    var r := _watch_resources(cue)
    actor.phase = &"pulse"
    actor.impact_at.emit(0, same[0], radii_shift)
    _check(_cue_tweens().size() == none.size() + 1, "Efeito verdadeiramente ativo antes de retirar a árvore")
    system.remove_child(cue)
    _check(is_instance_valid(cue) and cue.mesh == null and _watch_resources(cue).is_empty() and _live(r) == 0
        and not cue.visible and _cue_tweens() == none,
        "Sair da árvore limpa mesh, cache e Tween mesmo se o nó ainda é retido")
    system.add_child(cue)
    _fire(actor, system, same, radii_shift)
    _check(cue.mesh != null and cue.mesh.get_instance_id() != id and _fingerprint(cue) == signature
        and _watch_resources(cue).size() == 1,
        "Reanexar o mesmo nó recompila frio a mesma geometria canônica")
    actor.cleared.emit()
    await process_frame
