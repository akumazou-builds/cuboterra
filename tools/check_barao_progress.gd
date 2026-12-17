extends SceneTree
## Vitória regional do Barão no manifesto, sem prêmio ou mudança nos voxels do lago.
const Barao = preload("res://scripts/core/barao_progress.gd")
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Brota = preload("res://scripts/core/dona_brota_progress.gd")
const BrotaReward = preload("res://scripts/core/dona_brota_reward.gd")
const Vitral = preload("res://scripts/core/vitral_progress.gd")
const VitralReward = preload("res://scripts/core/vitral_reward.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Lake = preload("res://scripts/voxel/silent_lake_plan.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const SEED := 1557406479
const A := Vector2i(6, -1)
const B := Vector2i(7, -2)
const UNVISITED := Vector2i(-7, -10)
const MINE := "-2,2"
const ROOTS := Vector2i(-2, 3)
const CRYSTAL := Vector2i(-4, 3)
const BASIN_CHUNKS := [Vector2i(51, -3), Vector2i(51, -4)]

var passed := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> bool:
    print("PASS " if ok else "FAIL ", message)
    passed += int(ok)
    failures += int(not ok)
    return ok


func _check_regions() -> void:
    var meta := {}
    _check(not Barao.is_defeated(meta, A) and meta.is_empty(), "ler mundo sem Barão não cria campo ou vitória")
    _check(Brocaco.record_victory(meta, "6,-1") and Brota.record_victory(meta, A)
        and Vitral.record_victory(meta, A) and not Barao.is_defeated(meta, A),
        "mesmas coordenadas entre chefes não dão vitória ao Barão")
    var original := meta.duplicate(true)
    _check(Barao.record_victory(meta, A) and Barao.is_defeated(meta, &"6,-1")
        and not Barao.is_defeated(meta, B), "primeiro lago comunica vitória só na região certa")
    var first := meta.duplicate(true)
    _check(not Barao.record_victory(meta, "6,-1") and meta == first, "sinal repetido não altera o registro")
    _check(Barao.record_victory(meta, B) and Barao.is_defeated(meta, A)
        and Barao.is_defeated(meta, "7,-2") and not Barao.is_defeated(meta, UNVISITED),
        "segundo lago é independente e não afeta um terceiro")
    var invalid := {Barao.META_KEY: {"6,-1": 1, "7,-2": true, "-7,-10": "true"}}
    _check(not Barao.is_defeated(invalid, A) and not Barao.is_defeated(invalid, UNVISITED)
        and Barao.record_victory(invalid, A) and Barao.is_defeated(invalid, B),
        "reparar valor inválido mantém as outras vitórias; somente true booleano vence")
    invalid[Barao.META_KEY] = [true]
    _check(not Barao.is_defeated(invalid, A) and Barao.record_victory(invalid, A)
        and invalid[Barao.META_KEY] == {"6,-1": true}, "mapa malformado não bloqueia vitória válida")
    var rejected := true
    for key: Variant in [null, 7, Vector2(6, -1), "", "06,-1", "6,-01", "6,-1 ", "6,-1,0", "2147483648,0"]:
        if Barao.record_victory(meta, key) or Barao.is_defeated(meta, key):
            rejected = false
    _check(rejected and meta[Barao.META_KEY] == {"6,-1": true, "7,-2": true},
        "formatos não canônicos não criam registros")
    _check(Barao.record_victory(meta, Vector2i(-2147483648, 2147483647))
        and Barao.is_defeated(meta, "-2147483648,2147483647"), "chave aceita todos os limites de Vector2i")
    meta.erase(Barao.META_KEY)
    _check(meta == original, "nenhum valor dos três chefes anteriores foi editado")


func _seed_seals(meta: Dictionary) -> bool:
    var inventory := Inventory.new()
    if not (Brocaco.record_victory(meta, MINE) and Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL)
            and Brota.record_victory(meta, ROOTS) and BrotaReward.claim(meta, ROOTS, inventory)
            and Vitral.record_victory(meta, CRYSTAL) and VitralReward.claim(meta, CRYSTAL, inventory)):
        return false
    meta["player"] = {"inventory": inventory.serialize()}
    meta["brocaco_keys"] = {MINE: true}
    return true


func _cbt1_and_seals(meta: Dictionary, pristine: Dictionary) -> bool:
    var rest := meta.duplicate(true)
    rest.erase(Barao.META_KEY)
    var inventory := Inventory.new()
    inventory.deserialize(rest.get("player", {}).get("inventory", []))
    return (rest == pristine and int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1
        and inventory.count_of(Ids.BROCACO_SEAL) == 1 and inventory.count_of(Ids.BROTA_SEAL) == 1
        and inventory.count_of(Ids.VITRAL_SEAL) == 1 and Brocaco.is_defeated(meta, MINE)
        and not Brocaco.is_pending(meta, MINE) and Brota.is_defeated(meta, ROOTS) and Vitral.is_defeated(meta, CRYSTAL)
        and not BrotaReward.is_pending(meta, ROOTS) and not VitralReward.is_pending(meta, CRYSTAL))


func _water_byte(c: Vector3i) -> int:
    return (c.x & 15) + ((c.z & 15) << 4) + (c.y << 8)


func _chunk_key(c: Vector3i) -> Vector2i:
    return Vector2i(c.x >> 4, c.z >> 4)


