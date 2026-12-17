extends "res://tools/check_vitral_seal_scene.gd"
## Rode a mesma fixture na base e no candidato, sempre com novos perfis XDG
## sob /tmp/p5-vitralcue-save.XXXXXX/{data,config}. Compare as linhas VITRAL_CUE_*
## com diff; a rota normal usa controles, --cancel isola os eventos por teleporte.
const CueSaves = preload("res://scripts/core/save_manager.gd")
const CueBoss = preload("res://scripts/entities/vitral_boss.gd")
const CANCEL_ARRIVAL := Vector3(-421.1, 10.01, 424.5)
const CANCEL_EXIT := Vector3(-411.5, 12.01, 424.5)

var cancelling := false
var cancellation_impacts := 0


func _vec(at: Vector3) -> Array:
    return [snappedf(at.x, 0.0001), snappedf(at.y, 0.0001), snappedf(at.z, 0.0001)]


func _value_keys(d: Dictionary) -> Array:
    var keys := d.keys()
    keys.sort()
    return keys


func _record_arena() -> void:
    var a: Dictionary = encounter.arena
    var b: AABB = a.bounds
    print("VITRAL_CUE_ARENA ", JSON.stringify({"seed": SEED, "region": [VITRAL_REGION.x, VITRAL_REGION.y],
        "boss": _vec(a.boss), "pedestal": _vec(a.pedestal), "approach": _vec(a.approach), "radius": a.radius,
        "min": _vec(b.position), "size": _vec(b.size)}, "", true))


func _record_rules(actor: Node3D) -> void:
    print("VITRAL_CUE_RULES ", JSON.stringify({"cue_center": _vec(actor.attack_center),
        "half_length": actor.cross_half_length, "half_width": CueBoss.CROSS_HALF_WIDTH,
        "height": CueBoss.REFRACTION_HEIGHT, "windup": CueBoss.WINDUP_TIME, "damage": CueBoss.REFRACTION_DAMAGE,
        "knockback": CueBoss.REFRACTION_KNOCKBACK, "impact": CueBoss.REFRACTION_TIME,
        "exposed": CueBoss.EXPOSED_TIME, "hp": actor.hp}, "", true))


func _progress_projection(meta: Dictionary) -> Dictionary:
    return {"meta_keys": _value_keys(meta), "player_keys": _value_keys(meta.get("player", {})),
        "version": int(meta.get("version", 0)), "format": CueSaves.chunk_format(meta),
        "caves": int(meta.get("cave_layout", 0)), "lakes": int(meta.get("silent_lakes_layout", 0)),
        "trial": meta.has("cbt2_trial") or meta.has("chunk_format"),
        "wins": meta.get("vitral", {}), "seal_flag": meta.get("vitral_seal", false),
        "seal_count": saved_count(meta), "wins_stat": int(meta.get("statistics", {}).get("Chefes derrotados", 0))}


func _manifest_sha() -> Array:
    var path: String = root.get_node("SaveManager").world_path(world_id)
    return [FileAccess.get_sha256(path.path_join("world.json")),
        FileAccess.get_sha256(path.path_join("world.json.bak"))]


func _clear(left_game: bool) -> bool:
    var cue: Node3D = encounter.warning
    return (not is_instance_valid(cue) if left_game else not is_instance_valid(cue) or not cue.is_visible_in_tree())


func defeat_for_reward() -> bool:
    if await ready_vitral():
        _record_arena()
    return await super.defeat_for_reward()


func finish() -> void:
    if not cancelling and failures == 0 and is_instance_valid(game):
        var saved: Dictionary = root.get_node("SaveManager").load_meta(world_id)
        var summary := _progress_projection(saved)
        result(summary.version == 3 and summary.caves == 2 and summary.format == 1 and summary.lakes == 1
            and not summary.trial and summary.wins == {VITRAL_SAVE_KEY: true} and summary.seal_flag == true
            and summary.seal_count == 1 and summary.wins_stat == 1,
            "manifesto final contém a mesma única vitória regional, único selo, v3/CBT1 e layout normal")
        print("VITRAL_CUE_SAVE ", JSON.stringify(summary, "", true))
    await super.finish()


func _count_refraction(_point: Vector3, _length: float, _width: float) -> void:
    cancellation_impacts += 1


func _cancellation() -> void:
    var saver: Node = root.get_node("SaveManager")
    world_id = saver.create_world("QA Vitral aviso cancelado", SEED, Ids.MODE_SURVIVAL, 0, 4)
    var meta: Dictionary = saver.load_meta(world_id)
    meta["player"] = {"pos": [CANCEL_ARRIVAL.x, CANCEL_ARRIVAL.y, CANCEL_ARRIVAL.z], "flying": false}
    if not result(not world_id.is_empty() and saver.save_meta(world_id, meta) and await open_scene()
            and await ready_vitral(), "Catedral natural abre no perfil descartável de cancelamento"):
        return
    if not result(game.save_game() and game.save_game(), "estabiliza manifesto e backup antes de invocar"):
        return
    var before := _manifest_sha()
    var proj := _progress_projection(saver.load_meta(world_id))
    _record_arena()
    await use_at(encounter.pedestal.global_position + Vector3.UP * 0.27)
    var actor := active_boss()
    if not result(is_instance_valid(actor) and game.mobs.encounter_actor == actor,
            "mira real invoca o chefe; voar ou vencer não foi habilitado"):
        return
    actor.refraction_at.connect(_count_refraction)
    for _frame in 180:
        if actor.phase == &"windup" and not _clear(false):
            break
        await physics_frame
    if not result(actor.phase == &"windup" and not _clear(false) and actor.attack_center.is_finite(),
            "aviso real presente antes do cancelamento"):
        return
    _record_rules(actor)
    var remaining: float = actor._remaining
    paused = true
    await ticks(20)
    result(actor._remaining == remaining and cancellation_impacts == 0 and not _clear(false),
        "pausa congela a ameaça e não cria impacto")
    paused = false
    game.player.teleport(encounter.arena.approach + Vector3.UP * 0.01)
    await ticks(100)
    if not result(encounter._interior and actor.phase == &"idle" and not actor.is_physics_processing()
            and _clear(false) and cancellation_impacts == 0 and actor.hp == CueBoss.MAX_HP,
            "saída da arena durante o aviso o cancela, suspende o mesmo Vitral e não gera impacto"):
        return
    game.player.teleport(CANCEL_EXIT)
    await ticks(3)
    result(not encounter._interior and not is_instance_valid(actor) and not is_instance_valid(game.mobs.encounter_actor)
        and _clear(true), "sair da Catedral remove ator, ameaça e nó visual")
    var after := _progress_projection(saver.load_meta(world_id))
    result(_manifest_sha() == before and after == proj and after.wins.is_empty() and not after.seal_flag
        and after.seal_count == 0 and after.wins_stat == 0 and not vitral_victory(game.meta)
        and not claimed() and count_seals() == 0 and not encounter._victory_save_queued
        and int(game.action_stats.get("Chefes derrotados", 0)) == 0,
        "cancelamento não modifica progresso vivo nem grava manifesto/backup, vitória, selo ou estatística")
    print("VITRAL_CUE_CANCEL ", JSON.stringify(after, "", true))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-vitralcue-save.") or not data.ends_with("/data") \
            or config != data.trim_suffix("/data") + "/config" or not user.begins_with(data + "/"):
        printerr("Use o perfil descartável indicado no início da fixture.")
        quit(1)
        return
    cancelling = "--cancel" in OS.get_cmdline_user_args()
    if not cancelling:
        await super.run()
        return
    settings = root.get_node("Settings")
    await _cancellation()
    await finish()
