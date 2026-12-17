extends "res://tools/check_barao_seal_scene.gd"
## Rode base e candidato em novos perfis /tmp/p5-baraocue-save.XXXXXX/{data,config}.
## Normal e --legacy (vitória antiga em mundo com Lagos) reutilizam o playtest
## do Selo da Maré; --pre-lakes não tem bacia; --cancel injeta só o instante da saída.
const CueSaves = preload("res://scripts/core/save_manager.gd")
const CueBoss = preload("res://scripts/entities/barao_boss.gd")
const CANCEL_ARRIVAL := Vector3(825.5, 8.02, -41.5)
const CANCEL_EXIT := Vector3(835.5, 9.02, -41.5)
const OTHER_FLAGS := ["brocaco", "dona_brota", "dona_brota_seal", "vitral", "vitral_seal",
    "ferrum", "ferrum_seal", "ardelume", "ardelume_seal", "odran_ritual", "odran_victory"]

var special_mode := false
var cancelled_at_crest := 0
var crest_axis_wet := false


func _vec(v: Vector3) -> Array:
    return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _keys(d: Dictionary) -> Array:
    var keys := d.keys()
    keys.sort()
    return keys


func _digest(bytes: PackedByteArray) -> String:
    var hasher := HashingContext.new()
    hasher.start(HashingContext.HASH_SHA256)
    hasher.update(bytes)
    return hasher.finish().hex_encode()


func _snapshot(meta: Dictionary) -> Dictionary:
    var foreign: Array = []
    for key: String in OTHER_FLAGS:
        if meta.has(key):
            foreign.append(key)
    return {"version": int(meta.get("version", 0)), "format": CueSaves.chunk_format(meta),
        "caves": int(meta.get("cave_layout", 0)), "lake_flag": meta.has(LAYOUT_KEY),
        "trial": meta.has("cbt2_trial") or meta.has("chunk_format"), "foreign": foreign,
        "meta_keys": _keys(meta), "player_keys": _keys(meta.get("player", {})),
        "wins": meta.get("barao", {}), "seal_flag": meta.get("barao_seal", false),
        "seal_count": saved_count(meta), "wins_stat": int(meta.get("statistics", {}).get("Chefes derrotados", 0))}


func _sha_manifest() -> Array:
    var path: String = root.get_node("SaveManager").world_path(world_id)
    return [FileAccess.get_sha256(path.path_join("world.json")), FileAccess.get_sha256(path.path_join("world.json.bak"))]


func _record_arena() -> void:
    var a: Dictionary = baron.arena
    var b: AABB = a.bounds
    print("BARAO_CUE_ARENA ", JSON.stringify({"seed": LAKE_SEED, "region": [LAKE_REGION.x, LAKE_REGION.y],
        "boss": _vec(a.boss), "pedestal": _vec(a.pedestal), "min": _vec(b.position), "size": _vec(b.size),
        "wave_from": _vec(a.wave_from), "wave_to": _vec(a.wave_to), "axis": _vec(a.lane_axis),
        "lane_offsets": a.lane_offsets, "half_width": a.half_width}, "", true))


func defeat_for_reward() -> bool:
    if await arena_ready():
        _record_arena()
    return await super.defeat_for_reward()


func finish_tide() -> void:
    if not special_mode and failures == 0 and claim_cycle_seen and is_instance_valid(game):
        var saved: Dictionary = root.get_node("SaveManager").load_meta(world_id)
        var snap := _snapshot(saved)
        var old_win := "--legacy" in OS.get_cmdline_user_args()
        var lake := await stable_basin_sample()
        result(snap.version == 3 and snap.format == 1 and snap.caves == 2 and snap.lake_flag and not snap.trial
            and snap.wins == {BARAO_REGION_KEY: true} and snap.seal_flag and snap.seal_count == 1
            and snap.wins_stat == int(not old_win) and snap.foreign.is_empty()
            and lake == before_basin and count_pool_sources(lake) == 62,
            "manifesto mantém uma vitória regional, um Selo 392 e os 315 voxels/62 fontes originais")
        snap["basin_sha"] = _digest(lake)
        print("BARAO_CUE_SAVE ", JSON.stringify(snap, "", true))
    if special_mode:
        claim_cycle_seen = true # Este modo propositadamente não conclui ou concede prêmios.
    await super.finish_tide()


