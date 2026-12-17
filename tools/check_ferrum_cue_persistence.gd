extends "res://tools/check_ferrum_seal_scene.gd"
## Execute base e candidato com XDG_DATA_HOME/XDG_CONFIG_HOME novos em
## /tmp/p5-ferrumcue-save.XXXXXX/{data,config}; compare as linhas FERRUM_CUE_*.
## Normal: entrada, luta e coleta pelo input. --legacy: vitória v3 pré-Lagos.
## --cancel: teleporte somente para injetar a saída na janela/sinal desejados.
const CueSaves = preload("res://scripts/core/save_manager.gd")
const CueBoss = preload("res://scripts/entities/ferrum_boss.gd")
const CANCEL_ARRIVAL := Vector3(-194.5, 10.02, 568.5)
const CANCEL_EXIT := Vector3(-194.5, 74.0, 568.5)
const OTHER_FLAGS := ["brocaco", "dona_brota", "dona_brota_seal", "vitral", "vitral_seal",
    "barao", "barao_seal", "ardelume", "ardelume_seal", "odran_ritual", "odran_victory"]

var cancelled_impacts := 0
var on_plate_before_exit := false


func _vec(p: Vector3) -> Array:
    return [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)]


func _points(points) -> Array:
    var out: Array = []
    for p: Vector3 in points:
        out.append(_vec(p))
    return out


func _keyset(values: Dictionary) -> Array:
    var keys := values.keys()
    keys.sort()
    return keys


func _persisted(meta: Dictionary) -> Dictionary:
    var stray: Array = []
    for key: String in OTHER_FLAGS:
        if meta.has(key):
            stray.append(key)
    return {"meta_keys": _keyset(meta), "player_keys": _keyset(meta.get("player", {})),
        "version": int(meta.get("version", 0)), "format": CueSaves.chunk_format(meta),
        "caves": int(meta.get("cave_layout", 0)), "lake_present": meta.has("silent_lakes_layout"),
        "lakes": int(meta.get("silent_lakes_layout", 0)), "foreign_flags": stray,
        "trial": meta.has("cbt2_trial") or meta.has("chunk_format"), "wins": meta.get("ferrum", {}),
        "seal_flag": stamp(meta), "seal_count": saved_seal_amount(meta),
        "wins_stat": int(meta.get("statistics", {}).get("Chefes derrotados", 0))}


func _arena_signature() -> void:
    var a: Dictionary = encounter.arena
    var b: AABB = a.bounds
    print("FERRUM_CUE_ARENA ", JSON.stringify({"seed": SEED, "region": [FERRUM_REGION.x, FERRUM_REGION.y],
        "boss": _vec(a.boss), "pedestal": _vec(a.pedestal), "approach": _vec(a.approach), "radius": a.radius,
        "min": _vec(b.position), "size": _vec(b.size), "strikes": _points(a.strikes),
        "attacks": _points(a.attack_positions)}, "", true))


func _fingerprints() -> Array:
    var path: String = root.get_node("SaveManager").world_path(world_id)
    return [FileAccess.get_sha256(path.path_join("world.json")), FileAccess.get_sha256(path.path_join("world.json.bak"))]


func fight_for_magnetite() -> bool:
    if await wait_ferrum():
        _arena_signature()
    return await super.fight_for_magnetite()


func _summon_for_cancel() -> Node3D:
    game.player.teleport(CANCEL_ARRIVAL)
    if not await wait_ferrum():
        return null
    var altar: Vector3 = encounter.pedestal.global_position
    var inside: Vector3 = (altar - encounter.arena.approach) * Vector3(1.0, 0.0, 1.0)
    game.player.teleport(altar + inside.normalized() * 0.65 + Vector3.UP * 0.02)
    await use_at(altar + Vector3.UP * 0.25)
    var actor := active_boss()
    return actor if is_instance_valid(actor) and game.mobs.encounter_actor == actor else null


func _wait_visible(actor: Node3D) -> bool:
    for _frame in 180:
        if not is_instance_valid(actor):
            return false
        if actor.phase == &"windup" and warning_visible():
            return true
        await physics_frame
    return false


func _cleared(actor: Variant) -> bool:
    return not is_instance_valid(actor) and game.mobs.encounter_actor == null and not is_instance_valid(encounter.warning) \
        and not encounter._interior and not is_instance_valid(encounter.pedestal)


func _exit_at_impact(index: int, point: Vector3, radius: float) -> void:
    cancelled_impacts += 1
    on_plate_before_exit = planar(game.player.global_position, point) < radius \
        and absf(game.player.global_position.y - point.y) < CueBoss.PULSE_HEIGHT
    print("FERRUM_CUE_EXIT_AT ", JSON.stringify([index, _vec(point), radius, on_plate_before_exit]))
    game.player.teleport(CANCEL_EXIT)


