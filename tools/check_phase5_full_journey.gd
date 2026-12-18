extends "res://tools/check_odran_scene.gd"
## Um save real de Sobrevivência. Normal por padrão; --pacifico verifica
## a progressão sem encontros aleatórios, na dificuldade escolhida ao criar. Os seis selos e o estado de vitória
## não são pré-semeados: cada desafio é escolhido, vencido e coletado com
## Input; só a mochila inicial de QA é preparada. Quatro cortes declarados levam
## entre temas; Mina → Raízes e Ferruginosas → Fornalhas são travessias por Input.
const Early = preload("res://tools/chain_early_bosses.gd")
const Late = preload("res://tools/phase5_chain_fights_late.gd")
const JourneySave = preload("res://tools/phase5_seven_journey_save.gd")
const Rest = preload("res://tools/phase5_full_journey_rest.gd")
const NormalOdran = preload("res://tools/phase5_odran_normal_input.gd")
const MineRoute = preload("res://tools/phase5_journey_route.gd")
const LakeFixture = preload("res://tools/check_silent_lakes_scene.gd")
const RustFixture = preload("res://tools/check_rust_gallery_scene.gd")
const FerrumFixture = preload("res://tools/check_ferrum_scene.gd")
const FerrumFurnacesRoute = preload("res://tools/phase5_ferrum_furnaces_route.gd")
const FerrumFurnacesInput = preload("res://tools/phase5_ferrum_furnaces_input.gd")
const ChainInventory = preload("res://scripts/player/inventory.gd")

const EXPECTED_REGIONS: Array[Vector2i] = [
    Vector2i(-2,2), Vector2i(-2,3), Vector2i(-4,3), Vector2i(6,-1),
    Vector2i(-2,4), Vector2i(-1,4), Vector2i(0,1),
]
# Etapa anterior ao corte, não o total de cortes já feito. As etapas 1 e 5 são a pé.
const CUT_AFTER: Array[int] = [2, 3, 4, 6]
const BARAO_ALTAR_APPROACH: Array[Vector3i] = [Vector3i(826,8,-42)]
const BARAO_RETURN: Array[Vector3i] = [
    Vector3i(827,8,-46), Vector3i(827,8,-45), Vector3i(827,8,-44),
    Vector3i(827,8,-43), Vector3i(827,8,-42), Vector3i(826,8,-42),
]
const FERRUM_RETURN: Array[Vector3i] = [
    Vector3i(-192,9,572), Vector3i(-195,9,572), Vector3i(-195,9,571), Vector3i(-195,9,570),
]
const ARDELUME_RETURN: Array[Vector3i] = [
    Vector3i(-95,14,562), Vector3i(-96,14,562), Vector3i(-97,14,562),
    Vector3i(-97,14,561), Vector3i(-97,14,560), Vector3i(-97,14,559), Vector3i(-97,14,558),
]

var hop_log: Array[Dictionary] = []
var walked_between_regions := 0
var expected_hop: Vector3 = Vector3.INF
var stray_teleports := 0
var deaths := 0
var last_verified := -1
var started_msec := 0
var chain_stage_label := ""
var completed_chain := false
var chain_difficulty := 2
var late
var previously_seen_hp := 20.0
var before_hurt_velocity := Vector2.ZERO


func check(ok: bool, label: String) -> bool:
    return result(ok, label)


func chain_region(at: Vector3) -> Vector2i:
    return Vector2i(floori(at.x) >> 7, floori(at.z) >> 7)


func chain_teleported(at: Vector3) -> void:
    if not expected_hop.is_finite() or not at.is_equal_approx(expected_hop):
        stray_teleports += 1
        print("CHAIN TELEPORTE NÃO PREVISTO ", at, " durante ", chain_stage_label)
    expected_hop = Vector3.INF


func chain_died() -> void:
    deaths += 1
    print("CHAIN JOGADOR MORREU etapa=", chain_stage_label, " pos=", game.player.global_position)