func _summon_cancel() -> Node3D:
    game.player.teleport(CANCEL_ARRIVAL)
    if not await arena_ready():
        return null
    await use_baron_at(baron.pedestal.global_position + Vector3.UP * 0.25)
    var actor := live_baron()
    return actor if actor != null and game.mobs.encounter_actor == actor else null


func _windup(actor: Node3D) -> bool:
    for _frame in 200:
        if not is_instance_valid(actor):
            return false
        if actor.phase == &"windup" and warning_visible_now():
            return true
        await physics_frame
    return false


func _freed(actor: Variant) -> bool:
    return not is_instance_valid(actor) and baron.warning == null and game.mobs.encounter_actor == null \
        and not is_instance_valid(baron.pedestal) and not baron._interior


func _exit_with_crest(center: Vector3, axis: Vector3, half_width: float, half_depth: float, _progress: float) -> void:
    var offset: Vector3 = game.player.global_position - center
    if absf(offset.dot(axis)) > half_depth or absf(offset.dot(Vector3(-axis.z, 0, axis.x))) > half_width:
        return
    var actor := live_baron()
    if actor == null:
        return
    var cell := Vector3i(floori(game.player.global_position.x), actor._first_cell_y, floori(game.player.global_position.z))
    crest_axis_wet = game.world.get_block(cell.x, cell.y, cell.z) == Ids.WATER \
        and offset.y <= CueBoss.WAVE_HEIGHT_ABOVE and offset.y + game.player.body.height >= -CueBoss.WAVE_HEIGHT_BELOW
    cancelled_at_crest += 1
    print("BARAO_CUE_EXIT_AT ", JSON.stringify([_vec(center), _vec(axis), half_width, half_depth, crest_axis_wet]))
    game.player.teleport(CANCEL_EXIT)


