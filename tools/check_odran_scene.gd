extends "res://tools/check_odran_ritual_scene.gd"
## Jogamos somente o rito e o confronto de Odran. As seis coletas anteriores
## e o kit de ferro foram pré-semeados na preparação do mundo descartável.
const OdranProgress = preload("res://scripts/core/odran_progress.gd")
const PalaceInventory = preload("res://scripts/player/inventory.gd")
const TO_PALACE_ALTAR: Array[Vector3i] = [
    Vector3i(41,15,203), Vector3i(42,15,203), Vector3i(43,15,203), Vector3i(43,15,202),
    Vector3i(44,15,202), Vector3i(45,15,202),
    Vector3i(46,15,202), Vector3i(47,15,202), Vector3i(48,15,202), Vector3i(49,15,202),
    Vector3i(50,15,202), Vector3i(50,15,201), Vector3i(51,15,201), Vector3i(52,15,201),
]
const TO_TEST_RING: Array[Vector3i] = [
    Vector3i(52,15,203), Vector3i(53,15,203), Vector3i(54,15,203),
]
const HIT_CONTROL := Vector3i(54,15,203)
const WEST_GAP := Vector3i(52,15,201)
const ENDING_STRIKE := Vector3i(51,15,201)

var odran: Node3D
var confrontation_complete := false
var fixed_trophy_counts := PackedInt32Array()
var block_restore_sample := {}
var arc_reuse := true
var arc_view_id := 0
var deflections := 0
var ring_steps := 0
var ring_valid := true
var phase_changes_seen := {}
var warn_samples: Array[Dictionary] = []
var hurt_tickets: Array[int] = []
var last_radius := 0.0
var last_progress := -1.0
var furthest_ring := 0.0
var dodge_ticket := 0
var dodged_at_front := false
var contact_registered := false
var last_inner_radius := 0.0
var crossed_threshold_locked := false


func create_palace_world() -> bool:
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world("Odran confronto QA", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var spawn := feet(GARDEN_ROUTE.front())
    var bag := PalaceInventory.new()
    if bag.add_item(Ids.SWORD_IRON, 1) != 0:
        return false
    for id in SEALS:
        if bag.add_item(id, 1) != 0:
            return false
    if bag.add_item(Ids.COBBLE, 17) != 0:
        return false
    for i in Ids.ARMOR_PIECES:
        bag.slots[bag.ARMOR_START + i] = Stack.new(Ids.ARMOR_FIRST + Ids.ARMOR_PIECES + i, 1)
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false, "inventory": bag.serialize()}
    write_trophy_fixture(meta)
    return saves.save_meta(world_id, meta) and await open_scene()


func connect_palace_scene() -> void:
    attach_ritual()
    odran = game.get("odran_encounter")
    game.player.hurt.connect(note_odran_hurt)


func note_odran_hurt() -> void:
    on_player_hurt()
    hurt_tickets.append(warn_samples.size())
    var actor := palace_actor()
    if is_instance_valid(actor) and actor.phase == &"ring" and not warn_samples.is_empty():
        var warning_data: Dictionary = warn_samples.back()
        var at: Vector3 = game.player.global_position
        var radius := radial_distance(at, warning_data.origin)
        var gap := safe_opening(at, warning_data)
        contact_registered = contact_registered or (not gap and radius >= last_inner_radius - 0.12
            and radius <= last_radius + 0.06)


func palace_trophy_counts(bag: RefCounted) -> PackedInt32Array:
    var counts := PackedInt32Array()
    for id in SEALS:
        counts.append(bag.count_of(id))
    counts.append(bag.count_of(Ids.COBBLE))
    return counts


func palace_disk_counts() -> PackedInt32Array:
    var bag := PalaceInventory.new()
    bag.deserialize(bag_on_disk(disk_meta()))
    return palace_trophy_counts(bag)


func walk_palace(cells: Array[Vector3i]) -> bool:
    if cells.is_empty():
        return false
    for cell: Vector3i in cells:
        if not await visit(feet(cell), 0.25, 240):
            print("ODRAN percurso leste travou em ", game.player.global_position, " rumo a ", cell)
            return false
        if absf(game.player.global_position.y - float(cell.y)) > 1.30:
            print("ODRAN piso inesperado ", game.player.global_position, " rumo a ", cell)
            return false
    await ticks(14)
    return game.player.global_position.distance_to(feet(cells.back())) < 0.48 and game.player.body.on_floor         and not game.player.in_water and not game.player.flying and not game.stats.dead


func palace_actor() -> Node3D:
    var actor: Node3D = odran.boss
    return actor if is_instance_valid(actor) and not actor.is_queued_for_deletion() else null