func chain_stats_changed() -> void:
    var hp: float = game.stats.health
    if hp < previously_seen_hp:
        before_hurt_velocity = Vector2(game.player.velocity.x, game.player.velocity.z)
    previously_seen_hp = hp


func chain_hurt_trace() -> void:
    # Player.hurt não revela a origem. Correlaciona inimigos próximos e
    # fase do chefe sem afirmar qual causou o golpe só pela proximidade.
    var p: Vector3 = game.player.global_position
    var nearby: Array[String] = []
    for mob: Node3D in game.mobs.mobs:
        if not is_instance_valid(mob) or mob.hp <= 0.0:
            continue
        var distance := p.distance_to(mob.global_position)
        if distance <= 9.0:
            nearby.append("%s@%s(%s)" % ["esqueleto" if mob.skeleton else "zumbi",
                mob.global_position, snappedf(distance,0.01)])
    var active = game.mobs.encounter_actor
    var phase: String = str(active.phase) if is_instance_valid(active) else "-"
    var impulse := Vector2(game.player.velocity.x,game.player.velocity.z) - before_hurt_velocity
    print("CHAIN HURT etapa=", chain_stage_label, " hp=", game.stats.health, " pés=", p,
        " fase=", phase, " impulso medido=", impulse, " hostis próximos=", nearby)


func attach_chain_player() -> void:
    game.player.teleported.connect(chain_teleported)
    game.player.hurt.connect(on_player_hurt)
    game.player.hurt.connect(chain_hurt_trace)
    previously_seen_hp = game.stats.health
    game.stats.changed.connect(chain_stats_changed)
    game.stats.died.connect(chain_died)

func connect_chain_palace() -> void:
    # O observador de Odran já chama on_player_hurt. Desconecta o observador
    # genérico, para a mesma pancada não ser contada duas vezes.
    if game.player.hurt.is_connected(on_player_hurt):
        game.player.hurt.disconnect(on_player_hurt)
    connect_palace_scene()


func create_chain_world() -> bool:
    var terrain := Terrain.new(SEED, 1.0, false, 2, 1)
    var path := MineRoute.surface_to_mine(terrain)
    if path.is_empty():
        return false
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world("Cuboterra fase 5 · QA 7 chefes " + chain_mode(), SEED, Ids.MODE_SURVIVAL, chain_difficulty, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var bag := ChainInventory.new()
    # Kit fabricável, nenhuma concessão de chefe ou slot de troféu pré-semeado.
    bag.slots[0] = Stack.new(Ids.SWORD_IRON, 1)
    bag.slots[2] = Stack.new(Ids.COOKED_MEAT, 64)
    bag.slots[3] = Stack.new(Ids.SWORD_IRON, 1)
    bag.slots[4] = Stack.new(Ids.SWORD_IRON, 1)
    bag.slots[bag.OFF_HAND] = Stack.new(Ids.SHIELD, 1)
    var diamond := Ids.ARMOR_MATERIALS.find(Ids.DIAMOND)
    if diamond < 0:
        return false
    for i in Ids.ARMOR_PIECES:
        bag.slots[bag.ARMOR_START + i] = Stack.new(Ids.ARMOR_FIRST + Ids.ARMOR_PIECES * diamond + i, 1)
    var spawn := feet(path.front())
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false, "inventory": bag.serialize()}
    if not saves.save_meta(world_id, meta) or not await open_scene():
        return false
    attach_chain_player()
    print("CHAIN KIT inicial legítimo: três espadas de ferro (1/4/5), 64 bifes (3), escudo na mão secundária, armadura de diamante; zero selos.")
    return game.difficulty == chain_difficulty and not game.creative and not game.player.flying and game.world_id == world_id


