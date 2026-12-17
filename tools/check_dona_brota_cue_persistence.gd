extends "res://tools/check_dona_brota_seal_scene.gd"
## Rode base/candidato em novos perfis /tmp/p5-brotacue-save.XXXXXX/{data,config}.
## Normal/--legacy: playtest do selo herdado. --cancel: teleporte só para injetar a
## saída no aviso e no sinal de erupção. Compare as linhas BROTA_CUE_* no A/B.
const CueSaves = preload("res://scripts/core/save_manager.gd")
const CueBoss = preload("res://scripts/entities/dona_brota.gd")
const CANCEL_ARRIVAL := Vector3(-211.5, 15.02, 442.5)
const CANCEL_EXIT := Vector3(-211.5, 74.0, 442.5)
const FOREIGN := ["brocaco", "vitral", "vitral_seal", "barao", "barao_seal", "ferrum", "ferrum_seal",
    "ardelume", "ardelume_seal", "odran_ritual", "odran_victory"]

var cancelling := false
var bound_capture := AABB()
var old_measure := {}
var cancelled_at_eruption := 0
var in_eruption := false


func _vec(v: Vector3) -> Array:
    return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _keys(d: Dictionary) -> Array:
    var keys := d.keys()
    keys.sort()
    return keys


func _snapshot(meta: Dictionary) -> Dictionary:
    var foreign: Array = []
    for key: String in FOREIGN:
        if meta.has(key):
            foreign.append(key)
    return {"version": int(meta.get("version", 0)), "format": CueSaves.chunk_format(meta),
        "caves": int(meta.get("cave_layout", 0)), "lakes": int(meta.get("silent_lakes_layout", 0)),
        "trial": meta.has("cbt2_trial") or meta.has("chunk_format"), "foreign": foreign,
        "meta_keys": _keys(meta), "player_keys": _keys(meta.get("player", {})),
        "wins": meta.get("dona_brota", {}), "seal_flag": meta.get("dona_brota_seal", false),
        "seal_count": saved_count(meta), "wins_stat": int(meta.get("statistics", {}).get("Chefes derrotados", 0))}


func _fingerprints() -> Array:
    var path: String = root.get_node("SaveManager").world_path(world_id)
    return [FileAccess.get_sha256(path.path_join("world.json")), FileAccess.get_sha256(path.path_join("world.json.bak"))]


func _terrain_light(bound: AABB) -> Dictionary:
    var low := Vector3i(bound.position.floor())
    var end := Vector3i(bound.end.ceil())
    var bytes := PackedByteArray()
    for y in range(low.y, end.y):
        for z in range(low.z, end.z):
            for x in range(low.x, end.x):
                var block: int = game.world.get_block(x, y, z)
                if block < 0:
                    return {}
                bytes.append(block)
    var hasher := HashingContext.new()
    hasher.start(HashingContext.HASH_SHA256)
    hasher.update(bytes)
    var lights: Array = []
    for z in [low.z + 1, (low.z + end.z) >> 1, end.z - 2]:
        for x in [low.x + 1, (low.x + end.x) >> 1, end.x - 2]:
            var spot := Vector3i(x, low.y + 1, z)
            lights.append([game.world.sky_light(spot), game.world.emitter_light(spot)])
    return {"blocks": bytes.size(), "sha": hasher.finish().hex_encode(), "lights": lights,
        "sources": game.find_children("*", "Light3D", true, false).size()}


func _record_arena() -> void:
    var a: Dictionary = encounter.arena
    var b: AABB = a.bounds
    print("BROTA_CUE_ARENA ", JSON.stringify({"seed": SEED, "region": [REGION.x, REGION.y],
        "boss": _vec(Vector3(a.boss)), "pedestal": _vec(Vector3(a.pedestal)),
        "start": _vec(Vector3(a.start)), "min": _vec(b.position), "size": _vec(b.size)}, "", true))


func defeat_for_reward() -> bool:
    if await ready_arena():
        bound_capture = encounter.arena.bounds
        old_measure = _terrain_light(bound_capture)
        _record_arena()
    return await super.defeat_for_reward()


func finish() -> void:
    if not cancelling and failures == 0 and is_instance_valid(game):
        var old_win := "--legacy" in OS.get_cmdline_user_args()
        var snap := _snapshot(root.get_node("SaveManager").load_meta(world_id))
        result(snap.version == 3 and snap.format == 1 and snap.caves == 2 and snap.lakes == 1 and not snap.trial
            and snap.wins == {REGION_KEY: true} and snap.seal_flag and snap.seal_count == 1
            and snap.wins_stat == int(not old_win) and snap.foreign.is_empty(),
            "v3/CBT1 mantém uma vitória regional e um selo 390 sem alteração de formato/layout")
        if not old_win:
            var measure := _terrain_light(bound_capture)
            result(not old_measure.is_empty() and old_measure == measure,
                "vitória, coleta e reaberturas não mudam voxels do salão ou luz nativa")
            snap["arena_terrain"] = measure
        print("BROTA_CUE_SAVE ", JSON.stringify(snap, "", true))
    await super.finish()


