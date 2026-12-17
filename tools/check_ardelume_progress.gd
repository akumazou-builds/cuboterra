extends "res://tools/check_ferrum_progress.gd"
## Confere progresso aditivo e o terreno intacto; não simula a luta.
const Ardelume = preload("res://scripts/core/ardelume_progress.gd")
const FerrumReward = preload("res://scripts/core/ferrum_reward.gd")
const Furnace = preload("res://scripts/voxel/earth_furnace_plan.gd")
const FORNALHA := Vector2i(-1, 4)
const OTHER_FORNALHA := Vector2i(1, -7)
const PRIOR_BOSSES := [Brocaco.META_KEY, Brota.META_KEY, Vitral.META_KEY, Barao.META_KEY, Ferrum.META_KEY]
const PRIOR_SEALS := [Ids.BROCACO_SEAL, Ids.BROTA_SEAL, Ids.VITRAL_SEAL, Ids.BARAO_SEAL, Ids.FERRUM_SEAL]
const RAW_FURNACE := {
    Vector2i(-6, 34): "7d58130c914f1c403297cfec184831eb139ef3c367e8292c29da652ce31fce1f",
    Vector2i(-6, 35): "7bf321cd7283274ed107b3aa9a3904c63ae1b03da11f9866d89bee14d15b20ed",
    Vector2i(-5, 35): "2320412360d46ae624c265f5a93332dc2f80d7932c9cf17169c3eadedc03fb21",
}


func _check_ardelume_logic() -> void:
    var meta := {}
    _check(not Ardelume.is_defeated(meta, FORNALHA) and meta.is_empty(), "mundo pré-Ardelume começa invicto sem campo novo")
    _check(Brocaco.record_victory(meta, "-1,4") and Brota.record_victory(meta, FORNALHA)
        and Vitral.record_victory(meta, FORNALHA) and Barao.record_victory(meta, FORNALHA)
        and Ferrum.record_victory(meta, FORNALHA) and not Ardelume.is_defeated(meta, FORNALHA),
        "mesma chave de cinco chefes não empresta vitória a Ardelume")
    var baseline := meta.duplicate(true)
    _check(Ardelume.record_victory(meta, FORNALHA) and Ardelume.is_defeated(meta, &"-1,4")
        and not Ardelume.is_defeated(meta, OTHER_FORNALHA), "primeira vitória pertence só à Fornalha correspondente")
    var first := meta.duplicate(true)
    _check(not Ardelume.record_victory(meta, "-1,4") and meta == first, "sinal repetido não altera o registro")
    _check(Ardelume.record_victory(meta, OTHER_FORNALHA) and Ardelume.is_defeated(meta, FORNALHA)
        and Ardelume.is_defeated(meta, OTHER_FORNALHA) and not Ardelume.is_defeated(meta, ROOTS),
        "vitórias em duas regiões não derrotam uma terceira")
    var malformed := {Ardelume.META_KEY: {"-1,4": 1, "1,-7": true, "0,0": "true"}}
    _check(not Ardelume.is_defeated(malformed, FORNALHA) and not Ardelume.is_defeated(malformed, Vector2i.ZERO)
        and Ardelume.record_victory(malformed, FORNALHA) and Ardelume.is_defeated(malformed, OTHER_FORNALHA),
        "repara o bool só da região válida; inteiros e strings não dão vitória")
    malformed[Ardelume.META_KEY] = [true]
    _check(not Ardelume.is_defeated(malformed, FORNALHA) and Ardelume.record_victory(malformed, FORNALHA)
        and malformed[Ardelume.META_KEY] == {"-1,4": true}, "mapa inválido é reparado na primeira vitória")
    var rejected := true
    for key: Variant in [null, 4, Vector2(-1, 4), "", "-01,4", "-1,+4", "-1,4 ", "-1,4,0", "2147483648,0"]:
        if Ardelume.record_victory(meta, key) or Ardelume.is_defeated(meta, key):
            rejected = false
    _check(rejected and meta[Ardelume.META_KEY] == {"-1,4": true, "1,-7": true},
        "chaves incompatíveis ou não canônicas não gravam")
    _check(Ardelume.record_victory(meta, Vector2i(-2147483648, 2147483647))
        and Ardelume.is_defeated(meta, "-2147483648,2147483647"), "aceita os extremos das coordenadas Vector2i")
    meta.erase(Ardelume.META_KEY)
    _check(meta == baseline, "o campo novo não modifica outros chefes")


func _stage_previous(meta: Dictionary, recent: bool) -> bool:
    if not recent:
        # Mundo normal v3 da época pré-Lagos, com nenhum chefe ou troféu.
        meta.erase("silent_lakes_layout")
        return true
    if not _seed_previous(meta, true):
        return false
    var bag := Inventory.new()
    bag.deserialize(meta.player.inventory)
    if not Ferrum.record_victory(meta, GALLERY) or not FerrumReward.claim(meta, GALLERY, bag):
        return false
    meta.player.inventory = bag.serialize()
    return true