func medium_safe_recovery() -> bool:
    # Descansa somente numa chegada seca, fora da arena; nada é atribuído à
    # vida, fome, relógio, dificuldade ou durabilidade.
    if game.stats.dead:
        return false
    if chain_difficulty == 2 and not await Rest.run(self):
        print("CHAIN descanso não completou em ", game.player.global_position, " etapa=", chain_stage_label)
        return false
    # Só troca para uma reserva se a arma equipada acabou. Usa a hotbar do
    # kit inicial e não cria outra espada no meio da jornada.
    var equipped = game.inventory.get_stack(game.interaction.active_slot())
    if equipped != null and equipped.id == Ids.SWORD_IRON:
        return true
    for index in [0,3,4]:
        var reserve = game.inventory.get_stack(index)
        if reserve != null and reserve.id == Ids.SWORD_IRON:
            await press("slot_%d" % (index + 1))
            return game.interaction.active_slot() == index
    print("CHAIN sem espadas do kit original")
    return false


func region_hop(label: String, target: Vector3i) -> bool:
    # Contrato: um corte só para o corredor anterior ao próximo tema.
    # O jogo segue em simulação. Só o controle do jogador aguarda streaming
    # no corte entre regiões, como na abertura inicial; não congela duelos.
    if game.stats.dead or not game.started or game.world_id != world_id or game.difficulty != chain_difficulty:
        return false
    var current: Vector3 = game.player.global_position
    var goal := feet(target)
    var from := chain_region(current)
    var to := chain_region(goal)
    var index := hop_log.size()
    if index >= CUT_AFTER.size():
        return false
    var after := CUT_AFTER[index]
    if last_verified != after or from != EXPECTED_REGIONS[after - 1] or to != EXPECTED_REGIONS[after] \
            or from == to or is_instance_valid(game.mobs.encounter_actor):
        print("CHAIN corte rejeitado ", label, " ", from, "→", to, " reg=", last_verified,
            " actor=", game.mobs.encounter_actor)
        return false
    stop_motion()
    for action in ["attack","use","sprint","jump","crouch"]:
        Input.action_release(action)
    hop_log.append({"from":from, "to":to, "point":target, "after":last_verified})
    chain_stage_label = label
    print("CHAIN HOP [", hop_log.size(), "/", CUT_AFTER.size(), "] ", label, " ", from, " -> ", to, " chegada=", target)
    expected_hop = goal
    game.player.frozen = true
    game.player.teleport(goal)
    var ready := false
    if not expected_hop.is_finite():
        for i in 600:
            if game.stats.dead or game.player.flying:
                break
            if game.world.is_area_ready(goal, 1) and game.world.is_simulation_active(target.x,target.z):
                ready = true
                break
            await physics_frame
    game.player.frozen = false
    if not ready:
        print("CHAIN timeout de streaming na chegada ", target, " pos=", game.player.global_position)
        return false
    if game.world.get_block(target.x,target.y,target.z) != Ids.AIR \
            or game.world.get_block(target.x,target.y + 1,target.z) != Ids.AIR \
            or not game.world.is_solid(target.x,target.y - 1,target.z):
        print("CHAIN chegada deixou de ser seca/desobstruída ", target)
        return false
    await ticks(16)
    var p: Vector3 = game.player.global_position
    if p.distance_to(goal) > 0.69 or game.player.in_water or not game.player.body.on_floor:
        print("CHAIN desembarque inesperado ", p, " esperado=", goal)
        return false
    return await medium_safe_recovery()

func print_errors(messages: Array[String]) -> bool:
    for message in messages:
        print("CHAIN SAVE ", message)
    return messages.is_empty()