func _summon_cancel() -> Node3D:
    game.player.teleport(CANCEL_ARRIVAL)
    if not await ready_arena():
        return null
    var invocation := Vector3i(encounter.arena.pedestal) + Vector3i(2, 0, -2)
    game.player.teleport(feet(invocation))
    var focus := Vector3(encounter.arena.pedestal) + Vector3(0.5, 0.10, 0.5)
    await use_at(focus)
    var actor := active_boss()
    return actor if actor != null and game.mobs.encounter_actor == actor else null


func _windup(actor: Node3D) -> bool:
    for _frame in 220:
        if not is_instance_valid(actor):
            return false
        if actor.phase == &"windup" and is_instance_valid(encounter.warning) and encounter.warning.visible:
            return true
        await physics_frame
    return false


func _freed(actor: Variant) -> bool:
    return not is_instance_valid(actor) and not is_instance_valid(encounter.warning) \
        and not is_instance_valid(encounter.eruption) and game.mobs.encounter_actor == null \
        and not is_instance_valid(encounter.marker) and encounter.arena.is_empty()


func _exit_at_eruption(point: Vector3, radius: float) -> void:
    var player_pos: Vector3 = game.player.global_position
    in_eruption = planar(point, player_pos) < radius and absf(point.y - player_pos.y) <= CueBoss.ERUPTION_HEIGHT
    cancelled_at_eruption += 1
    print("BROTA_CUE_EXIT_AT ", JSON.stringify([_vec(point), radius, in_eruption]))
    game.player.teleport(CANCEL_EXIT)


func _cancel() -> void:
    var saves: Node = root.get_node("SaveManager")
    world_id = saves.create_world("QA Brota aviso cancelado", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if not result(not world_id.is_empty(), "cria mundo descartável para cancelamentos"):
        return
    var meta: Dictionary = saves.load_meta(world_id)
    meta["player"] = {"pos": [CANCEL_ARRIVAL.x, CANCEL_ARRIVAL.y, CANCEL_ARRIVAL.z], "flying": false}
    if not result(saves.save_meta(world_id, meta) and await open_scene(), "abre Gruta natural"):
        return
    hook_live_scene()
    if not result(await ready_arena() and game.save_game() and game.save_game(),
            "estabiliza arena, manifesto e backup de teste"):
        return
    bound_capture = encounter.arena.bounds
    old_measure = _terrain_light(bound_capture)
    _record_arena()
    var before := _snapshot(saves.load_meta(world_id))
    var fingerprints := _fingerprints()
    var actor := await _summon_cancel()
    if not result(is_instance_valid(actor) and await _windup(actor), "círculo real anunciado ao usar o foco"):
        return
    print("BROTA_CUE_RULES ", JSON.stringify({"at": _vec(actor.attack_point), "radius": CueBoss.ERUPTION_RADIUS,
        "windup": CueBoss.WINDUP_TIME, "eruption": CueBoss.ERUPTION_TIME, "exposed": CueBoss.EXPOSED_TIME,
        "height": CueBoss.ERUPTION_HEIGHT, "damage": CueBoss.ERUPTION_DAMAGE, "knockback": CueBoss.ERUPTION_KNOCKBACK,
        "guard_scale": CueBoss.ARMORED_DAMAGE_SCALE, "hp": actor.hp}, "", true))
    result(not old_measure.is_empty() and _terrain_light(bound_capture) == old_measure,
        "aviso aceso não cria Light3D ou altera solo/luz nativa")
    actor.eruption_at.connect(_exit_at_eruption)
    var prior := player_hurt_events
    game.player.teleport(CANCEL_EXIT)
    await ticks(3)
    if not result(_freed(actor) and cancelled_at_eruption == 0 and player_hurt_events == prior and _fingerprints() == fingerprints,
            "saída durante o aviso remove o ator e círculo sem dano nem regravação"):
        return
    actor = await _summon_cancel()
    if not result(is_instance_valid(actor) and await _windup(actor), "nova invocação usa outro ator na mesma arena"):
        return
    actor.eruption_at.connect(_exit_at_eruption)
    for _frame in 220:
        if cancelled_at_eruption > 0:
            break
        await physics_frame
    await ticks(3)
    result(cancelled_at_eruption == 1 and in_eruption and _freed(actor) and player_hurt_events == prior,
        "saída síncrona com pés no círculo retira a erupção antes de aplicar o dano")
    var after := _snapshot(saves.load_meta(world_id))
    result(before == after and _fingerprints() == fingerprints and after.wins.is_empty() and not after.seal_flag
        and after.seal_count == 0 and not recorded() and not claimed() and count_seals() == 0
        and not encounter._progress_save_queued,
        "cancelamentos não mudam progresso vivo ou persistido, nem primário/.bak")
    result(_terrain_light(bound_capture) == old_measure, "solo, luz nativa e fontes de luz iguais após as duas saídas")
    after["arena_terrain"] = old_measure
    print("BROTA_CUE_CANCEL ", JSON.stringify(after, "", true))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-brotacue-save.") or not data.ends_with("/data") \
            or config != data.trim_suffix("/data") + "/config" or not user.begins_with(data + "/"):
        printerr("Use o perfil XDG descartável indicado no início da fixture.")
        quit(1)
        return
    settings = root.get_node("Settings")
    cancelling = "--cancel" in OS.get_cmdline_user_args()
    if not cancelling:
        await super.run()
        return
    await _cancel()
    await finish()
