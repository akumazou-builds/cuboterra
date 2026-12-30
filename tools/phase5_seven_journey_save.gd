extends RefCounted
## Asserções sem mutação para a jornada dos sete chefes no mesmo mundo.
## stage = 0..6 troféus naturais; 7 = Odran vencido, com seis troféus.
## pending_stage opcional: o chefe nessa etapa já venceu, prêmio ainda fechado.
const Ids = preload("res://scripts/core/ids.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ritual = preload("res://scripts/core/odran_ritual_progress.gd")
const Odran = preload("res://scripts/core/odran_progress.gd")
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const SEED := 1557406479
const BOSS_NAMES := ["Brocaço", "Dona Brota", "Vitral", "Barão", "Ferrúm", "Ardelume"]
const BOSS_REGIONS := ["-2,2", "-2,3", "-4,3", "6,-1", "-2,4", "-1,4"]
const WIN_FIELDS := ["brocaco", "dona_brota", "vitral", "barao", "ferrum", "ardelume"]
const CLAIM_FIELDS := ["", "dona_brota_seal", "vitral_seal", "barao_seal", "ferrum_seal", "ardelume_seal"]
const SEAL_IDS := [Ids.BROCACO_SEAL, Ids.BROTA_SEAL, Ids.VITRAL_SEAL, Ids.BARAO_SEAL, Ids.FERRUM_SEAL, Ids.ARDELUME_SEAL]


static func _region(region: Vector2i) -> String:
    return "%d,%d" % [region.x, region.y]


static func _claim_count(stage: int) -> int:
    return mini(stage, SEAL_IDS.size())


static func _world_state(meta: Dictionary, id: String) -> Dictionary:
    return {
        "id": id, "seed": int(meta.get("seed", 0)), "name": meta.get("name"),
        "created": int(meta.get("created", 0)), "mode": int(meta.get("mode", -1)),
        "difficulty": Ids.world_difficulty(meta), "version": int(meta.get("version", 0)),
        "format": Saves.chunk_format(meta), "caves": int(meta.get("cave_layout", 0)),
        "lakes": int(meta.get("silent_lakes_layout", 0)), "mine": int(meta.get("brocaco_layout", 0)),
    }


static func _seal_counts(stacks: Array) -> Array[int]:
    var counts: Array[int] = [0, 0, 0, 0, 0, 0]
    # Inclui a mão esquerda e rejeita duplicação guardada fora da hotbar.
    for value: Variant in stacks:
        if not value is Array or value.size() < 2:
            continue
        if typeof(value[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(value[1]) not in [TYPE_INT, TYPE_FLOAT]:
            continue
        var i: int = SEAL_IDS.find(int(value[0]))
        if i >= 0:
            counts[i] += int(value[1])
    return counts


static func _strict_true(value: Variant) -> bool:
    return typeof(value) == TYPE_BOOL and value


static func _snapshot_errors(meta: Dictionary, stacks: Array, stage: int, garden: Vector2i, armed: bool,
        pending_stage: int, stats: Dictionary = {}) -> Array[String]:
    if stage < 0 or stage > 7 or (pending_stage != 0 and (pending_stage != stage + 1 or pending_stage > 6)):
        return ["Etapa inválida para conferir o percurso."]
    var errors: Array[String] = []
    var count := _claim_count(stage)
    var expected_mask := (1 << count) - 1
    if Ritual.mask(meta) != expected_mask:
        errors.append("Máscara de concessões %d, esperada %d na etapa %d." % [Ritual.mask(meta), expected_mask, stage])
    var counts := _seal_counts(stacks)
    for i in SEAL_IDS.size():
        var collected := i < count
        var defeated := collected or pending_stage == i + 1
        var key: String = BOSS_REGIONS[i]
        var field: String = WIN_FIELDS[i]
        var states: Variant = meta.get(field, {})
        var book_ok := states is Dictionary
        if book_ok:
            if not defeated:
                book_ok = states.is_empty()
            elif i == 0:
                book_ok = states.size() == 1 and states.get(key) == (Brocaco.CLAIMED if collected else Brocaco.PENDING)
            else:
                book_ok = states.size() == 1 and _strict_true(states.get(key))
        if not book_ok:
            errors.append("Vitória/estado de %s fora da etapa esperada na região %s." % [BOSS_NAMES[i], key])
        if i > 0:
            var claim: String = CLAIM_FIELDS[i]
            if (collected and not _strict_true(meta.get(claim))) or (not collected and meta.has(claim)):
                errors.append("Flag natural de %s não coincide com a coleta da etapa." % BOSS_NAMES[i])
        var expected := int(collected)
        if counts[i] != expected:
            errors.append("Inventário contém %d selo(s) de %s; esperado %d." % [counts[i], BOSS_NAMES[i], expected])
    if count > 0 or pending_stage == 1:
        var keys: Variant = meta.get("brocaco_keys")
        if not keys is Dictionary or keys.size() != 1 or not _strict_true(keys.get(BOSS_REGIONS[0])):
            errors.append("Chave do Sino Partido não está gravada na região da Mina.")
    var garden_id := _region(garden)
    if armed or stage == 7:
        if Ritual.armed_region(meta) != garden_id or not Ritual.is_armed(meta, garden):
            errors.append("Rito não está armado no Jardim correto (%s)." % garden_id)
    elif meta.has(Ritual.META_KEY):
        errors.append("Rito já existe antes da etapa de abrir o Jardim.")
    if stage == 7:
        if Odran.victory_region(meta) != garden_id or not Odran.is_defeated(meta, garden):
            errors.append("Vitória final de Odran não foi gravada no mesmo Jardim.")
    elif meta.has(Odran.META_KEY):
        errors.append("Odran já foi marcado como vencido antes da luta final.")
    var expected_wins := count + int(pending_stage > 0) + int(stage == 7)
    if int(stats.get("Chefes derrotados", 0)) != expected_wins:
        errors.append("Contador de abates autorais não coincide com as %d vitórias observadas." % expected_wins)
    return errors


static func _metadata_errors(meta: Dictionary, difficulty: int) -> Array[String]:
    var errors: Array[String] = []
    if int(meta.get("version", 0)) != 3 or Saves.chunk_format(meta) != Storage.FORMAT_CBT1 or meta.has("chunk_format"):
        errors.append("Jornada não está em v3/CBT1 padrão.")
    if int(meta.get("mode", -1)) != Ids.MODE_SURVIVAL or Ids.world_difficulty(meta) != difficulty:
        errors.append("Jornada não está na dificuldade de Sobrevivência selecionada.")
    var lakes: Variant = meta.get("silent_lakes_layout")
    if (int(meta.get("seed", 0)) != SEED or int(meta.get("cave_layout", 0)) != 2
            or int(meta.get("brocaco_layout", 0)) != 1 or typeof(lakes) not in [TYPE_INT, TYPE_FLOAT] or lakes != 1):
        errors.append("Semente/layout de Mina, cavernas ou Lagos diferem do mundo novo de referência.")
    return errors


static func live_errors(game, world_id: String, stage: int, garden: Vector2i, armed: bool = false,
        pending_stage: int = 0, difficulty := 2) -> Array[String]:
    if not is_instance_valid(game) or not game.started or not is_instance_valid(game.world) or game.inventory == null:
        return ["Mundo da jornada ainda não iniciou ou está sem inventário."]
    var errors := _metadata_errors(game.meta, difficulty)
    if (world_id.is_empty() or game.world_id != world_id or game.world.world_dir.get_file() != world_id
            or game.world._chunk_format != Storage.FORMAT_CBT1 or game.world.seed_value != SEED):
        errors.append("O mundo vivo não corresponde ao ID/seed/CBT1 originais da jornada.")
    if game.creative or game.hunger_games or game.spectator or game.difficulty != difficulty:
        errors.append("Cena viva saiu da dificuldade de Sobrevivência selecionada.")
    errors.append_array(_snapshot_errors(game.meta, game.inventory.serialize(), stage, garden, armed,
        pending_stage, game.action_stats))
    return errors


static func isolated_profile() -> bool:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    var temporary := data.begins_with("/tmp/") or (OS.get_name() == "Windows"
        and data.contains("/qa/perf/data-test015-") and data.ends_with("-phase5_full_journey"))
    return temporary and user.begins_with(data.trim_suffix("/") + "/")


static func disk_errors(saves, world_id: String, stage: int, garden: Vector2i, armed: bool = false,
        expected_position: Vector3 = Vector3.INF, pending_stage: int = 0, difficulty := 2) -> Array[String]:
    if not is_instance_valid(saves) or world_id.is_empty() or world_id != world_id.validate_filename() \
            or not isolated_profile():
        return ["É preciso ler um mundo da jornada em XDG_DATA_HOME descartável."]
    var folder: String = saves.world_path(world_id)
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("world.json")))
    if not parsed is Dictionary:
        return ["world.json primário do mesmo ID está ilegível ou ausente."]
    var meta: Dictionary = parsed
    var errors := _metadata_errors(meta, difficulty)
    if saves.load_meta(world_id) != meta:
        errors.append("SaveManager não recuperou o mesmo manifesto primário do mundo.")
    var player: Variant = meta.get("player")
    var stats: Variant = meta.get("statistics", {})
    if not player is Dictionary or not player.get("inventory") is Array:
        errors.append("A mochila não foi gravada no manifesto do mundo.")
    else:
        errors.append_array(_snapshot_errors(meta, player.inventory, stage, garden, armed, pending_stage,
            stats if stats is Dictionary else {}))
    if expected_position.is_finite():
        var xyz: Variant = player.get("pos") if player is Dictionary else null
        var position := Vector3.INF
        if xyz is Array and xyz.size() == 3:
            var numbers := true
            for n: Variant in xyz:
                numbers = numbers and typeof(n) in [TYPE_INT, TYPE_FLOAT]
            if numbers:
                position = Vector3(float(xyz[0]), float(xyz[1]), float(xyz[2]))
        if not position.is_finite() or position.distance_to(expected_position) > 0.35:
            errors.append("O manifesto não conservou a posição regressada da jornada.")
    if stage == 7:
        var chunks := folder.path_join("chunks")
        for filename: String in DirAccess.get_files_at(chunks):
            if not filename.ends_with(".chk"):
                continue
            var file := FileAccess.open(chunks.path_join(filename), FileAccess.READ)
            if file == null or file.get_length() < 4 or file.get_32() != Storage.MAGIC:
                errors.append("Chunk do percurso não tem cabeçalho CBT1: " + filename)
            if file != null:
                file.close()
    return errors


## Capture antes/depois de uma transição, sem modificar a cena ou o manifesto.
static func snapshot(game) -> Dictionary:
    if not is_instance_valid(game) or not game.started or game.inventory == null:
        return {}
    return {
        "world": _world_state(game.meta, game.world_id), "instance": game.get_instance_id(),
        "mask": Ritual.mask(game.meta), "victories": int(game.action_stats.get("Chefes derrotados", 0)),
        "seals": _seal_counts(game.inventory.serialize()), "ritual": Ritual.armed_region(game.meta),
        "odran": Odran.victory_region(game.meta), "position": game.player.global_position,
    }


static func transition_errors(before: Dictionary, after: Dictionary, reopened: bool = false) -> Array[String]:
    if before.is_empty() or after.is_empty():
        return ["Um dos snapshots da jornada não existe."]
    var errors: Array[String] = []
    if before.world != after.world:
        errors.append("Mudou ID, seed, nome, criação, dificuldade ou formato entre os snapshots da jornada.")
    if (int(before.mask) & int(after.mask)) != before.mask or int(after.victories) < int(before.victories):
        errors.append("Uma conquista legítima desapareceu entre os snapshots.")
    for i in SEAL_IDS.size():
        if int(after.seals[i]) < int(before.seals[i]):
            errors.append("O selo de %s não foi conservado entre os snapshots." % BOSS_NAMES[i])
    if (not String(before.ritual).is_empty() and before.ritual != after.ritual
            or not String(before.odran).is_empty() and before.odran != after.odran):
        errors.append("O rito ou a vitória final não permaneceu na mesma região.")
    if reopened:
        if before.instance == after.instance:
            errors.append("A checagem de reabertura ainda usa a mesma cena.")
        if (before.mask != after.mask or before.victories != after.victories or before.seals != after.seals
                or before.ritual != after.ritual or before.odran != after.odran):
            errors.append("Reabrir mudou o progresso natural ou as quantidades de troféus.")
        if (before.position as Vector3).distance_to(after.position) > 0.55:
            errors.append("A cena nova não reabriu na posição real da cena anterior.")
    return errors