func _write_basin(folder: String, generator: RefCounted) -> Dictionary:
    var saved := {}
    for key: Vector2i in BASIN_CHUNKS:
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        if not Storage.write_chunk(folder, key.x, key.y, chunk.blocks):
            return {}
        var raw := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
        if raw.size() < 4 or raw.decode_u32(0) != Storage.MAGIC:
            return {}
        saved[key] = {"voxels": chunk.blocks, "file": raw}
    return saved


func _basin_unchanged(folder: String, baseline: Dictionary, water_cell: Vector3i) -> bool:
    for key: Vector2i in baseline:
        var read := Storage.read_checked(folder, key.x, key.y)
        if (read.error != OK or read.format != Storage.FORMAT_CBT1 or read.blocks != baseline[key].voxels
                or FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y)) != baseline[key].file):
            return false
        if key == _chunk_key(water_cell) and read.blocks[_water_byte(water_cell)] != Ids.WATER:
            return false
    return baseline.has(_chunk_key(water_cell))


func _check_lake_disk(saves, id: String) -> void:
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var meta: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(SEED, 1.0, false, int(meta.get("cave_layout", 0)),
        int(meta.get("silent_lakes_layout", 0)))
    var plan := Lake.plan(generator, A)
    if not _check(not plan.is_empty() and int(meta.get("silent_lakes_layout", 0)) == 1
            and _seed_seals(meta) and saves.save_meta(id, meta),
            "grava manifesto pre-Barão de mundo com Lagos, três vitórias e três selos"):
        return
    var water_cell: Vector3i = Vector3i(plan.lake_center.x, plan.water_y, plan.lake_center.z)
    var basin := _write_basin(folder, generator)
    if not _check(basin.size() == 2 and _basin_unchanged(folder, basin, water_cell),
            "dois chunks reais gravam a bacia em CBT1 e água no voxel previsto"):
        return
    var pristine: Dictionary = saves.load_meta(id)
    _check(_cbt1_and_seals(pristine, pristine) and not pristine.has(Barao.META_KEY)
        and not Barao.is_defeated(pristine, A), "mundo com lago anterior abre invicto e sem novo campo")

    meta = pristine.duplicate(true)
    _check(Barao.record_victory(meta, A) and not Barao.record_victory(meta, A)
        and not Barao.is_defeated(meta, B) and _cbt1_and_seals(meta, pristine) and saves.save_meta(id, meta),
        "vitória do Barão atualiza só seu campo no manifesto real")
    var reopened: Dictionary = saves.load_meta(id)
    _check(Barao.is_defeated(reopened, A) and not Barao.is_defeated(reopened, B)
        and not Barao.record_victory(reopened, A) and _cbt1_and_seals(reopened, pristine),
        "reabre a primeira vitória sem duplicar e sem perder os selos anteriores")
    _check(Barao.record_victory(reopened, B) and not Barao.is_defeated(reopened, UNVISITED)
        and saves.save_meta(id, reopened) and saves.save_meta(id, reopened),
        "salva vitória em outro lago no primário e no backup")
    _check(DirAccess.remove_absolute(path) == OK, "simula ausência do primário antes da recuperação")
    var recovered: Dictionary = saves.load_meta(id)
    _check(Barao.is_defeated(recovered, A) and Barao.is_defeated(recovered, B)
        and not Barao.is_defeated(recovered, UNVISITED) and _cbt1_and_seals(recovered, pristine)
        and saves.save_meta(id, recovered), "backup preserva as duas vitórias e os três selos antigos")
    _check(_basin_unchanged(folder, basin, water_cell),
        "nenhum byte de água, voxel ou arquivo CBT1 mudou após vitória/reabertura/backup")


func _check_legacy(saves, id: String) -> void:
    var meta: Dictionary = saves.load_meta(id)
    # Ausência da opção de Lagos é o estado do manifesto v3 anterior aos Lagos.
    meta.erase("silent_lakes_layout")
    if not _check(_seed_seals(meta) and saves.save_meta(id, meta), "instala save v3 anterior aos Lagos"):
        return
    var legacy: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(SEED, 1.0, false, int(legacy.get("cave_layout", 0)),
        int(legacy.get("silent_lakes_layout", 0)))
    _check(Lake.plan(generator, A).is_empty() and not legacy.has(Barao.META_KEY)
        and not Barao.is_defeated(legacy, A) and _cbt1_and_seals(legacy, legacy)
        and saves.save_meta(id, legacy), "sem opt-in, o plano do lago fica ausente e o manifesto preserva selos e versão")
    var reopened: Dictionary = saves.load_meta(id)
    _check(not reopened.has(Barao.META_KEY) and not reopened.has("silent_lakes_layout")
        and _cbt1_and_seals(reopened, legacy), "reabrir mundo legado continua sem os dois campos opt-in")


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check_regions()
    var saves := root.get_node("SaveManager")
    var lake_id: String = saves.create_world("qa_barao_lake_%d" % OS.get_process_id(), SEED, Ids.MODE_SURVIVAL, 0, 2)
    if _check(not lake_id.is_empty(), "cria mundo normal novo para fixture do lago"):
        _check_lake_disk(saves, lake_id)
        saves.delete_world(lake_id)
    var old_id: String = saves.create_world("qa_barao_old_%d" % OS.get_process_id(), SEED, Ids.MODE_SURVIVAL, 0, 2)
    if _check(not old_id.is_empty(), "cria pasta descartável para fixture pré-Lagos"):
        _check_legacy(saves, old_id)
        saves.delete_world(old_id)
    print("barao_progress: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
