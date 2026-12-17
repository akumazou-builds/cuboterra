extends "res://tools/check_dona_brota_scene.gd"
## Playtest real do Guardião de Vitral. Mundo novo Sob./Pacífico, kit de
## ferro predefinido para isolar a luta. Sem teleporte, vida/estado forçados,
## edição de blocos ou instruções privadas para acionar o encontro.
const VITRAL_REGION := Vector2i(-4, 3)
const VITRAL_SAVE_KEY := "-4,3"
const ENTRY_ROUTE: Array[Vector3i] = [
    Vector3i(-411,12,424), Vector3i(-412,11,424), Vector3i(-413,11,424),
    Vector3i(-414,11,424), Vector3i(-415,11,424), Vector3i(-416,11,424),
    Vector3i(-417,10,424), Vector3i(-418,10,424), Vector3i(-419,10,424),
    Vector3i(-420,10,424), Vector3i(-421,10,424), Vector3i(-422,10,424),
    Vector3i(-423,10,424), Vector3i(-424,10,424),
]
const TO_FOCUS: Array[Vector3i] = [
    Vector3i(-423,10,424), Vector3i(-422,10,424), Vector3i(-422,10,423),
]
const TO_WARNING_AXIS: Array[Vector3i] = [
    Vector3i(-422,10,423), Vector3i(-422,10,424), Vector3i(-422,10,425),
]
const DODGE_QUADRANT := Vector3i(-423,10,423)
const TO_ARENA_OUTSIDE: Array[Vector3i] = [
    Vector3i(-422,10,423), Vector3i(-421,10,423), Vector3i(-420,10,423),
]

var center := Vector3.INF
var half_length := 0.0
var half_width := 0.0
var cue_duration := 0.0
var warning_count := 0
var impact_count := 0
var geometry_kept := true
var in_at_warning := false
var escaped_cross := false
var verified_phases := {}
var observed_attack := 0.0
var armor_held := false
var deflection_events := 0
var warning_material := 0
var cue_epoch_has_warning := false
var last_impact_warning := 0
var cue_instance := 0
var cue_reused := true
var exposed_seen := 0
var no_exposed_stripe := true
var teleport_count := 0


