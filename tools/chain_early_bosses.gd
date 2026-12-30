extends RefCounted
## Três encontros e três coletas pela Interação de jogador no mesmo mundo;
## rota e postura são entradas, sinais e metadados são apenas observados.
const Ids = preload("res://scripts/core/ids.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Plan = preload("res://scripts/voxel/dungeon_plan.gd")
const Brota = preload("res://scripts/core/dona_brota_progress.gd")
const Vitral = preload("res://scripts/core/vitral_progress.gd")
const JourneyRoute = preload("res://tools/phase5_journey_route.gd")
const GuidedWalk = preload("res://tools/phase5_guided_walk_input.gd")
const Recovery = preload("res://tools/phase5_full_journey_rest.gd")
const CorridorGuard = preload("res://tools/phase5_corridor_normal_input.gd")

const MINE_REGION := Vector2i(-2, 2)
const MINE_KEY := "-2,2"
const BROTA_REGION := Vector2i(-2, 3)
const VITRAL_REGION := Vector2i(-4, 3)
const VITRAL_ENTRY: Array[Vector3i] = [
    Vector3i(-411,12,424), Vector3i(-412,11,424), Vector3i(-413,11,424),
    Vector3i(-414,11,424), Vector3i(-415,11,424), Vector3i(-416,11,424),
    Vector3i(-417,10,424), Vector3i(-418,10,424), Vector3i(-419,10,424),
    Vector3i(-420,10,424), Vector3i(-421,10,424), Vector3i(-422,10,424),
    Vector3i(-423,10,424), Vector3i(-424,10,424), Vector3i(-423,10,424),
    Vector3i(-422,10,424), Vector3i(-422,10,423),
]
const VITRAL_RISK: Array[Vector3i] = [Vector3i(-422,10,424), Vector3i(-422,10,425)]
const VITRAL_DODGE := Vector3i(-423,10,423)


static func run(d) -> bool:
    return await _mine(d) and await _brota(d) and await _vitral(d)


static func _mine_status(d) -> String:
    return str(d.game.meta.get("brocaco", {}).get(MINE_KEY, ""))


static func _rooms(plan: Dictionary, first: int, goal: int, allowed: int) -> Array:
    var queue: Array = [[first]]
    var seen := {first: true}
    while not queue.is_empty():
        var path: Array = queue.pop_front()
        var room: int = path.back()
        if room == goal:
            return path
        for edge: Vector3i in plan.links:
            if edge.z > allowed or room not in [edge.x, edge.y]:
                continue
            var other := edge.y if room == edge.x else edge.x
            if not seen.has(other):
                seen[other] = true
                queue.append(path + [other])
    return []


static func _walk_rooms(d, plan: Dictionary, entry: Vector3i, path: Array, finish_dist: float) -> bool:
    for i in range(1, path.size()):
        var offset: Vector2i = plan.cells[path[i]] * Mine.PITCH
        var location: Vector3 = d.feet(entry + Vector3i(offset.x, 0, offset.y))
        if not await d.visit(location, finish_dist if i == path.size() - 1 else 0.38, 490):
            return false
    return not path.is_empty() and not d.game.stats.dead


static func _mine(d) -> bool:
    var seed_value: int = d.game.world.seed_value
    var layout := Mine.encounter_layout(seed_value, MINE_REGION)
    var plan := Plan.generate(seed_value, MINE_REGION)
    var entry: Vector3i = layout.entry
    var access: Dictionary = d.game.world.generator.surface_access(MINE_REGION)
    if not d.result(await d.descend(access), "Mina: descida física do patamar exterior para a entrada original"):
        return false
    var key_room: int = plan.roles.find(Plan.KEY)
    var arena_room: int = plan.roles.find(Plan.ARENA)
    if not d.result(await _walk_rooms(d, plan, entry, _rooms(plan, 0, key_room, Plan.OPEN), 2.0),
            "Mina: andou pelos corredores até a chave"):
        return false
    await d.use_at(Vector3(layout.key) + Vector3(0.5, 0.27, 0.5))
    if not d.result(d.game.meta.get("brocaco_keys", {}).get(MINE_KEY, false)
            and not d.game.world.mine_barriers.has(layout.gate[3]), "Mina: usou a chave real e abriu o portão"):
        return false
    if not d.result(await _walk_rooms(d, plan, entry, _rooms(plan, key_room, arena_room, Plan.GATE), 4.0),
            "Brocaço: entrou a pé na arena pelo portão"):
        return false
    await d.ticks(6)
    if not d.result(await _fight_mine(d, d.feet(layout.arena)),
            "Brocaço derrotado por ataque real, depois de esquivar e abrir a guarda"):
        return false
    if not d.result(await d.visit(d.feet(layout.arena), 0.40) and await d.visit(d.feet(layout.treasure), 2.0)
            and not d.game.world.mine_barriers.has(layout.seal[3])
            and not d.game.world.mine_barriers.has(layout.shortcut[3]),
            "Mina: vitória abriu selo e atalho; prêmio alcançado pelo piso"):
        return false
    var point := Vector3(layout.treasure) + Vector3(0.5, 0.38, 0.5)
    await d.use_at(point)
    await d.use_at(point)
    if not d.result(_mine_status(d) == "claimed" and d.game.inventory.count_of(Ids.BROCACO_SEAL) == 1,
            "Selo do Sino Partido coletado uma vez via mira, mesmo após novo clique"):
        return false
    return await d.await_step("Brocaço", 1)


static func _fight_mine(d, arena_center: Vector3) -> bool:
    var seen := {}
    var last_phase: StringName = &""
    var dodge_until := -1
    var side := "move_right"
    var last_attack := -1000
    var damage_open := false
    var last_hp := -1.0
    for i in 3500:
        if _mine_status(d) == "pending":
            break
        var actor: Node3D = d.game.mine_encounter.boss
        if not is_instance_valid(actor) or d.game.stats.dead:
            break
        var point: Vector3 = actor.global_position
        var at: Vector3 = d.game.player.global_position
        var phase: StringName = actor.phase
        var distance: float = d.planar(point, at)
        seen[phase] = true
        d.look_at_point(point + Vector3.UP)
        if phase != last_phase and phase == &"windup":
            dodge_until = i + 32
            var right: Vector3 = d.game.player.global_basis.x
            side = "move_right" if (arena_center - at).dot(right) > 0.0 else "move_left"
        last_phase = phase
        if phase == &"windup" and i < dodge_until:
            Input.action_press(side)
        else:
            Input.action_release("move_left")
            Input.action_release("move_right")
        if phase == &"stunned" and distance >= 2.2 and i >= dodge_until:
            Input.action_press("move_forward")
        else:
            Input.action_release("move_forward")
        if distance < 3.1 and i - last_attack >= 63:
            var old: float = actor.hp
            last_attack = i
            await d.press("attack")
            damage_open = damage_open or (phase == &"stunned" and is_instance_valid(actor) and actor.hp < old)
        if is_instance_valid(actor) and not is_equal_approx(actor.hp, last_hp):
            last_hp = actor.hp
            print("CHAIN Brocaço fase=", phase, " hp=", last_hp, " jogador=", d.game.stats.health)
        await d.physics_frame
    d.stop_motion()
    if _mine_status(d) != "pending":
        print("CHAIN Brocaço interrompido em ", d.game.player.global_position, " hp=", d.game.stats.health)
    return _mine_status(d) == "pending" and not d.game.stats.dead \
        and seen.has(&"windup") and seen.has(&"charge") and seen.has(&"stunned") and damage_open


static func _mine_to_grotto(d) -> bool:
    d.chain_stage_label = "caminhada Mina → Grutas das Raízes"
    var world := d.game as Node3D
    var points := JourneyRoute.mine_to_grotto()
    var layout := Mine.encounter_layout(d.game.world.seed_value, MINE_REGION)
    var shortcut: Vector3i = layout.shortcut[3]
    var brocaco: Node3D = d.game.mine_encounter.boss
    var active_body: bool = is_instance_valid(brocaco) and (brocaco.hp > 0.0 or brocaco.phase != &"dead")
    # A animação de derrota pode permanecer na sala até sair do seu raio;
    # o slot interativo já foi liberado pela vitória. Não esconda corpo vivo.
    print("CHAIN MINA SAÍDA corpo=", brocaco.phase if is_instance_valid(brocaco) else &"ausente",
        " ator_ativo=", is_instance_valid(d.game.mobs.encounter_actor),
        " atalho_ativo=", d.game.world.is_simulation_active(shortcut.x, shortcut.z),
        " barreira=", d.game.world.mine_barriers.has(shortcut))
    if not d.result(d.last_verified == 1 and d.hop_log.is_empty() and d.stray_teleports == 0
            and _mine_status(d) == "claimed" and d.game.inventory.count_of(Ids.BROCACO_SEAL) == 1
            and not active_body and not is_instance_valid(d.game.mobs.encounter_actor)
            and points.front() == Vector3i(-191, 18, 340) and points.back() == d.APPROACH.back()
            and d.game.world.is_simulation_active(shortcut.x, shortcut.z)
            and not d.game.world.mine_barriers.has(shortcut),
            "sai com o Selo do Sino Partido real pelo atalho aberto, sem corte nem outro chefe"):
        return false
    d.stop_motion()
    for action: String in ["attack", "use", "sprint", "jump", "crouch"]:
        Input.action_release(action)
    # 12 metas cardinais desde os pés de coleta, inclusive o atalho no z=335.
    for z in range(330, 341):
        if not await GuidedWalk.move_cell(d, Vector3i(-192, 18, z)):
            return d.result(false, "retorno do tesouro travou no atalho em z=%d" % z)
    if not d.result(await GuidedWalk.move_cell(d, points.front()) and d.stray_teleports == 0
            and not is_instance_valid(d.game.mine_encounter.boss) and not is_instance_valid(d.game.mobs.encounter_actor),
            "volta a pé do tesouro à entrada original pelo atalho (12 metas), sem corpo após sair da arena"):
        return false
    var roots = d.game.root_grotto
    var entered: Array[Vector2i] = []
    var regions: Array[Vector2i] = [d.chain_region(d.game.player.global_position)]
    var note_entry := func(region: Vector2i, _plan: Dictionary) -> void:
        entered.append(region)
        print("CHAIN RAÍZES ambiente entrou ", region, " pé=", d.game.player.global_position)
    var note_region := func(at: Vector3) -> void:
        var region: Vector2i = d.chain_region(at)
        if region != regions.back():
            regions.append(region)
    roots.interior_entered.connect(note_entry)
    d.game.player.moved_cell.connect(note_region)
    var guard = CorridorGuard.new(d) if d.game.difficulty == 2 else null
    var walked := await GuidedWalk.guided_leg(d, points, "Mina→Raízes", Callable(d, "result"), guard)
    if guard != null:
        guard.close()
    roots.interior_entered.disconnect(note_entry)
    d.game.player.moved_cell.disconnect(note_region)
    if not walked:
        return false
    if not d.result(d.game == world and regions == [MINE_REGION, BROTA_REGION] and entered == [BROTA_REGION]
            and d.stray_teleports == 0 and d.hop_log.is_empty() and not d.game.player.in_water
            and d.game.inventory.count_of(Ids.BROCACO_SEAL) == 1 and d.game.inventory.count_of(Ids.BROTA_SEAL) == 0
            and _mine_status(d) == "claimed",
            "Mina→Raízes atravessa a divisa uma vez, no mesmo save, com o selo original intacto"):
        return false
    return d.record_mine_to_grotto()


static func _brota(d) -> bool:
    if not await _mine_to_grotto(d):
        return false
    if not d.result(await d.ready_arena() and d.game.root_grotto.region == BROTA_REGION
            and d.game.root_grotto.theme == &"roots" and d.game.root_grotto.local_name() == "Grutas das Raízes"
            and not is_instance_valid(d.game.mobs.encounter_actor) and await d.medium_safe_recovery(),
            "Dona Brota: corredor seco termina na gruta original, ainda sem invocação"):
        return false
    var enc: Node = d.game.dona_brota_encounter
    var arena: Dictionary = enc.arena
    if not d.result(await d.move_to_focal_lane(arena) and not is_instance_valid(enc.boss),
            "Dona Brota: foco natural alcançado antes de invocar"):
        return false
    await d.use_at(Vector3(arena.pedestal) + Vector3(0.5, 0.10, 0.5))
    var actor: Node3D = enc.boss
    if not d.result(is_instance_valid(actor), "Dona Brota: o uso mirado invocou a chefe"):
        return false
    if actor.attack_point.is_finite():
        d.telegraph_point = actor.attack_point
        d.telegraph_radius = actor.ERUPTION_RADIUS
    actor.telegraph.connect(Callable(d, "on_telegraph"))
    actor.eruption_at.connect(Callable(d, "on_eruption"))
    if not d.result(await d.fight(actor, arena) and Brota.is_defeated(d.game.meta, BROTA_REGION),
            "Dona Brota derrotada por golpe normal e esquiva da erupção"):
        return false
    if not await _claim(d, enc, "dona_brota_seal", Ids.BROTA_SEAL, "Selo da Raiz Desperta", Vector3i(2,0,-2)):
        return false
    return await d.await_step("Dona Brota", 2)


static func _path(d, cells: Array[Vector3i]) -> bool:
    for cell in cells:
        # Antes de ativar o altar, revide contra os arqueiros que vigiam o corredor.
        if d.game.difficulty == 2 and not is_instance_valid(d.game.mobs.encounter_actor):
            for i in 6:
                var mob := Recovery.visible_hostile(d.game)
                if not is_instance_valid(mob) or d.game.stats.dead:
                    break
                d.stop_motion()
                await Recovery.repel(d,mob,true)
                await d.ticks(12)
        if not await d.visit(d.feet(cell), 0.24) or d.game.stats.dead:
            print("JOURNEY catedral interrompida em ",d.game.player.global_position," alvo=",cell)
            return false
    await d.ticks(8)
    return d.game.player.body.on_floor and not d.game.player.flying and not d.game.stats.dead


static func _vitral(d) -> bool:
    if not await d.region_hop("corredor das Catedrais de Cristal", VITRAL_ENTRY.front()):
        return false
    var enc: Node = d.game.vitral_encounter
    if not d.result(await _path(d, VITRAL_ENTRY) and d.game.root_grotto.region == VITRAL_REGION
            and is_instance_valid(enc.pedestal) and not is_instance_valid(enc.boss),
            "Vitral: percorreu a Catedral e alcançou o foco natural inativo"):
        return false
    await d.use_at(enc.pedestal.global_position + Vector3.UP * 0.10)
    var actor: Node3D = enc.boss
    if not d.result(is_instance_valid(actor), "Vitral: usou o foco e invocou somente o guardião"):
        return false
    var cue := {"serial": 0, "center": Vector3.ZERO, "reach": 0.0, "half_width": 0.0,
        "impact": false, "geometry": true}
    actor.telegraph.connect(func(center: Vector3, reach: float, half_width: float, _duration: float) -> void:
        cue.serial += 1
        cue.center = center
        cue.reach = reach
        cue.half_width = half_width
    )
    actor.refraction_at.connect(func(center: Vector3, reach: float, half_width: float) -> void:
        if cue.serial > 0:
            cue.impact = true
            cue.geometry = cue.geometry and cue.center.is_equal_approx(center) \
                and is_equal_approx(cue.reach, reach) and is_equal_approx(cue.half_width, half_width)
    )
    if not d.result(await _path(d, VITRAL_RISK) and await _fight_vitral(d, actor, cue),
            "Vitral derrotado por input dentro da exposição, com esquiva da cruz"):
        return false
    if not await _claim(d, enc, "vitral_seal", Ids.VITRAL_SEAL, "Selo do Prisma", Vector3i(-2,0,0)):
        return false
    return await d.await_step("Vitral", 3)


static func _in_cross(at: Vector3, cue: Dictionary) -> bool:
    var dx := absf(at.x - float(cue.center.x))
    var dz := absf(at.z - float(cue.center.z))
    var reach: float = cue.reach
    var half_width: float = cue.half_width
    return (dx <= reach and dz <= half_width) or (dz <= reach and dx <= half_width)


static func _fight_vitral(d, actor: Node3D, cue: Dictionary) -> bool:
    var safe: Vector3 = d.feet(VITRAL_DODGE)
    var risk: Vector3 = d.feet(VITRAL_RISK.back())
    var walking_to := risk
    var previous: StringName = &""
    var started_inside := false
    var dodged := false
    var observed_hit := false
    var last_attack := -1000
    var before_hurt: int = d.player_hurt_events
    var last_hp := -1.0
    for i in 4200:
        if Vitral.is_defeated(d.game.meta, VITRAL_REGION) or not is_instance_valid(actor) or d.game.stats.dead:
            break
        var phase: StringName = actor.phase
        if phase == &"windup" and phase != previous and cue.serial > 0 and not dodged:
            started_inside = _in_cross(d.game.player.global_position, cue)
            before_hurt = d.player_hurt_events
            walking_to = safe if started_inside else risk
        elif phase == &"exposed" and previous == &"refraction" and started_inside:
            dodged = not _in_cross(d.game.player.global_position, cue) and before_hurt == d.player_hurt_events
            walking_to = safe if dodged else risk
            started_inside = false
        previous = phase
        if d.steer_to(walking_to) and phase == &"exposed" and i - last_attack >= 40:
            d.look_at_point(actor.duel.weak_center())
            if d.can_strike(actor):
                var hp: float = actor.hp
                last_attack = i
                await d.press("attack")
                observed_hit = observed_hit or (is_instance_valid(actor) and actor.hp < hp)
        if is_instance_valid(actor) and not is_equal_approx(actor.hp, last_hp):
            last_hp = actor.hp
            print("CHAIN Vitral fase=", phase, " hp=", last_hp, " jogador=", d.game.stats.health)
        await d.physics_frame
    d.stop_motion()
    return not d.game.stats.dead and Vitral.is_defeated(d.game.meta, VITRAL_REGION) \
        and dodged and observed_hit and cue.impact and cue.geometry


static func _claim(d, enc: Node, flag: String, id: int, label: String, standing: Vector3i) -> bool:
    var marker: Node3D
    for _i in 170:
        marker = enc.reward_pedestal
        if is_instance_valid(marker) and not marker.is_queued_for_deletion():
            break
        await d.physics_frame
    if not d.result(is_instance_valid(marker) and d.game.inventory.count_of(id) == 0 and not d.game.meta.get(flag, false),
            label + ": vitória não gerou entrega automática; pedestal está disponível"):
        return false
    var cell := Vector3i(marker.global_position.floor())
    if not d.result(await d.visit(d.feet(cell + standing), 0.20),
            label + ": pedestal alcançado a pé"):
        return false
    var point := marker.global_position + Vector3.UP * 0.24
    await d.use_at(point)
    await d.use_at(point)
    return d.result(d.game.inventory.count_of(id) == 1 and d.game.meta.get(flag, false) == true,
        label + ": coleta por clique real; segundo uso não duplica")