func palace_marker() -> Node3D:
    var node: Node3D = odran.pedestal
    return node if is_instance_valid(node) and not node.is_queued_for_deletion() else null


func palace_restored() -> bool:
    var piece: Node3D = odran.restoration
    return is_instance_valid(piece) and not piece.is_queued_for_deletion() and piece.is_visible_in_tree()


func count_palace_actors() -> int:
    var total := 0
    for child: Node in odran.get_children():
        if child.has_signal("deflected") and child.has_signal("defeated") and not child.is_queued_for_deletion():
            total += 1
    return total


func palace_empty() -> bool:
    return palace_actor() == null and count_palace_actors() == 0 and not is_instance_valid(game.mobs.encounter_actor)


func palace_warning_visible() -> bool:
    var w: Node3D = odran.warning
    return is_instance_valid(w) and w.is_visible_in_tree()


func wait_palace_pedestal() -> bool:
    for i in 350:
        if garden_reached() and palace_marker() != null and not odran.arena.is_empty():
            return true
        await physics_frame
    print("ODRAN sem altar leste: ", game.player.global_position, " decoração=", game.root_grotto.theme, " arena=", odran.arena)
    return false


func sample_palace_box(box: AABB) -> void:
    var start := Vector3(floorf(box.position.x), floorf(box.position.y), floorf(box.position.z))
    var end := Vector3(ceilf(box.end.x), ceilf(box.end.y), ceilf(box.end.z))
    terrain_box = AABB(start, end - start)
    block_restore_sample = sample_terrain_and_light()


func palace_mesh_data(node: MeshInstance3D) -> Array:
    var data: Array = [node.transform, node.mesh.get_aabb()]
    for index in node.mesh.get_surface_count():
        var arrays := node.mesh.surface_get_arrays(index)
        data.append([arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL],
            arrays[Mesh.ARRAY_COLOR], arrays[Mesh.ARRAY_INDEX]])
    return data


func marker_mesh_parts() -> Dictionary:
    var restored: Node3D = odran.restoration
    var parts := {}
    for child: Node in restored.find_children("*", "MeshInstance3D", true, false):
        if child.mesh != null and child.mesh.get_surface_count() > 0:
            parts[String(restored.get_path_to(child))] = palace_mesh_data(child)
    if restored is MeshInstance3D and restored.mesh != null:
        parts["."] = palace_mesh_data(restored)
    return parts


func palace_copies() -> int:
    var total := 0
    for child: Node in odran.get_children():
        if String(child.name).begins_with("PalacioRestaurado") and not child.is_queued_for_deletion():
            total += 1
    return total

func wait_palace_restored() -> bool:
    for i in 280:
        if garden_reached() and palace_restored() and palace_marker() == null and palace_empty():
            return palace_copies() == 1
        await physics_frame
    print("ODRAN sem portal restaurado em ", game.player.global_position, " estado=", OdranProgress.victory_region(game.meta))
    return false


func already_started() -> bool:
    return RitualProgress.is_armed(game.meta, GARDEN_REGION)


func opening_without_spend() -> bool:
    var bag: Array = game.inventory.serialize()
    var focus := marker_node().global_position + Vector3.UP * 0.25
    if not result(RitualProgress.mask(game.meta) == 63 and not already_started() and not palace_restored()
            and palace_marker() == null and palace_empty() and in_reach(focus),
            "seis registros pré-semeados, mas nenhum altar leste, portal restaurado ou chefe antes do rito"):
        return false
    await use_at(focus)
    await process_frame
    return result(already_started() and RitualProgress.is_armed(disk_meta(), GARDEN_REGION)
        and opening_events == [GARDEN_REGION] and game.inventory.serialize() == bag and palace_empty(),
        "RMB mirado arma o rito sem consumo, ainda sem invocar o chefe")


func radial_delta(at: Vector3, origin: Vector3) -> Vector3:
    return Vector3(at.x - origin.x, 0.0, at.z - origin.z)


func radial_distance(at: Vector3, origin: Vector3) -> float:
    return radial_delta(at, origin).length()


func safe_opening(at: Vector3, cue: Dictionary) -> bool:
    var radial := radial_delta(at, cue.origin)
    return radial.length() > 0.08 and radial.normalized().dot(cue.gap) >= cos(float(cue.angle))


func see_odran_view() -> void:
    if not palace_warning_visible():
        arc_reuse = false
        return
    var w: Node3D = odran.warning
    var id := w.get_instance_id()
    arc_reuse = arc_reuse and (arc_view_id == 0 or id == arc_view_id)
    arc_reuse = arc_reuse and w.find_children("*", "CollisionObject3D", true, false).is_empty()
    arc_view_id = id


