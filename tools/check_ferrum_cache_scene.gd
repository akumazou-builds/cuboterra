extends "res://tools/check_ferrum_cue_scene.gd"
## Godot 4.7.2, Sobrevivência/Pacífico, seed1557406479 e kit de ferro.
## Depende só de controles normais após o spawn no corredor. Não mede GPU.
const SECOND_NEAR := Vector3(-190.5, 9.02, 574.10)


func capture_cache_alert() -> Dictionary:
    var cue := plate_mesh()
    return {
        "pattern": alerts.back(),
        "run": alerts.size(),
        "mesh": cue.mesh.get_instance_id(),
        "node": cue.get_instance_id(),
        "material": cue.material_override.get_instance_id(),
        "transform": cue.global_transform,
        "arrays_hash": hash(cue.mesh.surface_get_arrays(0)),
    }


func stand_near(at: Vector3) -> bool:
    return (await visit(at, 0.12, 120) and planar(game.player.global_position, at) < 0.17
        and game.player.body.on_floor and not game.player.in_water and not game.player.flying)


func check_cache_order(actor: Node3D, first_near: Vector3) -> Dictionary:
    if not result(not alerts.is_empty() and warning_visible() and plate_mesh().mesh != null,
            "aviso nativo mostrou três placas e a malha válida"):
        return {}
    var sample := capture_cache_alert()
    var pattern: Dictionary = sample.pattern
    if not result(pattern.points.size() == 3 and pattern.points[0].is_equal_approx(first_near),
            "ordem começa na placa mais próxima dos pés, em %s" % str(first_near)):
        return {}
    var original_pos: Vector3 = pattern.pos
    if not result(planar(original_pos, pattern.points[0]) < planar(original_pos, pattern.points[1])
            and planar(original_pos, pattern.points[0]) < planar(original_pos, pattern.points[2]),
            "posição real no primeiro frame explica a ordenação, sem forçar o padrão"):
        return {}
    print("FERRUM CACHE aviso=", sample.run, " mesh_id=", sample.mesh, " pés=", original_pos,
        " placas=", pattern.points)
    if planar(original_pos, pattern.points[0]) <= float(pattern.radius):
        if not result(await visit(DODGE, 0.16, 90)
                and marked_distance(game.player.global_position, pattern) > float(pattern.radius) + 0.15
                and pattern_events(sample.run).is_empty(), "esquiva a pé sai dos três círculos antes do primeiro impacto"):
            return {}
    if not result(await wait_open_guard(actor), "guarda abre depois do terceiro impacto"):
        return {}
    var events := pattern_events(sample.run)
    var visual: Dictionary = measurements[sample.run - 1]
    for impact: Dictionary in events:
        if not result(marked_distance(impact.pos, pattern) > float(pattern.radius),
                "pé permanece fora da área de dano na placa %s" % (int(impact.index) + 1)):
            return {}
    if not result(correct_sequence(events, pattern) and visual.params == [0, 1, 2, -1]
            and visual.spent == [0, 1, 3, 7] and player_hurt_events == int(pattern.hurt)
            and not warning_visible() and shader_current() == -1 and shader_spent() == 0,
            "posições, cronômetro e destaque 1→2→3 permanecem corretos; sem dano nem sobra visual"):
        return {}
    return sample


func next_cache_order(actor: Node3D, at: Vector3, plate: Vector3) -> Dictionary:
    var previous := alerts.size()
    if not result(await stand_near(at), "mudança de posição durante guarda aberta usa só os controles"):
        return {}
    if not result(await wait_alert_after(previous) and alerts.size() == previous + 1,
            "apenas um aviso novo, sem reproduzir o anterior"):
        return {}
    return await check_cache_order(actor, plate)


func check_cache_scene() -> bool:
    if not result(await new_reward_world(false), "mundo descartável Sobrevivência/Pacífico inicializa na passagem"):
        return false
    encounter = game.get("ferrum_encounter")
    game.player.teleported.connect(on_ferrum_teleport)
    game.player.hurt.connect(observe_ferrum_cue_hurt)
    physics_frame.connect(on_plate_tick)
    if not result(await walk_ferrum(Rust.RUST_ROUTE, 1) and await wait_ferrum()
            and active_boss() == null and is_instance_valid(encounter.pedestal),
            "chega à Galeria natural: altar opcional e nenhum chefe ativo"):
        return false
    await ticks(26)
    var original_terrain := arena_terrain()
    kit_full()
    if not result(await walk_ferrum(TO_ALTAR_APPROACH) and await walk_ferrum([INSIDE_EDGE, FIRST_PLATE]),
            "pisa na primeira placa pelo corredor e pela soleira natural"):
        return false
    prior_lights = fixed_scene_lights()
    encounter.child_entered_tree.connect(track_ferrum_on_entry)
    await use_at(encounter.pedestal.global_position + Vector3.UP * 0.26)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and count_ferrum() == 1 and active_boss() == actor
            and is_equal_approx(actor.hp, 48.0), "clique real invoca um único Ferrúm com 48 HP"):
        return false
    if not result(not alerts.is_empty() or await wait_alert_after(0), "alerta real após invocação"):
        return false
    var a := await check_cache_order(actor, feet(FIRST_PLATE) - Vector3.UP * 0.02)
    if a.is_empty():
        return false
    var b := await next_cache_order(actor, SECOND_NEAR, a.pattern.points[1])
    if b.is_empty():
        return false
    var again := await next_cache_order(actor, feet(FIRST_PLATE), a.pattern.points[0])
    if again.is_empty():
        return false
    var cyc: PackedVector3Array = PackedVector3Array([a.pattern.points[1], a.pattern.points[2], a.pattern.points[0]])
    if not result(b.pattern.points == cyc and a.pattern.points == again.pattern.points
            and a.mesh != b.mesh and a.mesh == again.mesh and a.mesh != 0
            and a.arrays_hash == again.arrays_hash and a.arrays_hash != b.arrays_hash
            and a.node == b.node and a.node == again.node
            and a.material == b.material and a.material == again.material
            and a.transform.is_equal_approx(again.transform),
            "A→B→A: ordem cíclica volta à mesma ArrayMesh (mesmo ID, geometria e transform), sem duplicar nó/material"):
        return false
    if not await pause_reenter(actor):
        return false
    # Reentrar pode iniciar o aviso no mesmo frame da soleira. Observe
    # o ciclo real e o estado zerado; não invoque diretamente set_pattern.
    var before := int(again.run) + 1
    if not result(alerts.size() > before or await wait_alert_after(before), "retorno reinicia aviso de combate real"):
        return false
    var clean: Dictionary = measurements.back()
    if not result(clean.params == [0] and clean.spent == [0] and clean.frames.is_empty()
            and warning_visible(), "primeiro aviso depois da suspensão começa na placa 1 sem brilhos/pulsos antigos"):
        return false
    return result(teleports == 0 and not game.stats.dead and not FerrumProgress.is_defeated(game.meta, FERRUM_REGION)
            and cue_shapes_ok and seq_shader_ok and number_tags_ok and feedback_ok and core_untouched
            and fade_ok and finished_flashes >= 9 and timing_tail_count == 3 and cue_hides_ok
            and unchanged_scene_light and arena_terrain() == original_terrain,
        "três sequências completas sem teleporte; raio, tempo, piso e luz inalterados")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    result(await check_cache_scene(), "cenário de reuso A→B→A e de suspensão concluído sem retornar cedo")
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Cache de Ferrúm na cena: ", failures, " falhas; ", alerts.size(), " avisos, ", impacts.size(), " impactos")
    quit(int(failures != 0))