func _preserved(meta: Dictionary, baseline: Dictionary, recent: bool) -> bool:
    var rest := meta.duplicate(true)
    rest.erase(Ardelume.META_KEY)
    if (rest != baseline or int(meta.get("version", 0)) != 3 or Saves.chunk_format(meta) != Storage.FORMAT_CBT1
            or meta.has("silent_lakes_layout") != recent):
        return false
    var bag := Inventory.new()
    bag.deserialize(rest.get("player", {}).get("inventory", []))
    for seal: int in PRIOR_SEALS:
        if bag.count_of(seal) != int(recent):
            return false
    if not recent:
        for key: String in PRIOR_BOSSES:
            if rest.has(key):
                return false
        return true
    return (Brocaco.is_defeated(meta, MINE) and not Brocaco.is_pending(meta, MINE) and Brota.is_defeated(meta, ROOTS)
        and Vitral.is_defeated(meta, CRYSTAL) and Barao.is_defeated(meta, A) and Ferrum.is_defeated(meta, GALLERY))


func _snapshot_terrain(folder: String, generator: RefCounted) -> Dictionary:
    var files := {}
    for key: Vector2i in RAW_FURNACE:
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        if _voxel_sha(chunk.blocks) != RAW_FURNACE[key] or not Storage.write_chunk(folder, key.x, key.y, chunk.blocks):
            return {}
        var file := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
        if file.size() < 4 or file.decode_u32(0) != Storage.MAGIC:
            return {}
        files[key] = file
    return files


func _terrain_same(folder: String, files: Dictionary) -> bool:
    for key: Vector2i in RAW_FURNACE:
        var read := Storage.read_checked(folder, key.x, key.y)
        if (read.error != OK or read.format != Storage.FORMAT_CBT1 or _voxel_sha(read.blocks) != RAW_FURNACE[key]
                or FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y)) != files.get(key)):
            return false
    return true


func _disk_ardelume(saves, id: String, recent: bool) -> void:
    var label := "v3 com cinco selos" if recent else "v3 pré-Lagos sem troféus"
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var initial: Dictionary = saves.load_meta(id)
    if not _check(_stage_previous(initial, recent) and saves.save_meta(id, initial), "%s: salva a fixture anterior" % label):
        return
    var baseline: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(SEED, 1.0, false, int(baseline.get("cave_layout", 0)),
        int(baseline.get("silent_lakes_layout", 0)))
    var plan := Furnace.plan(generator, FORNALHA)
    var before := _snapshot_terrain(folder, generator)
    if not _check(not plan.is_empty() and before.size() == RAW_FURNACE.size() and _terrain_same(folder, before),
            "%s: Fornalha existe e seu terreno confere com os SHA anteriores" % label):
        return
    _check(not baseline.has(Ardelume.META_KEY) and not Ardelume.is_defeated(baseline, FORNALHA)
        and _preserved(baseline, baseline, recent), "%s: ausência do campo lê invicto" % label)
    var meta := baseline.duplicate(true)
    _check(Ardelume.record_victory(meta, FORNALHA) and not Ardelume.record_victory(meta, FORNALHA)
        and not Ardelume.is_defeated(meta, OTHER_FORNALHA) and _preserved(meta, baseline, recent)
        and saves.save_meta(id, meta), "%s: salva primeira vitória sem outro pré-requisito" % label)
    var reopened: Dictionary = saves.load_meta(id)
    _check(Ardelume.is_defeated(reopened, FORNALHA) and _preserved(reopened, baseline, recent)
        and not Ardelume.is_defeated(reopened, OTHER_FORNALHA), "%s: reabre vitória e preserva mochila" % label)
    _check(Ardelume.record_victory(reopened, OTHER_FORNALHA) and saves.save_meta(id, reopened)
        and saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK,
        "%s: duas vitórias chegam ao backup; simula ausência do primário" % label)
    var recovered: Dictionary = saves.load_meta(id)
    _check(Ardelume.is_defeated(recovered, FORNALHA) and Ardelume.is_defeated(recovered, OTHER_FORNALHA)
        and not Ardelume.is_defeated(recovered, ROOTS) and _preserved(recovered, baseline, recent)
        and saves.save_meta(id, recovered), "%s: recupera as vitórias sem ampliar a progressão anterior" % label)
    _check(_terrain_same(folder, before), "%s: todos os voxels e bytes CBT1 continuam idênticos" % label)


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check_ardelume_logic()
    var saves := root.get_node("SaveManager")
    for recent: bool in [true, false]:
        var id: String = saves.create_world("qa_ardelume_%d_%d" % [OS.get_process_id(), int(recent)],
            SEED, Ids.MODE_SURVIVAL, 0, 2)
        if _check(not id.is_empty(), "cria mundo descartável CBT1"):
            _disk_ardelume(saves, id, recent)
            saves.delete_world(id)
    print("ardelume_progress: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
