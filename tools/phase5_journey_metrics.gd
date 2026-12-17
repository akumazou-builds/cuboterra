extends RefCounted
## Instrumento passivo do percurso: observa sinais somente durante a execução
## de QA. Não injeta entrada, não inicia timers, não muda o mundo/salvamento.
## "Pico" é de nós locais/atividade de chunks entre marcos; cache é amostrado
## nos marcos, não é memória total do processo. Não mede FPS, GPU ou CPU.
const SCOPES := ["mine", "grotto", "brota"]

var violations: Array[String] = []
var _game: Node
var _tree: SceneTree
var _world: Node
var _scopes := {}
var _local := {}
var _counts := {}
var _peaks := {}
var _total := Vector3i.ZERO
var _total_peak := Vector3i.ZERO
var _active := {}
var _active_peak := 0
var _phases := {}
var _activations := 0
var _deactivations := 0
var _session := 0
var _started_at := 0
var _previous := "attach"
var _captures := 0


func _init(game: Node = null) -> void:
    if game != null:
        attach(game)


## Anexe depois de _ready de GameWorld; pode reanexar após reabrir um mundo.
func attach(game: Node) -> void:
    detach()
    _game = game
    _tree = game.get_tree()
    _world = game.world
    _session += 1
    _started_at = Time.get_ticks_usec()
    _previous = "attach"
    if _tree == null or not is_instance_valid(_world):
        _failed("attach requer GameWorld pronto na árvore")
        return
    _local.clear()
    _total = Vector3i.ZERO
    _counts.clear()
    for scope: String in SCOPES:
        _counts[scope] = Vector3i.ZERO
    for controller: Node in [game.mine_encounter, game.root_grotto, game.dona_brota_encounter]:
        if is_instance_valid(controller):
            var property_index := [game.mine_encounter, game.root_grotto, game.dona_brota_encounter].find(controller)
            _scopes[controller] = SCOPES[property_index]
            for child: Node in controller.get_children():
                _index(child)
    for key: Vector2i in _world.chunks:
        if _world.chunks[key].simulating:
            _active[key] = true
    _reset_window()
    _tree.node_added.connect(_on_added)
    _tree.node_removed.connect(_on_removed)
    _world.simulation_activated.connect(_on_activate)
    _world.simulation_deactivated.connect(_on_deactivate)


## Passe nomes de atores que já devem ter saído: "brocaco", "dona_brota".
## Capture depois de ceder um quadro quando quiser avaliar limpeza de nós.
func capture(label: String, absent_actors: Array = []) -> Dictionary:
    if not is_instance_valid(_game) or not is_instance_valid(_world):
        _failed(label + ": sem mundo anexado")
        return {}
    var present := {"brocaco": 0, "dona_brota": 0}
    var ticking := {"brocaco": 0, "dona_brota": 0}
    var actor_phases := {}
    var visible := {"mine": 0, "grotto": 0, "brota": 0}
    var queued := 0
    for id: int in _local:
        var node := instance_from_id(id) as Node
        if node == null:
            _failed(label + ": nó local liberado sem sair da contagem")
            continue
        if node.is_queued_for_deletion():
            queued += 1
            continue
        var item: Array = _local[id]
        if item[1] and node.is_visible_in_tree():
            visible[item[0]] += 1
        var actor: String = item[2]
        if actor != "":
            present[actor] += 1
            ticking[actor] += int(node.is_processing() or node.is_physics_processing())
            actor_phases[actor] = str(node.phase)
    for actor: String in present:
        if present[actor] > 1 or (actor in absent_actors and present[actor] > 0):
            _failed(label + ": ator persistente/duplicado " + actor)
    var grove = _game.root_grotto
    var brota = _game.dona_brota_encounter
    var registered: Node = _game.mobs.encounter_actor if is_instance_valid(_game.mobs) else null
    if is_instance_valid(registered) and not registered.is_queued_for_deletion():
        var registered_kind := _actor_kind(registered)
        if registered_kind in absent_actors:
            _failed(label + ": ator ainda registrado no MobManager: " + registered_kind)
    var effects := {
        "warning": is_instance_valid(brota) and _visible(brota.warning),
        "eruption": is_instance_valid(brota) and _visible(brota.eruption)
    }
    if present.dona_brota == 0 and (effects.warning or effects.eruption):
        _failed(label + ": efeito ativo sem Dona Brota")
    # O controlador preserva o tema planejado fora do interior. Só .views
    # indica decoração realmente montada, e exclui nós liberados no quadro.
    if is_instance_valid(grove) and visible.grotto != grove.views.size():
        _failed(label + ": malha de decoração fora dos lotes ativos")
    var check := {
        "session": _session,
        "mode": DisplayServer.get_name(),
        "label": label,
        "interval_from": _previous,
        "wall_ms_since_attach": (Time.get_ticks_usec() - _started_at) / 1000.0,
        "warmup": not _game.started or _world.startup_loading,
        "local": _sizes(_counts),
        "peak_local": _sizes(_peaks),
        "peak_total": _size(_total_peak),
        "local_queued_for_deletion": queued,
        "visible_mesh_nodes": visible,
        "actors_present": present,
        "actors_ticking": ticking,
        "actor_phases": actor_phases,
        "phase_events": _phases.duplicate(),
        "effects_visible_now": effects,
        "grotto_theme": str(grove.theme) if is_instance_valid(grove) and not grove.views.is_empty() else "",
        "mine_barrier_cells": _world.mine_barriers.size(),
        "chunks": _chunk_stats(),
        "horizon_sample": _horizon(),
    }
    _captures += 1
    print("P5_METRIC " + JSON.stringify(check))
    _previous = label
    _reset_window()
    return check


