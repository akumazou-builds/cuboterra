extends SceneTree
## CPU headless. Reproduz uma sequência fixa em uma única instância.
## Não mede GPU, visual percebido, tempo de quadro ou FPS no Windows.
const Visual = preload("res://scripts/entities/brocaco_visual.gd")
const DT := 1.0 / 60.0
const RUNS := 125
const WARMUP := 15
const MOTION := [&"idle", &"windup", &"charge", &"stunned", &"recover"]
const LENGTHS := [12, 54, 78, 144, 57]
var created_nodes := 0
var visual: Node3D


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    visual = Visual.new()
    root.add_child(visual)
    var start := _mesh_snapshot()
    if start.is_empty():
        push_error("modelo não criou MeshInstance3D")
        quit(1)
        return
    node_added.connect(_watch)
    var samples: Array[int] = []
    var phase_samples: Array[Array] = [[], [], [], [], []]
    var trace_steps := 0
    for cycle in RUNS + WARMUP:
        var loop_time := Time.get_ticks_usec()
        for phase_idx in MOTION.size():
            var count: int = LENGTHS[phase_idx]
            var first := Time.get_ticks_usec()
            for frame in count:
                visual.set_pose(DT, 1.0 if phase_idx == 2 else 0.0, MOTION[phase_idx], float(frame) / (count - 1))
            if cycle >= WARMUP:
                phase_samples[phase_idx].append(Time.get_ticks_usec() - first)
        if cycle >= WARMUP:
            samples.append(Time.get_ticks_usec() - loop_time)
            trace_steps += 1
    var alive := _mesh_snapshot()
    var processed_live := visual.is_processing() or visual.is_physics_processing()
    visual.set_pose(0.0, 0.0, &"dead", 1.0)
    await create_timer(0.85).timeout
    var retired := _mesh_snapshot()
    var processed_dead := visual.is_processing() or visual.is_physics_processing()
    var settled := _transforms()
    await create_timer(0.25).timeout
    var still := settled == _transforms()
    if start != alive or start != retired or created_nodes != 0 or processed_dead or not still:
        push_error("animacao reenviou recursos/criou nós ou deixou processamento ativo na derrota")
        quit(1)
        return
    print("BROCACO_POSE cycles=", trace_steps, " steps=", _step_count(),
        " meshes=", start.size(), " distinct_meshes=", _distinct_meshes(start),
        " new_nodes=", created_nodes, " self_processing_live=", processed_live,
        " self_processing_dead=", processed_dead, " settled_dead=", still)
    _print_sample("all", samples, _step_count())
    for phase_idx in MOTION.size():
        _print_sample(str(MOTION[phase_idx]), phase_samples[phase_idx], LENGTHS[phase_idx])
    quit()


func _step_count() -> int:
    var count := 0
    for frames: int in LENGTHS:
        count += frames
    return count


func _mesh_snapshot() -> Dictionary:
    var instances := {}
    for m: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
        instances[m.get_instance_id()] = m.mesh.get_instance_id()
    return instances


func _transforms() -> Dictionary:
    var poses := {}
    for node: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
        poses[node.get_instance_id()] = node.global_transform
    return poses


func _distinct_meshes(snapshot: Dictionary) -> int:
    var unique := {}
    for mesh: int in snapshot.values():
        unique[mesh] = true
    return unique.size()


func _watch(node: Node) -> void:
    if visual.is_ancestor_of(node):
        created_nodes += 1


func _print_sample(label: String, samples: Array, steps: int) -> void:
    samples.sort()
    var n := samples.size()
    print("BROCACO_POSE_PHASE phase=", label, " steps=", steps,
        " median_us=", samples[n >> 1], " p95_us=", samples[ceili(n * 0.95) - 1],
        " max_us=", samples[-1])