func notice_odran(origin: Vector3, gap: Vector3, reach: float, angle: float, duration: float) -> void:
    var actor := palace_actor()
    if not is_instance_valid(actor):
        return
    var stage: int = actor.ritual_stage
    if not warn_samples.is_empty():
        var old: Dictionary = warn_samples.back()
        var other := gap.dot(old.gap)
        if stage == 1:
            ring_valid = ring_valid and int(old.stage) == 1 and other > 0.999
        else:
            ring_valid = ring_valid and stage == 2 and other < -0.999
    ring_valid = ring_valid and is_equal_approx(gap.length(), 1.0) and is_zero_approx(gap.y) and reach > 1.0
    ring_valid = ring_valid and angle > 0.0 and angle < PI * 0.5 and duration > 0.0
    warn_samples.append({"origin": origin, "gap": gap, "reach": reach, "angle": angle, "duration": duration,
        "frame": Engine.get_physics_frames(), "stage": stage, "steps": 0, "player": game.player.global_position})
    last_radius = 0.0
    last_progress = -1.0
    see_odran_view()
    print("ODRAN aviso ", warn_samples.size(), " etapa=", stage, " vão=", gap, " jogador=", game.player.global_position)


func advance_odran_ring(origin: Vector3, gap: Vector3, inner: float, outer: float, angle: float, progress: float) -> void:
    if warn_samples.is_empty():
        return
    var cue: Dictionary = warn_samples.back()
    var actor := palace_actor()
    if not is_instance_valid(actor):
        return
    if int(cue.steps) == 0:
        var delay := float(Engine.get_physics_frames() - int(cue.frame)) / Engine.physics_ticks_per_second
        ring_valid = ring_valid and absf(delay - float(cue.duration)) < 0.09
    see_odran_view()
    ring_valid = ring_valid and origin.is_equal_approx(cue.origin) and gap.is_equal_approx(cue.gap)
    ring_valid = ring_valid and is_equal_approx(angle, float(cue.angle)) and actor.ritual_stage == int(cue.stage)
    ring_valid = ring_valid and inner >= -0.001 and inner <= outer and outer <= float(cue.reach) + 0.06
    ring_valid = ring_valid and outer >= last_radius - 0.001 and progress >= last_progress - 0.001 and progress <= 1.001
    last_radius = outer
    last_inner_radius = inner
    last_progress = progress
    furthest_ring = maxf(furthest_ring, outer)
    cue.steps += 1
    ring_steps += 1
    if dodge_ticket == warn_samples.size():
        var feet_at: Vector3 = game.player.global_position
        var r := radial_distance(feet_at, origin)
        dodged_at_front = dodged_at_front or (r >= inner - 0.015 and r <= outer + 0.015
            and game.player.body.on_floor and safe_opening(feet_at, cue))


func on_deflect_odran() -> void:
    deflections += 1


func track_odran_phase(name: StringName) -> void:
    phase_changes_seen[name] = true


func attach_odran_observers(node: Node3D) -> void:
    node.telegraph.connect(notice_odran)
    node.ring_advanced.connect(advance_odran_ring)
    node.deflected.connect(on_deflect_odran)
    node.phase_changed.connect(track_odran_phase)


func on_boss_node_entered(node: Node) -> void:
    if node.has_signal("ring_advanced"):
        attach_odran_observers.call_deferred(node)


func wait_palace_phase(actor: Node3D, phase: StringName, limit := 400) -> bool:
    for i in limit:
        if not is_instance_valid(actor) or game.stats.dead:
            return false
        if actor.phase == phase:
            return true
        await physics_frame
    return false


func wait_palace_notice(after: int) -> bool:
    for i in 490:
        if warn_samples.size() > after:
            return true
        if game.stats.dead:
            return false
        await physics_frame
    return false


func strike_odran(actor: Node3D) -> bool:
    stop_motion()
    look_at_point(actor.global_position + Vector3.UP * 1.14)
    if not can_strike(actor):
        print("ODRAN corpo fora da mira nos pés ", game.player.global_position, " ator ", actor.global_position)
        return false
    await press("attack")
    return true


