extends "res://tools/check_ferrum_cue_persistence.gd"
## Cena real em um mundo descartável. Use novos XDG_DATA_HOME e XDG_CONFIG_HOME
## no formato /tmp/p5-ferrumcache-save.XXXXXX/{data,config}. --baseline dispensa
## o cache novo para produzir a referência em disco; --trial usa v4/CBT2 explícito.
var base_mode := false
var trial_mode := false


func _files() -> Dictionary:
    var path: String = root.get_node("SaveManager").world_path(world_id)
    var checksums := {}
    for name: String in DirAccess.get_files_at(path.path_join("chunks")):
        checksums[name] = FileAccess.get_sha256(path.path_join("chunks").path_join(name))
    return {"files": Array(DirAccess.get_files_at(path)), "dirs": Array(DirAccess.get_directories_at(path)),
        "chunks": checksums, "entities_sha": FileAccess.get_sha256(path.path_join("entities.json")),
        "entities": root.get_node("SaveManager").load_entities(world_id)}


func _state() -> Dictionary:
    var saves: Node = root.get_node("SaveManager")
    var path: String = saves.world_path(world_id)
    var backup := JSON.parse_string(FileAccess.get_file_as_string(path.path_join("world.json.bak"))) as Dictionary
    return {"primary": _persisted(saves.load_meta(world_id)), "backup": _persisted(backup), "files": _files()}


func _cross_run_projection(state: Dictionary) -> Dictionary:
    # Os .chk são byte a byte. Colmeias e abelhas podem mudar de ocupação,
    # posição e prazo enquanto a cena carrega. Isola somente registros com
    # a forma exata da fauna existente; outros dados de entidades comparam-se.
    var projected := state.duplicate(true)
    projected.files.erase("entities_sha")
    var entities: Dictionary = projected.files.entities
    var bee_fields := ["breed_again", "coat", "dwarf", "growth", "hp", "jump", "juvenile", "kind",
        "nectar", "persistent", "saddle", "speed", "type", "x", "y", "z"]
    for key: String in entities.keys():
        var entity: Variant = entities[key]
        if not entity is Dictionary:
            continue
        if entity.get("type") == 6 and entity.get("guests") is Array:
            var normal_guests := true
            for guest: Variant in entity.guests:
                normal_guests = normal_guests and guest is Dictionary and _keyset(guest) == ["data", "nectar", "ready"]
            if normal_guests:
                entity.guests = "<ocupação temporária de colmeia>"
        elif key.begins_with("guard-") and entity.get("type") == 5 and entity.get("kind") == 8 \
                and _keyset(entity) == bee_fields:
            entities.erase(key)
    return projected


func _cache_ids(cue: Node3D) -> Array[int]:
    var ids: Array[int] = []
    if base_mode:
        return ids
    var cache: Array = cue.get("_mesh_cache")
    var orders: Array = cue.get("_order_cache")
    if cache.size() != orders.size():
        return ids
    for item: ArrayMesh in cache:
        ids.append(item.get_instance_id())
    return ids


func _settled() -> bool:
    var steady := 0
    for _frame in 600:
        if game.world._resume_jobs.is_empty() and game.world._water_pending.is_empty() \
                and game.world._falling_blocks.is_empty():
            steady += 1
            if steady >= 16:
                return true
        else:
            steady = 0
        await physics_frame
    return false


func _same_cue(actor: Node3D, expected: int) -> bool:
    return (await _wait_visible(actor)) and encounter.warning.get_instance_id() == expected


