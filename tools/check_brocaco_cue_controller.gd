extends "res://tools/check_brocaco_core.gd"
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/check_brocaco_cue_controller.gd
## -- --baseline testa o visual anterior e imprime assinatura mecânica A/B.
## Ator e visual reais, terreno local da fixture, sem save.
const FRAME := 1.0 / 60.0
const BUCKETS := 12


class CountedTerrain extends Terrain:
    var reads := 0

    func collision_height(x: int, y: int, z: int, front_z: float, front_x: float, width: float) -> float:
        reads += 1
        return super.collision_height(x, y, z, front_z, front_x, width)

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        return super.get_block(x, y, z)

    func raycast(from: Vector3, dir: Vector3, distance: float, combat: bool) -> Dictionary:
        reads += 1
        return super.raycast(from, dir, distance, combat)


func _actor_at(point: Vector3, target: Player) -> Node3D:
    var actor := Boss.new()
    root.add_child(actor)
    actor.global_position = point
    actor.configure(terrain, AABB(point - Vector3(5.0, 0.1, 5.0), Vector3(10, 5, 10)), target, Visual.new())
    actor.set_physics_process(false)
    return actor


func _visual_meshes(model: Node3D) -> Dictionary:
    var ids := {}
    for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        ids[mesh.get_instance_id()] = mesh.mesh.get_instance_id()
    return ids


func _node_state(view: MeshInstance3D) -> Array:
    var mat := view.material_override as ShaderMaterial
    return [int(mat.get_shader_parameter("cue_mode")), float(mat.get_shader_parameter("cue_fill"))] if mat != null else [0, 0.0]


func _bucket_phase(actor: Node3D) -> Array:
    var tag: int = {&"windup": 1, &"charge": 2, &"stunned": 3}.get(actor.phase, 0)
    var progress: float = clampf(1.0 - actor._phase_time / actor._phase_duration, 0.0, 1.0) if actor._phase_duration > 0.0 else 0.0
    return [tag, floorf(progress * BUCKETS) / BUCKETS if tag == 1 else 0.0]


func _drill_trace(actor: Node3D) -> Array:
    var model: Node3D = actor._visual
    var drill := model.get_node("Carapace/Visor/Borer") as Node3D
    var results := []
    for d in range(-4, 5):
        var x := float(d) * 0.18
        var from := drill.to_global(Vector3(x, 0.0, -1.40))
        var end := drill.to_global(Vector3(x, 0.0, -0.46))
        var direction := from.direction_to(end)
        results.append([model.drill_hit_distance(from, end), actor.raycast_distance(from, direction, from.distance_to(end))])
    var back := drill.to_global(Vector3(0.0, 0.0, -1.40))
    var on := drill.to_global(Vector3(0.0, 0.0, -0.55))
    results.append(model.drill_hit_distance(on, back))
    return results


func _add_sample(trace: Array, actor: Node3D, label: String) -> void:
    var p := actor.global_position
    trace.append([label, String(actor.phase), actor.hp, p.x, p.y, p.z, actor._phase_time, _drill_trace(actor)])


func _drive(actor: Node3D, phase: StringName, limit: int = 240) -> bool:
    for _i in limit:
        if actor.phase == phase:
            return true
        actor._physics_process(FRAME)
    return actor.phase == phase


func _frames(count: int) -> void:
    for _i in count:
        await physics_frame


func _active_tween_count() -> int:
    var count := 0
    for tween: Tween in get_processed_tweens():
        count += int(tween.is_valid())
    return count