func _cancel() -> void:
    var saves: Node = root.get_node("SaveManager")
    world_id = saves.create_world("QA Ferrum avisos cancelados", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if not result(not world_id.is_empty(), "cria mundo descartável para cancelamentos"):
        return
    var meta: Dictionary = saves.load_meta(world_id)
    meta["player"] = {"pos": [CANCEL_ARRIVAL.x, CANCEL_ARRIVAL.y, CANCEL_ARRIVAL.z], "flying": false}
    if not result(saves.save_meta(world_id, meta) and await open_scene(), "abre galeria natural para testar saída"):
        return
    attach_reward_scene()
    if not result(await wait_ferrum() and game.save_game() and game.save_game(), "estabiliza manifesto e .bak antes de testar"):
        return
    _arena_signature()
    var before := _fingerprints()
    var before_meta := _persisted(saves.load_meta(world_id))
    var actor := await _summon_for_cancel()
    if not result(is_instance_valid(actor) and await _wait_visible(actor), "placas visíveis na preparação por input do altar"):
        return
    print("FERRUM_CUE_RULES ", JSON.stringify({"points": _points(actor._pattern), "windup": actor._duration,
        "spacing": CueBoss.PULSE_SPACING, "tail": CueBoss.LAST_PULSE_TAIL, "exposed": CueBoss.EXPOSED_TIME,
        "radius": actor._radius, "height": CueBoss.PULSE_HEIGHT, "damage": CueBoss.PULSE_DAMAGE,
        "knockback": CueBoss.PULSE_KNOCKBACK, "hp": actor.hp}, "", true))
    actor.impact_at.connect(_exit_at_impact)
    var prior_hits := player_hurt_events
    game.player.teleport(CANCEL_EXIT)
    await ticks(3)
    if not result(_cleared(actor) and player_hurt_events == prior_hits and cancelled_impacts == 0,
            "saída durante a preparação retira placas, ator e ameaça sem emitir impacto"):
        return
    if not result(_fingerprints() == before and _persisted(saves.load_meta(world_id)) == before_meta,
            "cancelamento no aviso não regrava primário ou .bak"):
        return
    actor = await _summon_for_cancel()
    if not result(is_instance_valid(actor) and await _wait_visible(actor), "novo clique reinicia duelo sem restabelecer o anterior"):
        return
    actor.impact_at.connect(_exit_at_impact)
    game.player.teleport(actor._pattern[0] + Vector3.UP * 0.01)
    for _frame in 180:
        if cancelled_impacts > 0:
            break
        await physics_frame
    await ticks(3)
    result(cancelled_impacts == 1 and on_plate_before_exit and _cleared(actor) and player_hurt_events == prior_hits,
        "saída no primeiro sinal de impacto, com os pés dentro da placa, evita dano tardio")
    var after := _persisted(saves.load_meta(world_id))
    result(before_meta == after and _fingerprints() == before and after.wins.is_empty() and not after.seal_flag
        and after.seal_count == 0 and not won(game.meta) and not stamp(game.meta) and amount_seals() == 0
        and int(game.action_stats.get("Chefes derrotados", 0)) == 0 and not encounter._queued_save,
        "cancelamento não altera progresso/inventário vivo nem grava vitória, selo ou estatística")
    print("FERRUM_CUE_CANCEL ", JSON.stringify(after, "", true))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-ferrumcue-save.") or not data.ends_with("/data") \
            or config != data.trim_suffix("/data") + "/config" or not user.begins_with(data + "/"):
        printerr("Use o perfil descartável indicado no início desta fixture.")
        quit(1)
        return
    settings = root.get_node("Settings")
    var args := OS.get_cmdline_user_args()
    var legacy := "--legacy" in args
    if "--cancel" in args:
        await _cancel()
    else:
        await run_magnetite(legacy)
        result(claim_cycle_seen and opened_collected and (legacy or opened_pending),
            "o cenário percorreu a coleta e as reaberturas obrigatórias")
        if failures == 0 and is_instance_valid(game):
            var persisted := _persisted(root.get_node("SaveManager").load_meta(world_id))
            result(persisted.version == 3 and persisted.format == 1 and persisted.caves == 2 and not persisted.trial
                and persisted.lake_present == not legacy and persisted.lakes == int(not legacy)
                and persisted.wins == {"-2,4": true} and persisted.seal_flag and persisted.seal_count == 1
                and persisted.wins_stat == int(not legacy) and persisted.foreign_flags.is_empty(),
                "v3 preserva somente a vitória regional e a coleta, sem flag/estatística de outro encontro")
            print("FERRUM_CUE_SAVE ", JSON.stringify(persisted, "", true))
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("ferrum_cue_persistence: %d falhas" % failures)
    quit(int(failures != 0))
