extends "res://tools/check_ardelume_seal_scene.gd"
## Execute base e candidato com XDG_DATA_HOME/XDG_CONFIG_HOME novos em
## /tmp/p5-ardelumen-save.XXXXXX/{data,config}; compare as linhas ARDELUME_CUE_*.
## Normal: entrada, luta e coleta pelo input. --legacy: vitória v3 pré-Lagos.
## --cancel: teleporte somente para injetar a saída na janela/sinal desejados.
const CueSaves = preload("res://scripts/core/save_manager.gd")
const CueBoss = preload("res://scripts/entities/ardelume_boss.gd")
const CANCEL_ARRIVAL := Vector3(-89.5, 14.02, 560.5)
const CANCEL_EXIT := Vector3(-89.5, 78.0, 560.5)
const OTHER_FLAGS := ["brocaco", "dona_brota", "dona_brota_seal", "vitral", "vitral_seal",
    "barao", "barao_seal", "ferrum", "ferrum_seal", "odran_ritual", "odran_victory"]

var cancelled_impacts := 0
var under_crest := false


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
        "trial": meta.has("cbt2_trial") or meta.has("chunk_format"), "wins": meta.get("ardelume", {}),
        "seal_flag": stamp(meta), "seal_count": saved_seal_amount(meta),
        "wins_stat": int(meta.get("statistics", {}).get("Chefes derrotados", 0))}


func _arena_signature() -> void:
    var a: Dictionary = encounter.arena
    var b: AABB = a.bounds
    print("ARDELUME_CUE_ARENA ", JSON.stringify({"seed": SEED, "region": [ARD_REGION.x, ARD_REGION.y],
        "boss": _vec(a.boss), "pedestal": _vec(a.pedestal), "approach": _vec(a.approach),
        "min": _vec(b.position), "size": _vec(b.size), "fan_axis": _vec(a.fan_axis),
        "range": a.fan_range, "half_angle": a.fan_half_angle, "exits": _points(a.exit_positions),
        "attacks": _points(a.attack_positions)}, "", true))


func _fingerprints() -> Array:
    var path: String = root.get_node("SaveManager").world_path(world_id)
    return [FileAccess.get_sha256(path.path_join("world.json")), FileAccess.get_sha256(path.path_join("world.json.bak"))]


func fight_for_brasa() -> bool:
    if await wait_ardelume(true):
        _arena_signature()
    return await super.fight_for_brasa()


func _summon_for_cancel() -> Node3D:
    game.player.teleport(CANCEL_ARRIVAL)
    if not await wait_ardelume(true):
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
        if actor.phase == &"windup" and is_instance_valid(encounter.warning) \
                and encounter.warning.is_visible_in_tree():
            return true
        await physics_frame
    return false


func _cleared(actor: Variant) -> bool:
    return not is_instance_valid(actor) and game.mobs.encounter_actor == null and not is_instance_valid(encounter.warning) \
        and not encounter._interior and not is_instance_valid(encounter.pedestal)


func _exit_at_crest(origin: Vector3, axis: Vector3, inner: float, outer: float,
        half_angle: float, _progress: float) -> void:
    var at: Vector3 = game.player.global_position
    var flat := Vector3(at.x - origin.x, 0.0, at.z - origin.z)
    var radius := flat.length()
    if radius < inner or radius > outer or flat.dot(axis) < radius * cos(half_angle):
        return
    cancelled_impacts += 1
    under_crest = at.y >= origin.y - CueBoss.FLOOR_BELOW and at.y <= origin.y + CueBoss.FLOOR_ABOVE
    print("ARDELUME_CUE_EXIT_AT ", JSON.stringify([_vec(origin), _vec(axis), snappedf(inner, 0.0001),
        snappedf(outer, 0.0001), under_crest]))
    game.player.teleport(CANCEL_EXIT)