func control_ring_once(actor: Node3D) -> bool:
    if not result(await wait_palace_phase(actor, &"exposed") and await walk_palace(TO_TEST_RING),
            "primeira janela termina; jogador pisa na faixa circular que não é o vão"):
        return false
    var after := warn_samples.size()
    var hurt := player_hurt_events
    if not result(await wait_palace_notice(after) and not safe_opening(game.player.global_position, warn_samples.back())
            and radial_distance(game.player.global_position, warn_samples.back().origin) < float(warn_samples.back().reach),
            "controle positivo aguarda deliberadamente fora da abertura, dentro do alcance da coroa"):
        return false
    var ticket := warn_samples.size()
    if not result(await wait_palace_phase(actor, &"exposed") and player_hurt_events == hurt + 1
            and contact_registered and hurt_tickets.has(ticket),
            "ficar de fora do vão causa exatamente um impacto quando o anel chega"):
        return false
    return true


func dodge_ring_once(actor: Node3D) -> bool:
    var previous := warn_samples.size()
    if not result(await walk_palace([HIT_CONTROL]) and await wait_palace_notice(previous)
            and not safe_opening(game.player.global_position, warn_samples.back()),
            "volta à mesma faixa de risco antes do próximo aviso"):
        return false
    var before: float = actor.hp
    var blocks := deflections
    var hurt := player_hurt_events
    var cue: Dictionary = warn_samples.back()
    if not result(await strike_odran(actor) and deflections == blocks + 1 and is_equal_approx(actor.hp, before),
            "mesmo ataque de espada durante o aviso é rebatido pela guarda"):
        return false
    dodge_ticket = warn_samples.size()
    if not result(await visit(feet(WEST_GAP), 0.14, 100) and safe_opening(game.player.global_position, cue)
            and radial_distance(game.player.global_position, cue.origin) < float(cue.reach) - 0.15
            and int(cue.steps) == 0,
            "chega a pé ao vão antes de disparar, ainda dentro do alcance radial"):
        return false
    if not result(await wait_palace_phase(actor, &"exposed") and dodged_at_front
            and player_hurt_events == hurt and not palace_warning_visible(),
            "o anel alcança a distância do personagem; abertura sem dano, frente retirada na exposição"):
        return false
    if not result(await strike_odran(actor) and actor.hp < before and actor.hp > 0.0,
            "o mesmo ataque tira vida após o fim do anel"):
        return false
    return true


func stage_two_notices() -> int:
    var yes := 0
    for cue: Dictionary in warn_samples:
        yes += int(cue.stage == 2)
    return yes


func win_palace_fight(actor: Node3D) -> bool:
    if not await walk_palace([ENDING_STRIKE]):
        return false
    var attacked_at := -1500
    for i in 6800:
        if OdranProgress.is_defeated(game.meta, GARDEN_REGION):
            return not game.stats.dead
        if not is_instance_valid(actor) or game.stats.dead:
            break
        var stage: int = actor.ritual_stage
        if actor.phase == &"exposed" and (stage != 2 or stage_two_notices() >= 2) and Time.get_ticks_msec() > attacked_at + 650:
            attacked_at = Time.get_ticks_msec()
            var before: float = actor.hp
            var notice_total := warn_samples.size()
            var published_axis: Vector3 = warn_samples.back().gap
            if await strike_odran(actor) and is_instance_valid(actor) and before >= 32.0 and actor.hp < 32.0:
                crossed_threshold_locked = actor.phase == &"exposed" and stage == 1 and actor.ritual_stage == stage \
                    and warn_samples.size() == notice_total and warn_samples.back().gap.is_equal_approx(published_axis)
        await physics_frame
    print("ODRAN luta parou: hp=", actor.hp if is_instance_valid(actor) else -1, " jogador=", game.stats.health)
    return false


func palace_duel(actor: Node3D) -> bool:
    if not await control_ring_once(actor) or not await dodge_ring_once(actor):
        return false
    if not result(await win_palace_fight(actor), "Odran vencido com controles normais e jogador vivo"):
        return false
    result(crossed_threshold_locked and stage_two_notices() >= 2 and ring_valid,
        "a segunda metade troca o vão no novo aviso, não no golpe que cruzou o limiar; no anel o eixo não muda")
    result(arc_reuse and arc_view_id != 0 and ring_steps > 110 and is_equal_approx(furthest_ring, 2.65)
        and phase_changes_seen.has(&"windup") and phase_changes_seen.has(&"ring") and phase_changes_seen.has(&"exposed"),
        "frente em expansão chega a 2,65, com geometria/ângulo do aviso e um único nó visual reutilizado")
    return true