func await_step(label: String, stage: int) -> bool:
    if not result(not game.stats.dead and game.difficulty == chain_difficulty and game.world_id == world_id             and stage == last_verified + 1 and stray_teleports == 0,
            "checkpoint sequencial no mesmo mundo %s: %s" % [chain_mode(), label]):
        return false
    var armed := stage == 7
    var live := JourneySave.live_errors(game, world_id, stage, GARDEN_REGION, armed, 0, chain_difficulty)
    if not result(print_errors(live), "check de vitórias/coletas em memória (%s)" % label):
        return false
    if stage > 0:
        # Confere primeiro o save automático do próprio clique/da vitória,
        # para o checkpoint explícito não mascarar falha de persistência.
        await process_frame
        var automatic := JourneySave.disk_errors(root.get_node("SaveManager"), world_id, stage, GARDEN_REGION, armed, Vector3.INF, 0, chain_difficulty)
        if not result(print_errors(automatic), "evento real já persistiu os registros antes de salvar manualmente (%s)" % label):
            return false
    if not result(game.save_game(), "checkpoint gravado no mesmo manifesto CBT1/v3 (%s)" % label):
        return false
    var disk := JourneySave.disk_errors(root.get_node("SaveManager"), world_id, stage, GARDEN_REGION, armed,
        game.player.global_position, 0, chain_difficulty)
    if not result(print_errors(disk), "check em disco de contagens, IDs e posição (%s)" % label):
        return false
    last_verified = stage
    chain_stage_label = label
    print("CHAIN STAGE ", stage, "/7 | ", label, " | hp=", game.stats.health, " fome=", game.stats.hunger,
        " pos=", game.player.global_position, " elapsed_ms=", Time.get_ticks_msec() - started_msec)
    # Recupere-se no local já vencido, não espere dezenas de segundos
    # num corredor escuro enquanto a arena seguinte já está simulada.
    if stage > 0 and stage < 7:
        return await medium_safe_recovery()
    return true


func usable_boss(key: StringName) -> Node3D:
    var node = game.get(String(key) + "_encounter")
    return node if is_instance_valid(node) else null


func late_altar(key: StringName, frames := 360) -> bool:
    for i in frames:
        var node := usable_boss(key)
        if is_instance_valid(node) and is_instance_valid(node.pedestal) and not node.arena.is_empty()                 and not is_instance_valid(game.mobs.encounter_actor):
            return true
        if game.stats.dead:
            return false
        await physics_frame
    print("CHAIN sem altar ", key, " tema=", game.root_grotto.theme, " pés=", game.player.global_position)
    return false


func challenge_late(key: StringName) -> bool:
    var c := usable_boss(key)
    if not is_instance_valid(c) or not is_instance_valid(c.pedestal) or is_instance_valid(c.boss):
        return false
    var point: Vector3 = c.pedestal.global_position + Vector3.UP * 0.24
    if not result(in_reach(point), "raycast real tem alcance e linha de mira para %s" % String(key)):
        return false
    await use_at(point)
    if not result(is_instance_valid(c.boss) and game.mobs.encounter_actor == c.boss             and not is_instance_valid(c.pedestal), "invocação opcional por RMB: %s" % String(key)):
        return false
    chain_stage_label = "duelo " + String(key)
    return await late.fight(game,key)


func wait_late_reward(key: StringName) -> Node3D:
    var c := usable_boss(key)
    if not is_instance_valid(c):
        return null
    for i in 330:
        var marker: Node3D = c.reward_pedestal
        if is_instance_valid(marker) and not marker.is_queued_for_deletion()                 and not is_instance_valid(game.mobs.encounter_actor):
            return marker
        if game.stats.dead:
            return null
        await physics_frame
    print("CHAIN sem selo pendente em ", key, " pos=", game.player.global_position)
    return null


