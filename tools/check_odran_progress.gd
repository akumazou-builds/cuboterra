extends "res://tools/check_odran_ritual_progress.gd"
## Vitória final no mesmo manifesto e na mesma região do ritual. Não simula a luta.
const FinalBoss = preload("res://scripts/core/odran_progress.gd")
const Garden = preload("res://scripts/voxel/petrified_garden_plan.gd")
const GARDEN := Vector2i(0, 1)
const ANOTHER_GARDEN := Vector2i(-7, 11)
# SHA-256 do Jardim natural no checkout pré-confronto, seed 1557406479.
const GARDEN_VOXELS := {
    Vector2i(1, 12): "38d052e3c8634e77bf937be5c9671b2482b64989b8323e8aa70b94b483b5080b",
    Vector2i(2, 12): "c45adcc9fe25078a8cf458a220dd6a2e14b024070eb963241d0fb6f48cebb0f1",
    Vector2i(2, 13): "baf64d09036c9096a549e80924700af78a4920a5920250d6cafd2da0d071b5e1",
}


func _claims(meta: Dictionary, bag: Inventory, recent: bool) -> bool:
    if not _seed_wins(meta, recent):
        return false
    for bit: int in [5, 1, 4, 0, 3, 2]:
        if bit != 3 or recent:
            if not _take(meta, bag, bit):
                return false
    return true


func _prior_seals(meta: Dictionary, recent: bool) -> bool:
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    for i in CLAIM_SEALS.size():
        if inventory.count_of(CLAIM_SEALS[i]) != (0 if i == 3 and not recent else 1):
            return false
    return true


func _check_rules() -> void:
    var meta := {}
    _check(not FinalBoss.is_defeated(meta, GARDEN) and FinalBoss.victory_region(meta).is_empty()
        and not FinalBoss.record_victory(meta, GARDEN) and meta.is_empty(),
        "save legado invicto sem ritual não ganha campo novo")
    var bag := Inventory.new()
    if not _check(_claims(meta, bag, true) and Ritual.is_ready(meta), "seis concessões legítimas reunidas"):
        return
    _check(not FinalBoss.record_victory(meta, GARDEN) and not meta.has(FinalBoss.META_KEY),
        "seis concessões sem armar o ritual não autorizam registrar vitória")
    _check(Ritual.arm(meta, GARDEN) and not FinalBoss.record_victory(meta, ANOTHER_GARDEN)
        and not meta.has(FinalBoss.META_KEY), "ritual em região diferente não autoriza a vitória")
    var missing := meta.duplicate(true)
    missing.erase(BaraoReward.META_KEY)
    _check(Ritual.mask(missing) == 55 and not Ritual.is_armed(missing, GARDEN)
        and not FinalBoss.record_victory(missing, GARDEN) and not missing.has(FinalBoss.META_KEY),
        "ritual canônico sem a sexta concessão não afirma vitória")
    var broken_gate := meta.duplicate(true)
    broken_gate[Ritual.META_KEY] = "00,1"
    _check(not FinalBoss.record_victory(broken_gate, GARDEN), "ritual malformado não pode autorizar vitória")
    var rejected := true
    for malformed: Variant in [0, true, null, "", "00,1", "0,+1", "0,1 ", "-7,11", Vector2i(0, 1), {"0,1": true}]:
        var broken_victory := meta.duplicate(true)
        broken_victory[FinalBoss.META_KEY] = malformed
        rejected = (rejected and FinalBoss.victory_region(broken_victory).is_empty()
            and not FinalBoss.is_defeated(broken_victory, GARDEN))
    _check(rejected, "valores inválidos ou de outra região não se passam por uma vitória salva")

    bag.clear()
    meta["player"] = {"inventory": bag.serialize()}
    var original := meta.duplicate(true)
    _check(FinalBoss.record_victory(meta, GARDEN) and FinalBoss.victory_region(meta) == "0,1"
        and FinalBoss.is_defeated(meta, GARDEN) and not FinalBoss.is_defeated(meta, ANOTHER_GARDEN),
        "recebe vitória única canônica com seis concessões mesmo sem itens na mochila")
    var won := meta.duplicate(true)
    _check(not FinalBoss.record_victory(meta, GARDEN) and not FinalBoss.record_victory(meta, ANOTHER_GARDEN)
        and meta == won, "repetição não regrava nem transfere a vitória")
    won.erase(BaraoReward.META_KEY)
    _check(FinalBoss.is_defeated(won, GARDEN) and not FinalBoss.record_victory(won, GARDEN),
        "uma vitória já persistida fica histórica mesmo se perder a evidência de uma concessão")
    meta.erase(FinalBoss.META_KEY)
    _check(meta == original, "helper só adiciona o campo da vitória, sem tocar rito, inventário ou concessões")


func _write_garden(folder: String, generator: RefCounted) -> Dictionary:
    var files := {}
    for key: Vector2i in GARDEN_VOXELS:
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        if _voxel_sha(chunk.blocks) != GARDEN_VOXELS[key] or not Storage.write_chunk(folder, key.x, key.y, chunk.blocks):
            return {}
        var raw := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
        if raw.size() < 4 or raw.decode_u32(0) != Storage.MAGIC:
            return {}
        files[key] = raw
    return files


