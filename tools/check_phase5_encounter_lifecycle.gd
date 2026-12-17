extends "res://tools/check_brocaco.gd"
## Percurso de estado, não de navegação. Um único mundo novo de sobrevivência.
## Teleporte posiciona o foco para estressar sinais síncronos e streaming.
## O driver de jornada cobre, separadamente, as lutas completas a pé.
const BROTA_REGION := Vector2i(-2, 3)
const RUST_REGION := Vector2i(-2, 4)
const BROTA_ENTRY := Vector3i(-208, 15, 438)
const RUST_ENTRY := Vector3i(-195, 10, 568)
const OTHER_ROOT_ENTRY := Vector3i(59, 6, 440)
const OTHER_ROOT_REGION := Vector2i(0, 3)

var brota
var ambient
var impacts := 0
var visible_impact := false
var impact_id := 0
var warning_id := 0
var death_transitions := 0
var reentrant_owner_id := 0
var scene_logger := RunLogger.new()


class RunLogger extends Logger:
    var error_count := 0
    var guard := Mutex.new()

    func _log_error(_function: String, _file: String, _line: int, _code: String,
            _rationale: String, _editor_notify: bool, error_type: int,
            _script_backtraces: Array[ScriptBacktrace]) -> void:
        if error_type != Logger.ERROR_TYPE_WARNING:
            guard.lock()
            error_count += 1
            guard.unlock()

    func count_errors() -> int:
        guard.lock()
        var count := error_count
        guard.unlock()
        return count


func no_actor() -> bool:
    return not is_instance_valid(game.mobs.encounter_actor)


func no_brota() -> bool:
    return not is_instance_valid(brota.boss) and not is_instance_valid(brota.marker) \
        and not is_instance_valid(brota.reward_pedestal) \
        and not is_instance_valid(brota.warning) and not is_instance_valid(brota.eruption) \
        and brota._eruption_tween == null and brota.arena.is_empty()


func enter(cell: Vector3i, ready: Callable) -> bool:
    game.player.frozen = true
    game.player.teleport(feet(cell))
    var loaded := await wait_for(ready)
    game.player.frozen = false
    return loaded


func wait_for(ready: Callable, deadline := 1800) -> bool:
    for i in deadline:
        if ready.call():
            return true
        await physics_frame
    return false


func aim_selects(actor: Node3D) -> bool:
    var eye: Vector3 = game.player.eye_position()
    var aim := eye.direction_to(actor.global_position + Vector3.UP * 1.1)
    var wall: Dictionary = game.world.raycast(eye, aim, game.interaction.REACH)
    var hit: Dictionary = game.mobs.raycast_mob(eye, aim, float(wall.get("dist", game.interaction.REACH)))
    return hit.get("mob") == actor


func ready_brota() -> bool:
    return game.world.is_simulation_active(BROTA_ENTRY.x, BROTA_ENTRY.z) \
        and ambient.region == BROTA_REGION and ambient.theme == &"roots" and not brota.arena.is_empty()


func ready_rust() -> bool:
    return game.world.is_simulation_active(RUST_ENTRY.x, RUST_ENTRY.z) \
        and ambient.region == RUST_REGION and ambient.theme == &"rust" \
        and ambient.local_name() == "Galerias Ferruginosas"


func summon_brota() -> bool:
    if not is_instance_valid(brota.marker):
        return false
    var lane: Vector3i = brota.arena.pedestal + Vector3i(2, 0, -2)
    await stand(feet(lane))
    var target: Vector3 = brota.marker.global_position + Vector3.UP * 0.10
    await click_at(target)
    return is_instance_valid(brota.boss) and game.mobs.encounter_actor == brota.boss


func to_rust_on_impact(_point: Vector3, _radius: float) -> void:
    impacts += 1
    visible_impact = is_instance_valid(brota.eruption) and brota.eruption.visible \
        and not brota.warning.visible and brota._eruption_tween != null and brota._eruption_tween.is_running()
    if visible_impact:
        impact_id = brota.eruption.get_instance_id()
    game.player.frozen = true
    game.player.teleport(feet(RUST_ENTRY))