func create_vitral_world() -> bool:
    var saves = root.get_node("SaveManager")
    world_id = saves.create_world("Vitral QA", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var spawn := feet(ENTRY_ROUTE.front())
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func on_vitral_teleport(_p: Vector3) -> void:
    teleport_count += 1


func vitral_telegraph(point: Vector3, length: float, width: float, duration: float) -> void:
    center = point
    half_length = length
    half_width = width
    cue_duration = duration
    warning_count += 1
    cue_epoch_has_warning = true
    observe_vitral_cue(point)
    if encounter.warning is MeshInstance3D and is_instance_valid(encounter.warning.material_override):
        warning_material = encounter.warning.material_override.get_instance_id()


func observe_vitral_cue(point: Vector3) -> void:
    var cue: Node3D = encounter.warning
    if not is_instance_valid(cue) or not cue.is_visible_in_tree():
        cue_reused = false
        return
    var id := cue.get_instance_id()
    cue_reused = cue_reused and (cue_instance == 0 or cue_instance == id) \
        and planar(cue.global_position, point) < 0.10 \
        and cue.find_children("*", "CollisionObject3D", true, false).is_empty() \
        and cue.find_children("*", "Light3D", true, false).is_empty()
    cue_instance = id


func vitral_impact(point: Vector3, length: float, width: float) -> void:
    if not cue_epoch_has_warning:
        return  # clique pode ter iniciado o primeiro aviso antes da conexão
    impact_count += 1
    geometry_kept = geometry_kept and warning_count > last_impact_warning and point.is_equal_approx(center) \
        and is_equal_approx(length, half_length) and is_equal_approx(width, half_width)
    last_impact_warning = warning_count
    observe_vitral_cue(point)
    if encounter.warning is MeshInstance3D and is_instance_valid(encounter.warning.material_override):
        cue_reused = cue_reused and warning_material != 0 \
            and encounter.warning.material_override.get_instance_id() != warning_material
    else:
        cue_reused = false


func on_vitral_deflection() -> void:
    deflection_events += 1


func watch_vitral(actor: Node3D) -> void:
    cue_instance = 0
    cue_epoch_has_warning = false
    actor.telegraph.connect(vitral_telegraph)
    actor.refraction_at.connect(vitral_impact)
    actor.deflected.connect(on_vitral_deflection)


func in_cross(p: Vector3) -> bool:
    if not center.is_finite():
        return false
    var dx := absf(p.x - center.x)
    var dz := absf(p.z - center.z)
    return (dx <= half_length and dz <= half_width) or (dz <= half_length and dx <= half_width)


func walk_vitral(points: Array[Vector3i]) -> bool:
    if points.is_empty():
        return false
    for cell: Vector3i in points:
        if not await visit(feet(cell), 0.25, 200):
            print("VITRAL rota travada em ", game.player.global_position, " rumo a ", cell)
            return false
        if absf(game.player.global_position.y - float(cell.y)) > 1.20:
            print("VITRAL piso incorreto em ", game.player.global_position, " rumo a ", cell)
            return false
    await ticks(16)
    return game.player.global_position.distance_to(feet(points.back())) < 0.46 and game.player.body.on_floor \
        and not game.player.flying and not game.player.in_water and not game.stats.dead


func ready_vitral() -> bool:
    encounter = game.get("vitral_encounter")
    if not is_instance_valid(encounter):
        return false
    for i in 240:
        if is_instance_valid(encounter.pedestal) and encounter.duel_bounds.has_volume() \
                and game.root_grotto.theme == &"crystal" and not game.root_grotto.views.is_empty():
            return encounter.current_region == VITRAL_REGION
        await physics_frame
    return false


func local_vitral_actors() -> int:
    var found := 0
    for node: Node in encounter.get_children():
        if node.has_signal("refraction_at") and not node.is_queued_for_deletion():
            found += 1
    return found


func vitral_victory(meta: Dictionary) -> bool:
    var regions: Variant = meta.get("vitral", {})
    return regions is Dictionary and regions.get(VITRAL_SAVE_KEY, false) == true


func can_hit_vitral(actor: Node3D) -> bool:
    look_at_point(actor.global_position + Vector3.UP * 1.15)
    return can_strike(actor)


## Primeiro percorre a cruz sob risco e cruza diagonalmente para longe da
## faixa X e da faixa Z. Durante a janela vulnerável usa a mira e o ataque
## reais. O modo parcial termina logo depois do primeiro golpe confirmado.
func duel_vitral(actor: Node3D, partial: bool) -> bool:
    var outside := feet(DODGE_QUADRANT)
    var previous: StringName = &""
    var last_attack := -1000
    var hp_start: float = actor.hp
    var warning_at_start := warning_count
    var goal: Vector3 = game.player.global_position if partial else outside
    var needs_dodge := partial
    var before_hurt := player_hurt_events
    var cycle_was_inside := false
    for i in 6000:
        if vitral_victory(game.meta) or not is_instance_valid(actor) or game.stats.dead:
            break
        var phase: StringName = actor.phase
        if phase != previous:
            verified_phases[phase] = true
            print("VITRAL fase=", phase, " chefe_hp=", actor.hp, " jogador_hp=", game.stats.health,
                " jogador=", game.player.global_position, " avisos=", warning_count, " impactos=", impact_count)
            if phase == &"windup" and warning_count > warning_at_start and needs_dodge:
                cycle_was_inside = in_cross(game.player.global_position)
                in_at_warning = in_at_warning or cycle_was_inside
                before_hurt = player_hurt_events
                if cycle_was_inside:
                    if can_hit_vitral(actor):
                        var armored_health: float = actor.hp
                        var deflections := deflection_events
                        await press("attack")
                        armor_held = is_equal_approx(actor.hp, armored_health) and deflection_events > deflections
                    goal = outside
                    needs_dodge = false
            if phase == &"exposed":
                exposed_seen += 1
                no_exposed_stripe = no_exposed_stripe and (not is_instance_valid(encounter.warning)
                    or not encounter.warning.is_visible_in_tree())
                if previous == &"refraction" and cycle_was_inside:
                    escaped_cross = escaped_cross or (not in_cross(game.player.global_position)
                        and player_hurt_events == before_hurt
                        and absf(game.player.global_position.x - center.x) > half_width
                        and absf(game.player.global_position.z - center.z) > half_width)
                    cycle_was_inside = false
            previous = phase
        var reached := steer_to(goal)
        if reached and i - last_attack >= 45 and phase == &"exposed" and (not partial or escaped_cross):
            if can_hit_vitral(actor):
                last_attack = i
                var prior: float = actor.hp
                await press("attack")
                if is_instance_valid(actor):
                    observed_attack = maxf(observed_attack, prior - actor.hp)
                    if partial and actor.hp < hp_start and actor.hp > 0.0:
                        stop_motion()
                        return true
        await physics_frame
    stop_motion()
    return vitral_victory(game.meta) and not game.stats.dead


func retreat_and_return(actor: Node3D) -> bool:
    if not is_instance_valid(actor):
        return false
    var identity: int = actor.get_instance_id()
    var health: float = actor.hp
    var inner: Array[Vector3i] = TO_ARENA_OUTSIDE.slice(0, TO_ARENA_OUTSIDE.size() - 1)
    if not await walk_vitral(inner):
        return false
    var original_warning := warning_count
    for i in 240:
        if actor.phase == &"windup" and warning_count > original_warning:
            break
        await physics_frame
    if not result(actor.phase == &"windup" and warning_count > original_warning,
            "observa novo aviso com o jogador ainda no lado interno da saída"):
        return false
    var before_impact := impact_count
    var edge: Array[Vector3i] = [TO_ARENA_OUTSIDE.back()]
    if not await walk_vitral(edge):
        return false
    var bounds: AABB = encounter.duel_bounds
    if not result(encounter._interior and not bounds.has_point(game.player.global_position), "sai da arena a pé, ainda dentro da Catedral"):
        return false
    await ticks(94)
    var inactive := is_instance_valid(actor) and not actor.is_physics_processing() and is_equal_approx(actor.hp, health)
    var warning_gone: bool = not is_instance_valid(encounter.warning) or not encounter.warning.is_visible_in_tree()
    if not result(inactive and warning_gone and local_vitral_actors() == 1 and impact_count == before_impact,
            "retirada cancela a cruz, suspende o encontro e preserva HP sem duplicar ator"):
        return false
    var back: Array[Vector3i] = TO_ARENA_OUTSIDE.duplicate()
    back.reverse()
    back.append(DODGE_QUADRANT)
    if not await walk_vitral(back):
        return false
    await ticks(8)
    return result(active_boss() == actor and actor.get_instance_id() == identity and actor.is_physics_processing()
        and local_vitral_actors() == 1 and is_equal_approx(actor.hp, health),
        "voltar a pé reativa exatamente o mesmo Vitral, sem restaurar sua vida")


func leave_cathedral_and_resummon(actor: Node3D, full_hp: float) -> Node3D:
    var reverse_path: Array[Vector3i] = ENTRY_ROUTE.duplicate()
    var detour: Array[Vector3i] = [Vector3i(-423,10,424)]
    reverse_path.reverse()
    detour.append_array(reverse_path)
    var old_id := actor.get_instance_id()
    if not result(await walk_vitral(detour), "sai da Catedral a pé até a passagem leste anterior"):
        return null
    if not result(not encounter._interior and game.root_grotto.views.is_empty()
            and active_boss() == null and local_vitral_actors() == 0
            and not is_instance_valid(encounter.warning) and not is_instance_valid(game.mobs.encounter_actor),
            "sair da Catedral descarta de fato o ator, seu alvo e o nó do aviso"):
        return null
    if not result(await walk_vitral(ENTRY_ROUTE) and await ready_vitral() and active_boss() == null
            and local_vitral_actors() == 0, "voltar à Catedral não invoca Vitral automaticamente"):
        return null
    if not result(await walk_vitral(TO_FOCUS), "retorna a pé à posição de uso dentro da arena"):
        return null
    var point: Vector3 = encounter.pedestal.global_position + Vector3.UP * 0.10
    await use_at(point)
    var new_actor := active_boss()
    if not result(is_instance_valid(new_actor) and old_id != new_actor.get_instance_id()
            and is_equal_approx(new_actor.hp, full_hp) and local_vitral_actors() == 1,
            "somente novo uso reinicia luta abandonada, com uma única instância"):
        return null
    watch_vitral(new_actor)
    return new_actor


func finish() -> void:
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("Vitral na cena: ", failures, " falhas")
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    if not result(await create_vitral_world(), "abre um mundo descartável no corredor leste da Catedral"):
        await finish()
        return
    settings.auto_jump = true
    game.player.teleported.connect(on_vitral_teleport)
    game.player.hurt.connect(on_player_hurt)
    equip_kit()
    result(game.root_grotto.views.is_empty(), "nenhum lote de cristal no corredor fora de alcance")
    if not result(await walk_vitral(ENTRY_ROUTE) and await ready_vitral(), "entrada a pé na Catedral habilita o foco real de Vitral"):
        await finish()
        return
    if not result(await walk_vitral(TO_FOCUS), "chega ao foco a pé pelo piso natural do salão"):
        await finish()
        return
    await ticks(24)
    if not result(active_boss() == null and local_vitral_actors() == 0 and not vitral_victory(game.meta),
            "nem presença nem espera no salão chama Vitral automaticamente"):
        await finish()
        return
    var point: Vector3 = encounter.pedestal.global_position + Vector3.UP * 0.10
    await use_at(point)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and local_vitral_actors() == 1,
            "mira e uso normais no foco invocam um Vitral"):
        await finish()
        return
    var full_hp: float = actor.hp
    watch_vitral(actor)
    await use_at(point)
    result(active_boss() == actor and local_vitral_actors() == 1, "repetir o uso não duplica o encontro")
    if not result(await walk_vitral(TO_WARNING_AXIS), "posiciona jogador em um braço do futuro golpe pelos controles"):
        await finish()
        return
    if not result(await duel_vitral(actor, true), "esquiva a cruz e causa dano com ataque na janela vulnerável"):
        await finish()
        return
    result(in_at_warning and escaped_cross and geometry_kept and warning_count > 0 and impact_count > 0
        and half_length > half_width and half_width > 0.0 and cue_duration > 0.0
        and verified_phases.has(&"refraction") and verified_phases.has(&"exposed"),
        "aviso e refração usam a mesma cruz X/Z e a esquiva diagonal evita dano real")
    result(armor_held and observed_attack > 0.0, "a casca bloqueia golpe válido no aviso; a janela exposta recebe dano")
    result(cue_reused and cue_instance != 0, "aviso e golpe reutilizam o mesmo nó visual local sem colisão ou luz")
    if not await retreat_and_return(actor):
        await finish()
        return
    actor = await leave_cathedral_and_resummon(actor, full_hp)
    if not result(is_instance_valid(actor), "jogador retoma a luta voluntariamente"):
        await finish()
        return
    if not result(await duel_vitral(actor, false), "Vitral vencido pelo ciclo de combate real"):
        await finish()
        return
    result(is_instance_valid(actor) and actor.phase == &"dead" and not actor.is_physics_processing()
        and not is_instance_valid(game.mobs.encounter_actor),
        "Vitral derrotado termina sem processamento ou alvo de combate ativo")
    result(teleport_count == 0 and not game.player.flying, "nenhuma etapa do percurso e do combate usa teleporte ou voo")
    result(exposed_seen > 0 and no_exposed_stripe,
        "malha das faixas fica invisível ao entrar na janela exposta")
    result(observed_attack > 0.0 and geometry_kept and cue_reused and not game.stats.dead,
        "ataque causa dano real e jogador termina vivo, sem nova malha por refração")
    result(player_hurt_events > 0 and escaped_cross,
        "controle positivo: a cruz de fato fere ao ficar na faixa, mas a esquiva evita o impacto")
    await process_frame  # o save de vitória é diferido para incluir o último golpe
    for i in 180:
        if active_boss() == null:
            break
        await physics_frame
    result(active_boss() == null and local_vitral_actors() == 0 and not is_instance_valid(encounter.warning),
        "após a queda finita, não sobra cadáver nem nó de aviso")
    var saves = root.get_node("SaveManager")
    result(vitral_victory(saves.load_meta(world_id)), "vitória gravada na região da Catedral no save descartável")
    var before: Vector3 = game.player.global_position
    if not result(await reopen_scene(), "sai e reabre normalmente o mesmo mundo"):
        await finish()
        return
    encounter = game.get("vitral_encounter")
    await ticks(28)
    result(game.world_id == world_id and game.player.global_position.distance_to(before) < 0.50 and game.root_grotto.theme == &"crystal"
        and game.root_grotto.region == VITRAL_REGION and not game.root_grotto.views.is_empty(),
        "jogador reaparece no mesmo salão, ainda com decoração de Cristal")
    result(vitral_victory(game.meta) and is_instance_valid(encounter) and active_boss() == null
        and not is_instance_valid(encounter.pedestal) and local_vitral_actors() == 0,
        "vitória reaberta sem respawn nem foco ativo")
    await use_at(point)
    result(active_boss() == null and local_vitral_actors() == 0, "tentar o uso no foco antigo não refaz a luta")
    print("VITRAL avisos=", warning_count, " refrações=", impact_count, " dano exposto=", observed_attack)
    await finish()