func start_palace_confrontation() -> void:
    if not result(TO_PALACE_ALTAR.size() > 2 and await create_palace_world(),
            "mundo descartável Sobrevivência/Pacífico com seis coletas pré-semeadas e kit de ferro"):
        return
    connect_palace_scene()
    settings.auto_jump = true
    if not result(is_instance_valid(odran) and is_instance_valid(ritual) and palace_marker() == null
            and marker_node() == null and palace_empty(),
            "do corredor oeste não há altar de duelo, ritual visível ou ator"):
        return
    if not result(await walk_garden() and await wait_garden_state(true),
            "entra no Jardim pelo corredor natural oeste e chega ao rito a pé"):
        return
    fixed_trophy_counts = palace_trophy_counts(game.inventory)
    if not await opening_without_spend():
        return
    if not result(await walk_palace(TO_PALACE_ALTAR) and await wait_palace_pedestal()
            and not palace_restored() and palace_empty(),
            "contorna o rito a pé e chega ao segundo altar leste, liberado apenas depois de armar"):
        return
    var focus := palace_marker().global_position + Vector3.UP * 0.24
    var bounds: AABB = odran.arena.get("bounds", AABB())
    if not result(bounds.has_volume() and in_reach(focus), "altar de confronto pode ser mirado pelo piso seco"):
        return
    await ticks(24)
    sample_palace_box(bounds)
    await use_at(game.player.eye_position() + Vector3.UP * 3)
    if not result(palace_empty() and is_instance_valid(palace_marker()), "RMB fora da mira não invoca Odran"):
        return
    odran.child_entered_tree.connect(on_boss_node_entered)
    await use_at(focus)
    var actor := palace_actor()
    if not result(is_instance_valid(actor) and game.mobs.encounter_actor == actor
            and count_palace_actors() == 1 and palace_marker() == null and not palace_restored(),
            "RMB mirando no altar leste invoca um único Odran, sem restaurar o pórtico ainda"):
        return
    if not await palace_duel(actor):
        return
    await process_frame
    var disk := disk_meta()
    if not result(OdranProgress.is_defeated(game.meta, GARDEN_REGION) and OdranProgress.is_defeated(disk, GARDEN_REGION)
            and RitualProgress.is_armed(disk, GARDEN_REGION) and RitualProgress.mask(disk) == 63,
            "vitória definitiva foi gravada no mesmo Jardim com os seis registros e o ritual intactos"):
        return
    if not result(await wait_palace_restored() and not palace_warning_visible(),
            "pórtico reconstituído após a queda, sem Odran vivo, altar ou padrões antigos"):
        return
    var pattern := marker_mesh_parts()
    var prior_id: int = odran.restoration.get_instance_id()
    result(not pattern.is_empty() and sample_palace_box_matches() and altered_cells.is_empty(),
        "o pórtico tem malha real sem reescrever o terreno ou a luz de jogo da arena")
    result(palace_trophy_counts(game.inventory) == fixed_trophy_counts and palace_disk_counts() == fixed_trophy_counts
        and game.drops.get_child_count() == 0,
        "o final não consome nenhum dos seis troféus ou sentinela em memória/disco")
    var here: Vector3 = game.player.global_position
    if not result(await reopen_scene(), "salva pelo menu e reabre o mesmo mundo"):
        return
    connect_palace_scene()
    if not result(game.player.global_position.distance_to(here) < 0.52 and await wait_palace_restored(),
            "o mesmo lugar reabre com o pórtico restaurado e nenhum chefe ou altar"):
        return
    result(odran.restoration.get_instance_id() != prior_id and marker_mesh_parts() == pattern
        and OdranProgress.is_defeated(game.meta, GARDEN_REGION) and sample_palace_box_matches()
        and valid_layout(game.meta) and palace_trophy_counts(game.inventory) == fixed_trophy_counts,
        "vértices e índices do pórtico recompostos em uma única malha; CBT1/v3, terreno e troféus iguais")
    # O local reabre no fim do percurso de combate. Voltar ao foco antigo
    # mantém o raycast real em vez de invocar o controlador diretamente.
    if not result(await walk_palace([TO_PALACE_ALTAR.back()]) and in_reach(focus),
            "chega novamente onde ficava o altar de confronto"):
        return
    await use_at(focus)
    result(palace_empty() and palace_marker() == null and palace_restored() and not palace_warning_visible()
        and teleported_count == 0 and not game.player.flying and opening_events == [GARDEN_REGION],
        "RMB após reabrir não reinvoca; jornada feita a pé e rito ocorreu só uma vez")
    confrontation_complete = true


func sample_palace_box_matches() -> bool:
    return not block_restore_sample.is_empty() and sample_terrain_and_light() == block_restore_sample


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await start_palace_confrontation()
    stop_motion()
    result(confrontation_complete, "ensaio completo: rito, confronto, vitória, pórtico e reload, sem retorno silencioso")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Odran na cena: ", failures, " falhas; ", warn_samples.size(), " avisos, ", ring_steps, " amostras em anel")
    quit(int(failures != 0))