func grab_seal(cell: Vector3i) -> bool:
    # O pedestal é o de produção; o teleporte só prepara a distância do clique.
    await approach_and_click(cell)
    return status() == "claimed" and game.inventory.count_of(Ids.BROCACO_SEAL) == 1


func brota_recorded(meta: Dictionary) -> bool:
    return bool(meta.get("dona_brota", {}).get("%d,%d" % [BROTA_REGION.x, BROTA_REGION.y], false))


func check_mode() -> bool:
    return int(game.meta.get("mode", -1)) == Ids.MODE_SURVIVAL and not game.creative and not game.player.flying \
        and root.get_node("SaveManager").chunk_format(game.meta) == 1


func tested(ok: bool, title: String) -> bool:
    verify(ok, title)
    return ok


func brota_chunks_active(bounds: AABB) -> bool:
    for x: float in [bounds.position.x, bounds.end.x - 0.25]:
        for z: float in [bounds.position.z, bounds.end.z - 0.25]:
            if not game.world.is_simulation_active(floori(x), floori(z)):
                return false
    return true


func watch_mine_death(next: StringName, position_in_grotto: Vector3) -> void:
    if next != &"dead":
        return
    death_transitions += 1
    game.player.teleport(position_in_grotto)
    if not is_instance_valid(brota.marker):
        return
    var eye: Vector3 = game.player.eye_position()
    var direction := eye.direction_to(brota.marker.global_position + Vector3.UP * 0.10)
    var reach: float = game.interaction.REACH
    var target: Dictionary = game.world.raycast(eye, direction, reach)
    # A mesma consulta usada pelo clique, só que dentro desta emissão.
    if brota.use_in_view(eye, direction, reach, target) and is_instance_valid(brota.boss):
        reentrant_owner_id = brota.boss.get_instance_id()


func watch_death(next: StringName) -> void:
    if next == &"dead":
        death_transitions += 1
        game.player.teleport(feet(OTHER_ROOT_ENTRY))