func _run() -> void:
    var baseline := "--baseline" in OS.get_cmdline_user_args()
    audio = root.get_node("Sfx")
    audio.stop_playback()
    terrain = CountedTerrain.new()
    player = Player.new()
    var neighbor := Player.new()
    for node: Node in [terrain, player, neighbor]:
        root.add_child(node)
    player.position = Vector3(3, 0, 0)
    neighbor.position = Vector3(27, 0, 0)
    var a := _actor_at(Vector3.ZERO, player)
    var b := _actor_at(Vector3(24, 0, 0), neighbor)
    var view_a: MeshInstance3D = a._visual._lamp
    var view_b: MeshInstance3D = b._visual._lamp
    var part_ids := _visual_meshes(a._visual)
    var paint_a := view_a.material_override as ShaderMaterial
    var paint_b := view_b.material_override as ShaderMaterial
    var b_quiet := _node_state(view_b)
    var trace := []
    var phase_order: Array[String] = []
    a.phase_changed.connect(func(phase: StringName) -> void: phase_order.append(String(phase)))
    a.defeated.connect(func() -> void: deaths += 1)
    check("mesmas oito malhas, sem process próprio, tinta só do visor por instância",
        part_ids.size() == 8 and part_ids.size() == _visual_meshes(b._visual).size()
        and view_a.mesh == view_b.mesh and not a._visual.is_processing() and not a._visual.is_physics_processing()
        and a._visual.find_children("*", "Light3D", true, false).is_empty()
        and (baseline or (paint_a != null and paint_b != null and paint_a != paint_b and paint_a.shader == paint_b.shader)))
    if failures:
        quit(1)
        return

    var drill := a._visual.get_node("Carapace/Visor/Borer") as Node3D
    var tip_ray := drill.to_global(Vector3(0.0, 0.0, -1.40))
    var tip_end := drill.to_global(Vector3(0.0, 0.0, -0.46))
    var direction := tip_ray.direction_to(tip_end)
    var tip_distance: float = a._visual.drill_hit_distance(tip_ray, tip_end)
    check("mira curta da broca detecta eixo, rejeita cobertura à frente e deslocamento lateral",
        tip_distance > 0.35 and tip_distance < 0.75
        and is_equal_approx(a.raycast_distance(tip_ray, direction, tip_ray.distance_to(tip_end)), tip_distance)
        and a.raycast_distance(tip_ray, direction, tip_distance - 0.04) < 0.0
        and a._visual.drill_hit_distance(tip_ray + Vector3.RIGHT, tip_end + Vector3.RIGHT) < 0.0)
    _add_sample(trace, a, "idle")
    a.hurt(8, player.position)
    _drive(a, &"windup")
    var clean_tweens := _active_tween_count()
    var buckets := {}
    var prefix_ok := true
    for _i in 21:
        var ink := _node_state(view_a)
        var expected := _bucket_phase(a)
        buckets[ink[1]] = true
        prefix_ok = prefix_ok and (baseline or (ink[0] == expected[0] and is_equal_approx(ink[1], expected[1])))
        a._physics_process(FRAME)
    _add_sample(trace, a, "windup")
    check("o visor segue buckets limitados da preparação real e não altera a tinta do outro ator",
        a.phase == &"windup" and prefix_ok and (baseline or buckets.size() >= 4)
        and _node_state(view_b) == b_quiet and _active_tween_count() == clean_tweens)

    var freeze := _node_state(view_a)
    var left: float = a._phase_time
    var reads: int = terrain.reads
    a.set_physics_process(true)
    paused = true
    await _frames(11)
    check("pausa congela fase, visor e consultas",
        a.phase == &"windup" and a._phase_time == left and _node_state(view_a) == freeze and terrain.reads == reads)
    paused = false
    await _frames(5)
    a.set_physics_process(false)
    check("retomar avança a mesma preparação sem realocar material",
        a.phase == &"windup" and a._phase_time < left and (baseline or _node_state(view_a)[1] > freeze[1])
        and view_a.material_override == paint_a and _node_state(view_b) == b_quiet)

    player.position = Vector3(5.25, 0, 0)
    var before_outside: int = terrain.reads
    for _i in 18:
        a._physics_process(FRAME)
    var outside_ink := _node_state(view_a)
    var outside_pose := drill.global_transform
    for _i in 18:
        a._physics_process(FRAME)
    check("fora do duelo, assentamento termina e não mantém visor ou leituras atualizando",
        a.phase == &"idle" and (baseline or outside_ink == [0, 0.0])
        and outside_ink == _node_state(view_a) and outside_pose == drill.global_transform
        and terrain.reads == before_outside and view_a.visible)

    player.position = Vector3(3, 0, 0)
    _drive(a, &"windup")
    for _i in 18:
        a._physics_process(FRAME)
    var hp: float = a.hp
    a.set_active(false)
    var frozen_ink := _node_state(view_a)
    var frozen_reads: int = terrain.reads
    await _frames(15)
    check("suspensão explícita preserva vida, solta contato e neutraliza visor; sem trabalho oculto",
        a.hp == hp and hp == Boss.MAX_HP - 2.0 and not a.is_physics_processing()
        and not terrain.contacts.locations.has(a.body) and a.phase == &"idle"
        and terrain.reads == frozen_reads and _node_state(view_a) == frozen_ink
        and (baseline or frozen_ink == [0, 0.0]) and _node_state(view_b) == b_quiet)
    a.set_active(true)
    a.set_physics_process(false)
    check("reativar mantém a mesma vida, malhas, tinta e contato restaurado",
        a.hp == hp and terrain.contacts.locations.has(a.body) and view_a.material_override == paint_a
        and _visual_meshes(a._visual) == part_ids and a.phase == &"idle")

    var charge_ok := _drive(a, &"charge")
    _add_sample(trace, a, "charge")
    var charge_ink := _node_state(view_a)
    var caught := _drive(a, &"recover")
    _add_sample(trace, a, "recover")
    check("investida real exibe estado distinto, aplica um acerto e recuperação volta ao visor neutro",
        charge_ok and caught and player.count == 1 and player.damage == Boss.CHARGE_DAMAGE
        and (baseline or (charge_ink == [2, 0.0] and _node_state(view_a) == [0, 0.0]))
        and _node_state(view_b) == b_quiet)

    player.position = Vector3(2.5, 0, 0)
    _drive(a, &"windup")
    # Fecha o caminho depois que a direção já travou; alvo sai da faixa.
    player.position = Vector3(3, 0, -3)
    terrain.wall_x = 3
    var stun_ok := _drive(a, &"stunned")
    for _i in 12:
        a._physics_process(FRAME)
    _add_sample(trace, a, "stunned")
    var stun_ink := _node_state(view_a)
    var mesh_preserved := _visual_meshes(a._visual) == part_ids
    check("o obstáculo conserva contato e atordoamento reais e atualiza só o visor existente",
        stun_ok and a.phase == &"stunned" and a.position.x <= 3.0 - Boss.BODY_RADIUS + 0.002
        and player.count == 1 and mesh_preserved and _node_state(view_b) == b_quiet
        and (baseline or stun_ink == [3, 0.0]))

    var deaths_before := _active_tween_count()
    a.hurt(10000.0, player.position)
    a.hurt(10000.0, player.position)
    var collapse_tweens := _active_tween_count()
    var quiet_after := _node_state(view_a)
    check("morte desliga combate e mira imediatamente, com apenas o Tween de queda preexistente",
        a.hp == 0.0 and deaths == 1 and a.phase == &"dead" and not a.is_physics_processing()
        and not terrain.contacts.locations.has(a.body) and a.raycast_distance(tip_ray, direction, 2.0) < 0.0
        and collapse_tweens == deaths_before + 1 and quiet_after == stun_ink)
    await _frames(16)
    var collapse_pose := view_a.global_transform
    paused = true
    await _frames(15)
    _drive(b, &"idle")
    check("a queda pausa com visor imóvel e outro ator independente",
        view_a.global_transform.is_equal_approx(collapse_pose) and _node_state(view_a) == quiet_after
        and _node_state(view_b) == b_quiet)
    paused = false
    await _frames(41)
    check("após a queda o visor fica oculto e o estado morto não é reativado",
        not view_a.visible and a._visual._death_finished and not a.is_physics_processing()
        and not a._visual.is_processing() and _active_tween_count() == clean_tweens
        and _visual_meshes(a._visual) == part_ids and view_b.visible and _node_state(view_b) == b_quiet)
    _drive(b, &"windup")
    check("acordar o segundo ator não altera o visor do primeiro já morto",
        (baseline or _node_state(view_b)[0] == 1) and _node_state(view_a) == quiet_after and not view_a.visible)

    trace.append([phase_order, player.count, player.damage, a.hp, deaths, collapse_tweens - deaths_before])
    print("BROCACO_CUE_MECHANICAL_SHA256 ", JSON.stringify(trace).sha256_text())
    var old_paint: WeakRef = weakref(paint_a) if paint_a != null else null
    paint_a = null
    a.queue_free()
    await process_frame
    await process_frame
    check("remover o vencido libera tinta local sem tirar a malha ou o material do outro ator",
        not is_instance_valid(a) and (baseline or (old_paint != null and old_paint.get_ref() == null
            and view_b.material_override == paint_b and _node_state(view_b)[0] == 1)))
    b.queue_free()
    await process_frame
    audio.stop_playback()
    await _frames(10)
    print("BROCACO_CUE_CONTROLLER baseline=", baseline, " pass=", pass_count, " failures=", failures)
    quit(int(failures != 0))