func _cancel() -> void:
    var saves: Node = root.get_node("SaveManager")
    world_id = saves.create_world("QA Ardelume aviso cancelado", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if not result(not world_id.is_empty(), "cria mundo descartável para cancelamentos"):
        return
    var meta: Dictionary = saves.load_meta(world_id)
    meta["player"] = {"pos": [CANCEL_ARRIVAL.x, CANCEL_ARRIVAL.y, CANCEL_ARRIVAL.z], "flying": false}
    if not result(saves.save_meta(world_id, meta) and await open_scene(), "abre galeria natural para testar saída"):
        return
    attach_reward_scene()
    if not result(await wait_ardelume(true) and game.save_game() and game.save_game(), "estabiliza manifesto e .bak antes de testar"):
        return
    _arena_signature()
    var before := _fingerprints()
    var terrain_before := ard_terrain(REWARD_WATCH)
    var before_meta := _persisted(saves.load_meta(world_id))
    var actor := await _summon_for_cancel()
    if not result(is_instance_valid(actor) and await _wait_visible(actor), "aviso de leque visível na preparação por input do altar"):
        return
    print("ARDELUME_CUE_RULES ", JSON.stringify({"origin": _vec(actor._fan_origin),
        "axis": _vec(actor._fan_axis), "reach": actor._reach, "angle": actor._half_angle,
        "windup": CueBoss.WINDUP_TIME, "speed": CueBoss.FRONT_SPEED, "width": CueBoss.FRONT_WIDTH,
        "exposed": CueBoss.EXPOSED_TIME, "height": CueBoss.FLOOR_ABOVE, "damage": CueBoss.SWEEP_DAMAGE,
        "knockback": CueBoss.SWEEP_KNOCKBACK, "hp": actor.hp}, "", true))
    actor.sweep_advanced.connect(_exit_at_crest)
    var prior_hits := player_hurt_events
    game.player.teleport(CANCEL_EXIT)
    await ticks(3)
    if not result(_cleared(actor) and player_hurt_events == prior_hits and cancelled_impacts == 0,
            "saída durante a preparação retira leque, ator e ameaça sem emitir impacto"):
        return
    if not result(_fingerprints() == before and _persisted(saves.load_meta(world_id)) == before_meta,
            "cancelamento no aviso não regrava primário ou .bak"):
        return
    actor = await _summon_for_cancel()
    if not result(is_instance_valid(actor) and await _wait_visible(actor), "novo clique reinicia duelo sem restabelecer o anterior"):
        return
    actor.sweep_advanced.connect(_exit_at_crest)
    var crossing: Vector3 = actor._fan_origin + actor._fan_axis * 2.3 + Vector3.UP * 0.01
    game.player.teleport(crossing)
    for _frame in 180:
        if cancelled_impacts > 0:
            break
        await physics_frame
    await ticks(3)
    result(cancelled_impacts == 1 and under_crest and _cleared(actor) and player_hurt_events == prior_hits,
        "saída síncrona no avanço que alcançaria os pés evita dano tardio")
    result(terrain_before.size() == 486 and ard_terrain(REWARD_WATCH) == terrain_before,
        "cancelamentos preservam os 486 voxels da arena")
    var after := _persisted(saves.load_meta(world_id))
    result(before_meta == after and _fingerprints() == before and after.wins.is_empty() and not after.seal_flag
        and after.seal_count == 0 and not won(game.meta) and not stamp(game.meta) and amount_seals() == 0
        and int(game.action_stats.get("Chefes derrotados", 0)) == 0 and not encounter._queued_save,
        "cancelamento não altera progresso/inventário vivo nem grava vitória, selo ou estatística")
    print("ARDELUME_CUE_CANCEL ", JSON.stringify(after, "", true))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-ardelumen-save.") or not data.ends_with("/data") \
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
        await run_brasa(legacy)
        result(claim_cycle_seen and opened_collected and (legacy or opened_pending),
            "o cenário percorreu a coleta e as reaberturas obrigatórias")
        if failures == 0 and is_instance_valid(game):
            var persisted := _persisted(root.get_node("SaveManager").load_meta(world_id))
            result(persisted.version == 3 and persisted.format == 1 and persisted.caves == 2 and not persisted.trial
                and persisted.lake_present == not legacy and persisted.lakes == int(not legacy)
                and persisted.wins == {"-1,4": true} and persisted.seal_flag and persisted.seal_count == 1
                and persisted.wins_stat == int(not legacy) and persisted.foreign_flags.is_empty(),
                "v3 preserva somente a vitória regional e a coleta, sem flag/estatística de outro encontro")
            var terrain: PackedByteArray = ard_terrain(watch_terrain)
            var hasher := HashingContext.new()
            hasher.start(HashingContext.HASH_SHA256)
            hasher.update(terrain)
            persisted["terrain_sha_486"] = hasher.finish().hex_encode()
            print("ARDELUME_CUE_SAVE ", JSON.stringify(persisted, "", true))
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("ardelume_cue_persistence: %d falhas" % failures)
    quit(int(failures != 0))