func finish() -> void:
    if current_scene != null:
        current_scene.queue_free()
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    OS.remove_logger(scene_logger)
    verify(scene_logger.count_errors() == 0,
        "cena, sinais e descarte sem erros do motor (%d)" % scene_logger.count_errors())
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME e XDG_CONFIG_HOME novos sob /tmp.")
        quit(1)
        return

    OS.add_logger(scene_logger)
    var test_reentrant_death := "--reentrant-death" in OS.get_cmdline_user_args()
    var save = root.get_node("SaveManager")
    id = save.create_world("Ciclo fase 5 QA", SEED, Ids.MODE_SURVIVAL, 0, 8 if test_reentrant_death else 4)
    var layout := Mine.encounter_layout(SEED, REGION)
    var map := Plan.generate(SEED, REGION)
    var entry: Vector3i = layout.entry
    var initial := feet(entry)
    var meta: Dictionary = save.load_meta(id)
    meta["player"] = {"pos": [initial.x, initial.y, initial.z], "flying": false}
    if not tested(not id.is_empty() and save.save_meta(id, meta) and await open_world() and check_mode(),
            "mundo único descartável em sobrevivência CBT1, sem voo"):
        await finish()
        return
    brota = game.dona_brota_encounter
    ambient = game.root_grotto
    var mine = game.mine_encounter
    var key_room: int = map.roles.find(Plan.KEY)
    if not tested(await visit_rooms(map, entry, room_route(map, 0, key_room, Plan.OPEN), 2.0),
            "chega ao pedestal da chave usando a cena e o terreno reais"):
        await finish()
        return
    var key_model := Vector3(layout.key) + Vector3(0.5, 0.27, 0.5)
    await click_at(key_model)
    if not tested(mine._key_found(REGION), "clique normal recolhe chave e habilita Brocaço"):
        await finish()
        return

    var center: Vector3i = layout.arena
    var mine_lane := center + Vector3i(0, 0, 3)
    var mine_chunk := Vector2i(center.x >> 4, center.z >> 4)
    await stand(feet(mine_lane))
    var drill = mine.boss
    if not tested(is_instance_valid(drill) and game.mobs.encounter_actor == drill and aim_selects(drill)
            and game.world.contacts.locations.has(drill.body) and no_brota(),
            "Brocaço é o único combatente na mira e nos contatos; Gruta inativa"):
        await finish()
        return
    var drill_id: int = drill.get_instance_id()
    var drill_body: RefCounted = drill.body
    if not tested(await enter(BROTA_ENTRY, ready_brota), "salão das Raízes fica apto no mesmo mundo após troca rápida"):
        await finish()
        return
    await ticks(2) # queue_free é drenado após a emissão, não no mesmo sinal.
    verify(no_actor() and not is_instance_id_valid(drill_id) and not game.world.contacts.locations.has(drill_body),
        "retirada durante luta libera slot, nó e contato do Brocaço")
    if not tested(await summon_brota(), "pedestal da Gruta assume o mesmo slot de mira sem herdar Brocaço"):
        await finish()
        return
    var plant = brota.boss
    var plant_id: int = plant.get_instance_id()
    var plant_body: RefCounted = plant.body
    var lane: Vector3 = game.player.global_position
    var brota_bounds: AABB = brota.arena.bounds
    if not tested(await wait_for(func() -> bool: return is_instance_valid(brota.warning) and brota.warning.visible, 180),
            "Dona Brota mostra aviso de chão via ciclo nativo"):
        await finish()
        return

    warning_id = brota.warning.get_instance_id()
    verify(aim_selects(plant) and game.world.contacts.locations.has(plant_body),
        "Dona Brota é selecionável e tem contato somente durante o duelo")
    game.player.frozen = true
    var outside := Vector3(lane.x, lane.y, brota.arena.bounds.position.z - 0.4)
    game.player.teleport(outside)
    verify(brota.boss == plant and game.mobs.encounter_actor == plant and not brota.warning.visible
        and not plant.is_physics_processing() and not game.world.contacts.locations.has(plant_body)
        and not aim_selects(plant),
        "fora dos limites mas na Gruta suspende o mesmo ator, sem aviso, colisão ou alvo na mira")
    game.player.teleport(lane)
    game.player.frozen = false
    if not tested(await wait_for(func() -> bool: return brota.warning.visible, 180)
            and brota.warning.get_instance_id() == warning_id and brota.boss == plant,
            "reentrada no duelo reativa o mesmo ator e reutiliza a malha de aviso"):
        await finish()
        return

    # Chama uma troca de região dentro da notificação de impacto. A malha
    # precisa ter sido mostrada, mas então golpe, nó, contato e Tween somem.
    var health: float = game.stats.health
    plant.eruption_at.connect(to_rust_on_impact, CONNECT_ONE_SHOT)
    if not tested(await wait_for(ready_rust), "impacto reentrante transfere o foco para Ferruginosas"):
        await finish()
        return
    game.player.frozen = false
    verify(impacts == 1 and visible_impact and no_brota() and no_actor()
        and not is_instance_id_valid(plant_id) and not is_instance_id_valid(warning_id)
        and not is_instance_id_valid(impact_id) and not game.world.contacts.locations.has(plant_body)
        and is_equal_approx(game.stats.health, health),
        "saída dentro do sinal elimina aviso/erupção/Tween sem golpe tardio ou contato órfão")
    verify(await wait_for(func() -> bool: return not game.world.chunks.has(mine_chunk), 360),
        "streaming real descartou o chunk da primeira arena (sem remover chunks no teste)")
    verify(status().is_empty() and not brota_recorded(game.meta) and ambient.views.size() > 0,
        "Ferruginosas não instala duelo nem inventa vitória dos encontros interrompidos")

    if not tested(await enter(mine_lane, func() -> bool: return is_instance_valid(mine.boss)),
            "volta à mina refaz só o Brocaço que ainda não foi derrotado"):
        await finish()
        return
    drill = mine.boss
    verify(drill.get_instance_id() != drill_id and game.mobs.encounter_actor == drill and no_brota(),
        "novo ator pertence apenas à mina, não reutiliza o anterior")

    # Usar hurt para disparar os eventos de vitória sem duplicar os scripts
    # de combate da jornada. Não escreve HP, saves ou estados de progressão.
    if test_reentrant_death:
        if not tested(await wait_for(brota_chunks_active.bind(brota_bounds)),
                "duas arenas geradas ficam quentes para a troca síncrona real"):
            await finish()
            return
        drill.phase_changed.connect(watch_mine_death.bind(lane))
    drill.hurt(1000.0, game.player.global_position)
    if test_reentrant_death:
        verify(death_transitions == 1 and game.player.global_position.distance_to(lane) < 0.05
            and is_instance_valid(brota.boss) and brota.boss.get_instance_id() == reentrant_owner_id
            and game.mobs.encounter_actor == brota.boss and aim_selects(brota.boss),
            "morte do Brocaço não apaga novo dono ativado por mira real na Gruta no mesmo sinal")
    else:
        verify(no_actor(), "vitória da mina libera o slot de mira")
    if not tested(status() == "pending" and await grab_seal(layout.treasure),
            "vitória da mina é registrada e o pedestal concede um único selo"):
        await finish()
        return
    if not tested(await enter(BROTA_ENTRY, ready_brota) and await summon_brota(),
            "retorna à Gruta com ator novo após cancelar o ataque anterior"):
        await finish()
        return
    plant = brota.boss
    verify(plant.get_instance_id() != plant_id and game.inventory.count_of(Ids.BROCACO_SEAL) == 1,
        "segunda invocação não afeta o inventário ou a vitória independente da mina")

    if test_reentrant_death:
        # A fase é notificada antes de damaged/defeated; a troca é
        # síncrona como o teste de impacto, não uma alteração no estado.
        plant.phase_changed.connect(watch_death)
    plant.hurt(1000.0, game.player.global_position)
    var released := no_actor()
    await process_frame
    var victories: Dictionary = save.load_meta(id)
    verify(brota_recorded(victories) and victories.get("brocaco", {}).get(MINE_ID) == "claimed" and released,
        "cada vitória e o selo são gravados separadamente no mesmo manifesto")
    if test_reentrant_death:
        verify(death_transitions == 2 and game.player.global_position.distance_to(feet(OTHER_ROOT_ENTRY)) < 0.05
            and brota._region == OTHER_ROOT_REGION and not victories.get("dona_brota", {}).has("0,3"),
            "troca síncrona para outra Gruta não grava a vitória na região de chegada")
    if not tested(await enter(RUST_ENTRY, ready_rust) and no_brota() and no_actor() and game.save_game(),
            "lotes das Ferruginosas ativos, nenhum chefe ou efeito no ponto salvo"):
        await finish()
        return
    var old_scene_id: int = game.get_instance_id()
    if not tested(await reopen() and check_mode(), "o mesmo save de sobrevivência reabre após fechar a cena"):
        await finish()
        return
    brota = game.dona_brota_encounter
    ambient = game.root_grotto
    mine = game.mine_encounter
    verify(not is_instance_id_valid(old_scene_id) and await wait_for(ready_rust)
        and no_brota() and no_actor() and brota_recorded(game.meta) and status() == "claimed"
        and game.inventory.count_of(Ids.BROCACO_SEAL) == 1,
        "reload mantém ambos os registros e um selo, sem restaurar combate ou efeitos")
    await finish()