func collect_late(key: StringName, id: int, stage: int, title: String, path: Array[Vector3i]) -> bool:
    if not result(not game.stats.dead and game.inventory.count_of(id) == 0,
            "sem selo pré-existente após vencer %s" % title):
        return false
    var marker := await wait_late_reward(key)
    if not result(is_instance_valid(marker) and await walk_palace(path),
            "retorna a pé pela passagem seca ao pedestal real de %s" % title):
        return false
    var point: Vector3 = marker.global_position + Vector3.UP * 0.24
    if not result(in_reach(point) and game.inventory.can_add(id, 1),
            "mira e espaço real na mochila para a recompensa de %s" % title):
        return false
    await use_at(point)
    await process_frame
    if not result(game.inventory.count_of(id) == 1 and not is_instance_valid(usable_boss(key).reward_pedestal),
            "coleta por RMB concede exatamente um selo: %s" % title):
        return false
    await use_at(point)
    if not result(game.inventory.count_of(id) == 1, "RMB repetido não duplica o selo de %s" % title):
        return false
    return await await_step(title + " derrotado e selo coletado", stage)


func baron_leg() -> bool:
    if not result(await region_hop("Vitral → corredor dos Lagos", LakeFixture.APPROACH_LAKE.front()),
            "corte somente Vitral→Lagos, fora do duelo"):
        return false
    settings.auto_jump = true
    if not result(await walk_palace(LakeFixture.APPROACH_LAKE.slice(1)) and await late_altar(&"barao")             and await walk_palace(BARAO_ALTAR_APPROACH), "margem original do Barão alcançada a pé na galeria leste"):
        return false
    if not result(await challenge_late(&"barao"), "Barão vencido pelos controles depois da esquiva na água"):
        return false
    return await collect_late(&"barao", Ids.BARAO_SEAL, 4, "Barão", BARAO_RETURN)


func ferrum_leg() -> bool:
    if not result(await region_hop("Barão → corredor das Ferruginosas", RustFixture.RUST_ROUTE.front()),
            "corte somente Lagos→Ferruginosas, fora do duelo"):
        return false
    if not result(await walk_palace(RustFixture.RUST_ROUTE.slice(1)) and await late_altar(&"ferrum")             and await walk_palace(FerrumFixture.TO_ALTAR_APPROACH)             and await walk_palace([FerrumFixture.INSIDE_EDGE,FerrumFixture.FIRST_PLATE]),
            "chega a pé do corredor até o foco e a primeira placa"):
        return false
    if not result(await challenge_late(&"ferrum"), "Ferrúm vencido pelos controles"):
        return false
    return await collect_late(&"ferrum", Ids.FERRUM_SEAL, 5, "Ferrúm", FERRUM_RETURN)


func record_mine_to_grotto() -> bool:
    if not result(last_verified == 1 and hop_log.is_empty() and walked_between_regions == 0
            and stray_teleports == 0 and game.world_id == world_id and game.difficulty == chain_difficulty
            and not game.stats.dead and not game.player.flying
            and chain_region(game.player.global_position) == EXPECTED_REGIONS[1]
            and game.inventory.count_of(Ids.BROCACO_SEAL) == 1
            and game.inventory.count_of(Ids.BROTA_SEAL) == 0,
            "Mina→Raízes a pé no mesmo save, sem corte, Selo do Sino intacto"):
        return false
    walked_between_regions += 1
    return true