func _garden_untouched(folder: String, files: Dictionary) -> bool:
    for key: Vector2i in GARDEN_VOXELS:
        var read := Storage.read_checked(folder, key.x, key.y)
        if (read.error != OK or read.format != Storage.FORMAT_CBT1 or _voxel_sha(read.blocks) != GARDEN_VOXELS[key]
                or FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y)) != files.get(key)):
            return false
    return true


func _same_snapshot(meta: Dictionary, baseline: Dictionary, recent: bool) -> bool:
    var rest := meta.duplicate(true)
    rest.erase(FinalBoss.META_KEY)
    return (rest == baseline and _prior_seals(meta, recent)
        and int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1)


func _disk_legacy(saves, id: String) -> void:
    var meta: Dictionary = saves.load_meta(id)
    meta.erase("silent_lakes_layout")
    var bag := Inventory.new()
    if not _check(_claims(meta, bag, false), "pré-Lagos prepara só os cinco selos realmente acessíveis"):
        return
    meta["player"] = {"inventory": bag.serialize()}
    if not _check(saves.save_meta(id, meta) and saves.save_meta(id, meta), "grava manifesto v3 pré-Lagos sem rito nem vitória"):
        return
    var legacy: Dictionary = saves.load_meta(id)
    var initial := legacy.duplicate(true)
    var forged := legacy.duplicate(true)
    forged[Ritual.META_KEY] = "0,1"
    _check(Ritual.mask(legacy) == 55 and not FinalBoss.record_victory(legacy, GARDEN)
        and not FinalBoss.record_victory(forged, GARDEN) and not forged.has(FinalBoss.META_KEY)
        and legacy == initial and _same_snapshot(legacy, initial, false),
        "legado sem Maré não ganha vitória, mesmo se o texto de rito for inserido")
    var path: String = saves.world_path(id).path_join("world.json")
    _check(DirAccess.remove_absolute(path) == OK and saves.load_meta(id) == initial
        and not FinalBoss.is_defeated(saves.load_meta(id), GARDEN) and not saves.load_meta(id).has(BaraoReward.META_KEY),
        "reabrir pelo backup legado não cria o sexto selo nem campo de vitória")


func _disk_final(saves, id: String) -> void:
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var meta: Dictionary = saves.load_meta(id)
    var bag := Inventory.new()
    if not _check(_claims(meta, bag, true) and Ritual.arm(meta, GARDEN), "autoriza o Jardim de prova com todos os seis selos"):
        return
    meta["player"] = {"inventory": bag.serialize()}
    if not _check(saves.save_meta(id, meta) and saves.save_meta(id, meta), "grava v3/CBT1 já armado, antes da vitória"):
        return
    var baseline: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(SEED, 1.0, false, int(baseline.get("cave_layout", 0)),
        int(baseline.get("silent_lakes_layout", 0)))
    var garden := _write_garden(folder, generator)
    if not _check(not Garden.plan(generator, GARDEN).is_empty() and garden.size() == GARDEN_VOXELS.size(),
            "três chunks reais do Jardim mantêm os SHA da versão anterior ao confronto"):
        return
    meta = baseline.duplicate(true)
    _check(FinalBoss.record_victory(meta, GARDEN) and _same_snapshot(meta, baseline, true),
        "marca vitória no save armado sem consumir nenhum dos seis selos")
    if not _check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, meta),
            "simula falha de escrita pós-vitória"):
        return
    var old: Dictionary = saves.load_meta(id)
    _check(old == baseline and not FinalBoss.is_defeated(old, GARDEN) and _prior_seals(old, true)
        and FinalBoss.is_defeated(meta, GARDEN) and not FinalBoss.record_victory(meta, GARDEN),
        "disco ainda está invicto; sessão guarda vitória única e não consome selo")
    if not _check(DirAccess.remove_absolute(path + ".tmp") == OK and saves.save_meta(id, meta),
            "retentativa grava vitória e mesmas concessões no manifesto"):
        return
    var reopened: Dictionary = saves.load_meta(id)
    _check(FinalBoss.is_defeated(reopened, GARDEN) and not FinalBoss.record_victory(reopened, GARDEN)
        and _same_snapshot(reopened, baseline, true), "reabre vitória sem duplicação ou mudança de região")
    _check(saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK,
        "simula perda do primário com backup já vitorioso")
    var recovered: Dictionary = saves.load_meta(id)
    _check(FinalBoss.is_defeated(recovered, GARDEN) and not FinalBoss.is_defeated(recovered, ANOTHER_GARDEN)
        and _same_snapshot(recovered, baseline, true) and saves.save_meta(id, recovered),
        "backup recupera a mesma vitória e os seis selos sem versão nova")
    _check(_garden_untouched(folder, garden), "terreno do Jardim permanece CBT1 byte por byte após vitória e recuperação")


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check_rules()
    var saves := root.get_node("SaveManager")
    for recent: bool in [true, false]:
        var id: String = saves.create_world("qa_odran_fim_%d_%d" % [OS.get_process_id(), int(recent)],
            SEED, Ids.MODE_SURVIVAL, 0, 2)
        if not _check(not id.is_empty(), "cria pasta isolada v3/CBT1 para fixture"):
            continue
        if recent:
            _disk_final(saves, id)
        else:
            _disk_legacy(saves, id)
        saves.delete_world(id)
    print("odran_progress: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