func _cancel() -> void:
    var saves: Node = root.get_node("SaveManager")
    world_id = saves.create_world("QA Barão onda cancelada", LAKE_SEED, Ids.MODE_SURVIVAL, 0, 4)
    if not result(not world_id.is_empty(), "cria mundo descartável para cancelamentos"):
        return
    var meta: Dictionary = saves.load_meta(world_id)
    meta["player"] = {"pos": [CANCEL_ARRIVAL.x, CANCEL_ARRIVAL.y, CANCEL_ARRIVAL.z], "flying": false}
    if not result(saves.save_meta(world_id, meta) and await start_lake_scene(), "abre lago natural com opt-in"):
        return
    hook_live_scene()
    if not result(await arena_ready(), "arena natural montada no Lago"):
        return
    var basin := await stable_basin_sample()
    if not result(basin.size() == 315 and count_pool_sources(basin) == 62 and game.save_game() and game.save_game(),
            "estabiliza as 62 fontes e dois manifestos antes dos cancelamentos"):
        return
    _record_arena()
    var initial := _sha_manifest()
    var before := _snapshot(saves.load_meta(world_id))
    var actor := await _summon_cancel()
    if not result(is_instance_valid(actor) and await _windup(actor), "faixa real anunciada a partir do altar"):
        return
    print("BARAO_CUE_RULES ", JSON.stringify({"wave_origin": _vec(actor.wave_origin), "axis": _vec(actor._axis),
        "length": actor._length, "half_width": actor._half_width, "half_depth": CueBoss.WAVE_HALF_DEPTH,
        "speed": CueBoss.WAVE_SPEED, "windup": CueBoss.WINDUP_TIME, "exposed": CueBoss.EXPOSED_TIME,
        "damage": CueBoss.WAVE_DAMAGE, "knockback": CueBoss.WAVE_KNOCKBACK, "hp": actor.hp}, "", true))
    actor.crest_advanced.connect(_exit_with_crest)
    var prior := hurt_events
    game.player.teleport(CANCEL_EXIT)
    await ticks(3)
    if not result(_freed(actor) and cancelled_at_crest == 0 and hurt_events == prior and _sha_manifest() == initial,
            "saída durante o aviso remove ator/faixa e não grava primário nem backup"):
        return
    actor = await _summon_cancel()
    if not result(is_instance_valid(actor) and await _windup(actor), "novo clique recomeça o duelo sem reusar o ator descartado"):
        return
    actor.crest_advanced.connect(_exit_with_crest)
    var crossing: Vector3 = actor.wave_origin + actor._axis * 2.25 - Vector3.UP * 0.60
    game.player.teleport(crossing)
    for _frame in 220:
        if cancelled_at_crest > 0:
            break
        await physics_frame
    await ticks(3)
    result(cancelled_at_crest == 1 and crest_axis_wet and _freed(actor) and hurt_events == prior,
        "saída síncrona na crista com pés na água cancela dano que alcançaria a faixa")
    var after := _snapshot(saves.load_meta(world_id))
    result(before == after and _sha_manifest() == initial and after.wins.is_empty() and not after.seal_flag
        and after.seal_count == 0 and not saved_baron_victory(game.meta) and not claimed()
        and count_seals() == 0 and not baron._queued_save,
        "cancelamento não modifica progresso em memória, manifesto nem backup")
    var last := await stable_basin_sample()
    result(last == basin and count_pool_sources(last) == 62, "os 315 voxels e as 62 fontes se mantêm iguais após as saídas")
    after["basin_sha"] = _digest(last)
    print("BARAO_CUE_CANCEL ", JSON.stringify(after, "", true))


func _pre_lakes() -> void:
    if not result(await setup_lake_world(true) and await walk_to_bank(true), "mundo pré-Lagos percorre a galeria original"):
        return
    await check_legacy(game.root_grotto)
    if not result(game.barao_encounter == null and not saved_baron_victory(game.meta) and count_seals() == 0,
            "sem bacia, Barão, progresso ou selo do Barão não surgem no pré-Lagos"):
        return
    if not result(await reopen_tide(), "pré-Lagos reabre pelo fluxo normal"):
        return
    var legacy_basin := basin_sample()
    var snap := _snapshot(root.get_node("SaveManager").load_meta(world_id))
    result(legacy_basin.size() == 315 and count_pool_sources(legacy_basin) != 62
        and not Ids.is_water(block_at_lake(OLD_DRY_WITNESS)) and game.barao_encounter == null
        and snap.version == 3 and snap.format == 1 and snap.caves == 2 and not snap.lake_flag
        and snap.wins.is_empty() and not snap.seal_flag and snap.seal_count == 0,
        "reabertura preserva terreno anterior, v3/CBT1 e ausência de flag/Barão/Maré")
    snap["basin_sha"] = _digest(legacy_basin)
    print("BARAO_CUE_PRE_LAKES ", JSON.stringify(snap, "", true))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-baraocue-save.") or not data.ends_with("/data") \
            or config != data.trim_suffix("/data") + "/config" or not user.begins_with(data + "/"):
        printerr("Use o perfil XDG descartável indicado no início da fixture.")
        quit(1)
        return
    settings = root.get_node("Settings")
    var args := OS.get_cmdline_user_args()
    special_mode = "--cancel" in args or "--pre-lakes" in args
    if not special_mode:
        await super.run()
        return
    if "--cancel" in args:
        await _cancel()
    else:
        await _pre_lakes()
    await finish_tide()