func ardelume_leg() -> bool:
    chain_stage_label = "caminhada Ferruginosas → Fornalhas"
    var hops_before := hop_log.size()
    var crossing := FerrumFurnacesInput.new()
    if not result(last_verified == 5 and hops_before == 3 and walked_between_regions == 1 and stray_teleports == 0 \
            and game.inventory.count_of(Ids.FERRUM_SEAL) == 1 and game.inventory.count_of(Ids.ARDELUME_SEAL) == 0 \
            and FERRUM_RETURN.back() == FerrumFurnacesRoute.SEAL_APPROACH,
            "liga a caminhada ao retorno real do selo de Ferrúm no mesmo mundo"):
        return false
    if not result(await crossing.run(self, chain_difficulty == 0) and last_verified == 5 \
            and hop_log.size() == hops_before and stray_teleports == 0 and game.world_id == world_id \
            and game.inventory.count_of(Ids.FERRUM_SEAL) == 1 and game.inventory.count_of(Ids.ARDELUME_SEAL) == 0,
            "Ferruginosas→Fornalhas por Input, sem corte, com 143 passos secos e selo de Ferrúm intacto"):
        return false
    walked_between_regions += 1
    var altar := await late_altar(&"ardelume")
    if not result(altar and usable_boss(&"ardelume").duel_bounds.has_point(game.player.global_position) and await medium_safe_recovery()
            and not is_instance_valid(game.mobs.encounter_actor),
            "chega a pé ao altar de Ardelume, ainda sem invocar o chefe"):
        return false
    if not result(await challenge_late(&"ardelume"), "Ardelume vencido pelos controles"):
        return false
    return await collect_late(&"ardelume", Ids.ARDELUME_SEAL, 6, "Ardelume", ARDELUME_RETURN)


func opening_without_spend() -> bool:
    # O teste isolado de Odran permite semear os seis registros. Neste
    # driver eles vieram do próprio percurso, que já conferiu seis saves.
    var bag: Array = game.inventory.serialize()
    var focus := marker_node().global_position + Vector3.UP * 0.25
    if not result(last_verified == 6 and RitualProgress.mask(game.meta) == 63 and not already_started()
            and not palace_restored() and palace_marker() == null and palace_empty() and in_reach(focus),
            "os seis registros desta jornada real só liberam o segundo altar após o rito voluntário"):
        return false
    await use_at(focus)
    await process_frame
    return result(already_started() and RitualProgress.is_armed(disk_meta(), GARDEN_REGION)
        and opening_events == [GARDEN_REGION] and game.inventory.serialize() == bag and palace_empty(),
        "RMB no rito arma o mesmo Jardim sem consumir selos ou invocar Odran automaticamente")


func duel_chain_odran() -> bool:
    # Pacífico ainda força um controle positivo dentro da coroa e prova a
    # abertura e o bloqueio. No Normal não planta o jogador sob dois ataques.
    if chain_difficulty != 2:
        return await late.fight(game, &"odran")
    var actor := palace_actor()
    if not is_instance_valid(actor) or actor != game.mobs.encounter_actor:
        return false
    var observed := {"wins": 0}
    actor.defeated.connect(func() -> void: observed.wins += 1)
    var pilot := NormalOdran.new()
    var verify_travel := func() -> bool:
        return stray_teleports == 0 and game.world_id == world_id and hop_log.size() == CUT_AFTER.size()
    return await pilot.fight(self, actor, GARDEN_REGION, feet(ENDING_STRIKE), verify_travel) \
        and observed.wins == 1 and warn_samples.size() > 0 and ring_steps > 0 and ring_valid