func finish() -> Dictionary:
    var result := {"sessions": _session, "captures": _captures, "violations": violations.duplicate()}
    print("P5_METRIC_SUMMARY " + JSON.stringify(result))
    detach()
    return result


func detach() -> void:
    if is_instance_valid(_tree):
        if _tree.node_added.is_connected(_on_added):
            _tree.node_added.disconnect(_on_added)
        if _tree.node_removed.is_connected(_on_removed):
            _tree.node_removed.disconnect(_on_removed)
    if is_instance_valid(_world) and _world.simulation_activated.is_connected(_on_activate):
        _world.simulation_activated.disconnect(_on_activate)
        _world.simulation_deactivated.disconnect(_on_deactivate)
    for id: int in _local:
        var item: Array = _local[id]
        if item[2] == "":
            continue
        var actor := instance_from_id(id) as Node
        if is_instance_valid(actor):
            var report := _on_phase.bind(item[2])
            if actor.phase_changed.is_connected(report):
                actor.phase_changed.disconnect(report)
    _game = null
    _world = null
    _tree = null
    _scopes.clear()
    _active.clear()
    _local.clear()


func _index(node: Node) -> void:
    _on_added(node)
    for child: Node in node.get_children():
        _index(child)


func _on_added(node: Node) -> void:
    var scope: String = ""
    var parent := node.get_parent()
    while parent != null and parent != _game:
        if parent in _scopes:
            scope = _scopes[parent]
            break
        parent = parent.get_parent()
    if scope == "":
        return
    var id := node.get_instance_id()
    if id in _local:
        return
    var mesh := node is MeshInstance3D or node is MultiMeshInstance3D
    var actor := _actor_kind(node)
    _local[id] = [scope, mesh, actor]
    _adjust(scope, Vector3i(1, int(mesh), int(actor != "")))
    if actor != "":
        node.phase_changed.connect(_on_phase.bind(actor))


func _on_removed(node: Node) -> void:
    var id := node.get_instance_id()
    if id not in _local:
        return
    var item: Array = _local[id]
    _local.erase(id)
    if item[2] != "":
        var report := _on_phase.bind(item[2])
        if node.phase_changed.is_connected(report):
            node.phase_changed.disconnect(report)
    _adjust(item[0], -Vector3i(1, int(item[1]), int(item[2] != "")))


func _actor_kind(node: Node) -> String:
    var script: Script = node.get_script()
    if script == null:
        return ""
    match script.resource_path:
        "res://scripts/entities/brocaco.gd":
            return "brocaco"
        "res://scripts/entities/dona_brota.gd":
            return "dona_brota"
    return ""


func _adjust(scope: String, delta: Vector3i) -> void:
    var now: Vector3i = _counts[scope] + delta
    _counts[scope] = now
    _peaks[scope] = now.max(_peaks.get(scope, Vector3i.ZERO))
    _total += delta
    _total_peak = _total.max(_total_peak)


func _on_phase(phase: StringName, actor: String) -> void:
    var key := actor + "." + str(phase)
    _phases[key] = int(_phases.get(key, 0)) + 1


func _on_activate(key: Vector2i) -> void:
    _active[key] = true
    _activations += 1
    _active_peak = maxi(_active_peak, _active.size())


func _on_deactivate(key: Vector2i) -> void:
    _active.erase(key)
    _deactivations += 1


func _reset_window() -> void:
    _phases.clear()
    _peaks = _counts.duplicate()
    _total_peak = _total
    _active_peak = _active.size()
    _activations = 0
    _deactivations = 0


func _chunk_stats() -> Dictionary:
    var inspected := 0
    for chunk in _world.chunks.values():
        inspected += int(chunk.simulating)
    return {
        "resident_records": _world.chunks.size(),
        "ready_counter": _world._ready_count,
        "meshed_counter": _world._meshed_count,
        "live_simulation": inspected,
        "peak_live_simulation_events": _active_peak,
        "activations_in_interval": _activations,
        "deactivations_in_interval": _deactivations,
        "generation_queue": _world._pending_gen.size(),
        "mesh_queue": _world._mesh_queue.size(),
        "worker_tasks": _world._task_ids.size(),
    }


func _horizon() -> Dictionary:
    var layer = _game.distant_surface
    if not is_instance_valid(layer):
        return {}
    return {
        "cache_mib": layer.cache_mb(),
        "entries": layer._cache.size(),
        "displayed_pages": layer.draw_count(),
        "requested_pages": layer._wanted.size(),
        "hits_total": layer.cache_hits,
        "settled": layer._settled and layer._jobs.is_empty(),
    }


func _sizes(values: Dictionary) -> Dictionary:
    var result := {}
    for scope: String in SCOPES:
        result[scope] = _size(values.get(scope, Vector3i.ZERO))
    return result


func _size(tally: Vector3i) -> Dictionary:
    return {"nodes": tally.x, "mesh_nodes": tally.y, "actors": tally.z}


func _visible(node: Node3D) -> bool:
    return is_instance_valid(node) and not node.is_queued_for_deletion() and node.is_visible_in_tree()


func _failed(reason: String) -> void:
    violations.append(reason)
    push_error("P5_METRIC: " + reason)