func _fresh() -> bool:
    var saves: Node = root.get_node("SaveManager")
    if trial_mode:
        world_id = saves.create_cbt2_trial_world("QA Ferrum cache trial", SEED, Ids.MODE_SURVIVAL, 0, 4)
    else:
        world_id = saves.create_world("QA Ferrum cache normal", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    meta["player"] = {"pos": [CANCEL_ARRIVAL.x, CANCEL_ARRIVAL.y, CANCEL_ARRIVAL.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_scene()


func _run_cache() -> void:
    if not result(await _fresh(), "mundo descartável abriu no corredor real"):
        return
    attach_reward_scene()
    if not result(await wait_ferrum() and await _settled() and game.save_game() and game.save_game(),
            "arena real, simulação assentada e dois manifestos válidos sem cache"):
        return
    var original := _cross_run_projection(_state())
    var expected_format := 2 if trial_mode else 1
    if not result(original.primary.version == (4 if trial_mode else 3) and original.primary.format == expected_format
            and game.world._chunk_format == expected_format and original.primary.caves == 2 and original.primary.trial == trial_mode
            and original.primary.lake_present != trial_mode and original.primary == original.backup,
            "protocolo normal e trial continuam separados, com primário e backup"):
        return
    var actor := await _summon_for_cancel()
    if not result(is_instance_valid(actor) and await _wait_visible(actor), "invocação gera primeiro conjunto visual de placas"):
        return
    var cue_id: int = encounter.warning.get_instance_id()
    var original_game_id: int = game.get_instance_id()
    var first_mesh: int = encounter.warning.mesh.get_instance_id()
    var approach: Vector3 = encounter.arena.approach + Vector3.UP * 0.01
    var ordered: PackedVector3Array = actor._pattern.duplicate()
    if not result(ordered.size() == 3 and (base_mode or _cache_ids(encounter.warning) == [first_mesh]),
            "primeira rotação tem malha; candidato retém somente esta ordem"):
        return
    for i in range(1, 3):
        game.player.teleport(approach)
        if not result(not warning_visible() and encounter.warning.get_instance_id() == cue_id,
                "clear esconde o aviso sem destruir o nó no mesmo encontro (%d)" % i):
            return
        game.player.teleport(ordered[i] + Vector3.UP * 0.01)
        if not result(await _same_cue(actor, cue_id) and actor._pattern[0].is_equal_approx(ordered[i])
                and (base_mode or _cache_ids(encounter.warning).size() == i + 1),
                "nova ordem da mesma arena aparece; candidato a conserva (%d)" % i):
            return
    var ids := _cache_ids(encounter.warning)
    game.player.teleport(approach)
    if not result(not warning_visible() and _cache_ids(encounter.warning) == ids,
            "clear desliga aviso, sem perder as malhas da sessão no candidato"):
        return
    game.player.teleport(ordered[0] + Vector3.UP * 0.01)
    if not result(await _same_cue(actor, cue_id) and actor._pattern[0].is_equal_approx(ordered[0])
            and (encounter.warning.mesh.get_instance_id() != first_mesh if base_mode else
                (ids.size() == 3 and encounter.warning.mesh.get_instance_id() == first_mesh and _cache_ids(encounter.warning) == ids)),
            "voltar à primeira ordem reconstrói na base e reutiliza no candidato"):
        return
    var saved: bool = game.save_game()
    var after := _cross_run_projection(_state())
    if not result(saved and after == original and not stamp(game.meta) and not won(game.meta)
            and amount_seals() == 0, "salva durante aviso sem persistir dados, mudar formato/chunk ou conceder selo"):
        print("Esperado: ", JSON.stringify(original, "", true), "\nObtido: ", JSON.stringify(after, "", true))
        return
    if not result(await reopen_scene() and game.get_instance_id() != original_game_id
            and not is_instance_id_valid(cue_id), "reabre a mesma identidade de mundo numa cena diferente e destrói o nó anterior"):
        return
    attach_reward_scene()
    if not result(await wait_ferrum() and active_boss() == null and encounter.warning == null and reward_node() == null
            and _cross_run_projection(_state()) == original and not won(game.meta) and amount_seals() == 0,
            "reabertura não recarrega cache, aviso, encontro ou recompensa não adquirida"):
        return
    for object_id: int in ids:
        if not result(not is_instance_id_valid(object_id), "malha antiga liberada ao sair da árvore"):
            return
    actor = await _summon_for_cancel()
    if not result(is_instance_valid(actor) and await _wait_visible(actor) and encounter.warning.get_instance_id() != cue_id
            and encounter.warning.mesh.get_instance_id() != first_mesh
            and (base_mode or _cache_ids(encounter.warning) == [encounter.warning.mesh.get_instance_id()]),
            "nova invocação usa novo nó e só uma malha: nenhuma ordem da sessão anterior foi carregada"):
        return
    print("FERRUM_CACHE_SAVE ", JSON.stringify(original, "", true))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/p5-ferrumcache-save.") or not data.ends_with("/data") \
            or config != data.trim_suffix("/data") + "/config" or not user.begins_with(data + "/"):
        printerr("Use o perfil descartável indicado no início desta fixture.")
        quit(1)
        return
    settings = root.get_node("Settings")
    base_mode = "--baseline" in OS.get_cmdline_user_args()
    trial_mode = "--trial" in OS.get_cmdline_user_args()
    await _run_cache()
    stop_motion()
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("ferrum_cache_persistence: %d falhas" % failures)
    quit(int(failures != 0))