func odran_leg() -> bool:
    if not result(await region_hop("Ardelume → corredor do Jardim", GARDEN_ROUTE.front()),
            "último corte termina no corredor antes do Jardim, não no altar"):
        return false
    connect_chain_palace()
    if not result(await walk_garden() and await wait_garden_state(true) and RitualProgress.mask(game.meta) == 63,
            "chega ao ritual a pé com as seis coletas legítimas no mesmo save"):
        return false
    fixed_trophy_counts = palace_trophy_counts(game.inventory)
    if not await opening_without_spend():
        return false
    if not result(print_errors(JourneySave.live_errors(game,world_id,6,GARDEN_REGION,true,0,chain_difficulty))             and print_errors(JourneySave.disk_errors(root.get_node("SaveManager"),world_id,6,GARDEN_REGION,true,Vector3.INF,0,chain_difficulty)),
            "ritual armado em memória/disco pelos seis registros reais, sem gastar coleção"):
        return false
    if not result(await walk_palace(TO_PALACE_ALTAR) and await wait_palace_pedestal() and palace_empty()             and not palace_restored(), "contorna o rito e caminha até o altar leste, voluntário"):
        return false
    var focus := palace_marker().global_position + Vector3.UP * 0.24
    if not result(in_reach(focus), "linha de mira real ao altar leste"):
        return false
    odran.child_entered_tree.connect(on_boss_node_entered)
    await use_at(focus)
    if not result(is_instance_valid(palace_actor()) and game.mobs.encounter_actor == palace_actor(),
            "só o clique no altar leste invoca Odran"):
        return false
    chain_stage_label = "duelo Odran"
    if not result(await duel_chain_odran() and await wait_palace_restored(),
            "Odran vencido por Input; queda termina e o pórtico reaparece"):
        return false
    if not result(palace_trophy_counts(game.inventory) == fixed_trophy_counts, "os seis troféus continuam todos na mochila"):
        return false
    if not await await_step("Odran vencido e Palácio restaurado", 7):
        return false
    var before := JourneySave.snapshot(game)
    var geometry := marker_mesh_parts()
    var pos: Vector3 = game.player.global_position
    if not result(await reopen_scene(), "fecha pelo menu e reabre o mesmo save após os sete chefes"):
        return false
    attach_chain_player()
    connect_chain_palace()
    if not result(game.player.global_position.distance_to(pos) < 0.56 and await wait_palace_restored(),
            "posição salva restaurada, pórtico visível e sem respawn de Odran/altar"):
        return false
    if not result(not geometry.is_empty() and marker_mesh_parts() == geometry and opening_events == [GARDEN_REGION]             and palace_trophy_counts(game.inventory) == fixed_trophy_counts and no_actors(),
            "pórtico idêntico e único, ritual sem repetição, sem novos atores ou consumo"):
        return false
    return result(print_errors(JourneySave.transition_errors(before,JourneySave.snapshot(game),true))             and print_errors(JourneySave.live_errors(game,world_id,7,GARDEN_REGION,true,0,chain_difficulty))             and print_errors(JourneySave.disk_errors(root.get_node("SaveManager"),world_id,7,GARDEN_REGION,true,pos,0,chain_difficulty)),
            "após reabrir, chefes, selos, ritual e vitória persistiram juntos no mesmo save")


func chain_mode() -> String:
    return Ids.DIFFICULTY_NAMES[chain_difficulty]


func full_chain() -> void:
    if not result(await create_chain_world(), "abre um mundo descartável Sobrevivência/%s, seed 1557406479" % chain_mode()):
        return
    late = Late.new(self)
    started_msec = Time.get_ticks_msec()
    chain_stage_label = "chegada ao patamar da Mina"
    settings.auto_jump = true
    if not await await_step("nenhum chefe ou selo anterior",0):
        return
    if not result(await Early.run(self) and last_verified == 3, "Mina, Dona e Vitral vencidos e os três primeiros selos coletados"):
        return
    if not await baron_leg() or not await ferrum_leg() or not await ardelume_leg() or not await odran_leg():
        return
    completed_chain = result(hop_log.size() == CUT_AFTER.size() and walked_between_regions == 2 and stray_teleports == 0
        and deaths == 0 and last_verified == 7,
        "sete chefes, seis selos, quatro cortes, duas ligações a pé sem teleporte interno/voo/morte")


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    chain_difficulty = 0 if "--pacifico" in OS.get_cmdline_user_args() else 2
    await full_chain()
    stop_motion()
    for action in ["attack","use","sprint","jump","crouch"]:
        Input.action_release(action)
    result(completed_chain, "execução chegou às sete vitórias e reabertura; nenhum retorno silencioso")
    print("CHAIN COMPLETE ", completed_chain, " stage=", last_verified," hops=",hop_log.size()," deaths=",deaths,
        " stray=",stray_teleports," walked=",walked_between_regions," elapsed_ms=",Time.get_ticks_msec()-started_msec," failures=",failures)
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    quit(int(failures != 0))
