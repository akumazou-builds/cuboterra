extends "res://tools/check_barao_progress.gd"
## Vitória regional de Ferrúm, independe de Lagos e não mexe em chunks ou recompensas.
const Ferrum = preload("res://scripts/core/ferrum_progress.gd")
const BaraoReward = preload("res://scripts/core/barao_reward.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const GALLERY := Vector2i(-2, 4)
const OTHER_GALLERY := Vector2i(-3, 4)
# Referência pré-Ferrúm do teste Ferruginosas: mesma semente, layout 2/Godot 4.7.2.
const GALLERY_VOXELS := {
    Vector2i(-14, 35): "6b529f660f67952f2889d5b5eb8573b23d0bc6fdcb6d879bf19de2a9a15216eb",
    Vector2i(-13, 35): "d527d23f35579de0798b1bf4fecc52463aa1d01384fd0aa37b17876c247e4e53",
    Vector2i(-12, 36): "269c0f8e2b6a5ef37b5df6e8f5b4b6dd821c7227cc1f60eb9a5e5158d9f39522",
}


func _check_ferrum_regions() -> void:
    var old := {}
    _check(not Ferrum.is_defeated(old, GALLERY) and old.is_empty(),
        "meta anterior não nasce com vitória de Ferrúm")
    _check(Brocaco.record_victory(old, "-2,4") and Brota.record_victory(old, GALLERY)
        and Vitral.record_victory(old, GALLERY) and Barao.record_victory(old, GALLERY)
        and not Ferrum.is_defeated(old, GALLERY), "mesma chave de outros quatro chefes não equivale a vencer Ferrúm")
    var pristine := old.duplicate(true)
    _check(Ferrum.record_victory(old, GALLERY) and Ferrum.is_defeated(old, &"-2,4")
        and not Ferrum.is_defeated(old, OTHER_GALLERY), "marca primeira vitória só na Galeria correspondente")
    var first := old.duplicate(true)
    _check(not Ferrum.record_victory(old, "-2,4") and old == first, "sinal repetido não grava outra vitória")
    _check(Ferrum.record_victory(old, OTHER_GALLERY) and Ferrum.is_defeated(old, GALLERY)
        and not Ferrum.is_defeated(old, ROOTS), "segunda Galeria ainda é independente")
    var malformed := {Ferrum.META_KEY: {"-2,4": "true", "-3,4": true, "0,0": 1}}
    _check(not Ferrum.is_defeated(malformed, GALLERY) and not Ferrum.is_defeated(malformed, Vector2i.ZERO)
        and Ferrum.record_victory(malformed, GALLERY) and Ferrum.is_defeated(malformed, OTHER_GALLERY),
        "só true booleano conta; reparar região não apaga vitória válida vizinha")
    malformed[Ferrum.META_KEY] = [true]
    _check(not Ferrum.is_defeated(malformed, GALLERY) and Ferrum.record_victory(malformed, GALLERY)
        and malformed[Ferrum.META_KEY] == {"-2,4": true}, "mapa inválido pode ser reparado ao vencer")
    var accepted := false
    for key: Variant in [null, 4, Vector2(-2, 4), "", "-02,4", "-2,04", "-2,+4", "-2,4 ", "-2,4,0", "0,2147483648"]:
        if Ferrum.record_victory(old, key) or Ferrum.is_defeated(old, key):
            accepted = true
    _check(not accepted and old[Ferrum.META_KEY] == {"-2,4": true, "-3,4": true},
        "chaves não canônicas e coordenadas fora do intervalo não gravam")
    _check(Ferrum.record_victory(old, Vector2i(-2147483648, 2147483647))
        and Ferrum.is_defeated(old, "-2147483648,2147483647"), "regiões canônicas aceitam os limites de Vector2i")
    old.erase(Ferrum.META_KEY)
    _check(old == pristine, "metadados dos quatro chefes anteriores permanecem idênticos")


func _seed_previous(meta: Dictionary, with_lakes: bool) -> bool:
    if not _seed_seals(meta):
        return false
    if not with_lakes:
        # Layout 2 v3 já existia antes do lançamento dos Lagos.
        meta.erase("silent_lakes_layout")
        return true
    var bag := Inventory.new()
    bag.deserialize(meta.player.inventory)
    if not Barao.record_victory(meta, A) or not BaraoReward.claim(meta, A, bag):
        return false
    meta.player.inventory = bag.serialize()
    return true


func _same_previous(meta: Dictionary, baseline: Dictionary, with_lakes: bool) -> bool:
    var other := meta.duplicate(true)
    other.erase(Ferrum.META_KEY)
    var inventory := Inventory.new()
    inventory.deserialize(other.get("player", {}).get("inventory", []))
    return (other == baseline and int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1
        and inventory.count_of(Ids.BROCACO_SEAL) == 1 and inventory.count_of(Ids.BROTA_SEAL) == 1
        and inventory.count_of(Ids.VITRAL_SEAL) == 1 and inventory.count_of(Ids.BARAO_SEAL) == int(with_lakes)
        and Brocaco.is_defeated(meta, MINE) and not Brocaco.is_pending(meta, MINE)
        and Brota.is_defeated(meta, ROOTS) and Vitral.is_defeated(meta, CRYSTAL)
        and Barao.is_defeated(meta, A) == with_lakes and not BaraoReward.is_pending(meta, A)
        and meta.has("silent_lakes_layout") == with_lakes)


func _voxel_sha(data: PackedByteArray) -> String:
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(data)
    return hash.finish().hex_encode()


func _write_gallery(folder: String, generator: RefCounted) -> Dictionary:
    var bins := {}
    for key: Vector2i in GALLERY_VOXELS:
        var chunk := Chunk.new(key.x, key.y)
        generator.generate_chunk(chunk)
        if _voxel_sha(chunk.blocks) != GALLERY_VOXELS[key] or not Storage.write_chunk(folder, key.x, key.y, chunk.blocks):
            return {}
        var raw := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
        if raw.size() < 4 or raw.decode_u32(0) != Storage.MAGIC:
            return {}
        bins[key] = raw
    return bins


func _same_gallery(folder: String, bins: Dictionary) -> bool:
    for key: Vector2i in GALLERY_VOXELS:
        var read := Storage.read_checked(folder, key.x, key.y)
        if (read.error != OK or read.format != Storage.FORMAT_CBT1 or _voxel_sha(read.blocks) != GALLERY_VOXELS[key]
                or FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y)) != bins.get(key)):
            return false
    return true


func _check_ferrum_disk(saves, id: String, with_lakes: bool) -> void:
    var label := "com Lagos" if with_lakes else "legado sem Lagos"
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var initial: Dictionary = saves.load_meta(id)
    if not _check(_seed_previous(initial, with_lakes) and saves.save_meta(id, initial),
            "%s: manifesto v3 montado com os progressos anteriores disponíveis" % label):
        return
    var baseline: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(SEED, 1.0, false, int(baseline.get("cave_layout", 0)),
        int(baseline.get("silent_lakes_layout", 0)))
    var plan := Rust.plan(generator, GALLERY)
    var bins := _write_gallery(folder, generator)
    if not _check(not plan.is_empty() and bins.size() == GALLERY_VOXELS.size() and _same_gallery(folder, bins),
            "%s: Ferrugem existe e os três chunks batem com o SHA anterior" % label):
        return
    var basin := {}
    var water_cell := Vector3i.ZERO
    if with_lakes:
        var lake := Lake.plan(generator, A)
        if not _check(not lake.is_empty(), "o save recente também contém o Lago de referência"):
            return
        water_cell = Vector3i(lake.lake_center.x, lake.water_y, lake.lake_center.z)
        basin = _write_basin(folder, generator)
        if not _check(basin.size() == 2 and _basin_unchanged(folder, basin, water_cell),
                "dois chunks CBT1 da água também estão gravados"):
            return

    _check(not baseline.has(Ferrum.META_KEY) and not Ferrum.is_defeated(baseline, GALLERY)
        and _same_previous(baseline, baseline, with_lakes), "%s: reabre invicto, sem novo campo ou item" % label)
    var meta := baseline.duplicate(true)
    _check(Ferrum.record_victory(meta, GALLERY) and not Ferrum.record_victory(meta, GALLERY)
        and _same_previous(meta, baseline, with_lakes) and saves.save_meta(id, meta),
        "%s: vitória escreve só Ferrúm, sem depender da opção de Lagos" % label)
    var reopened: Dictionary = saves.load_meta(id)
    _check(Ferrum.is_defeated(reopened, GALLERY) and not Ferrum.is_defeated(reopened, OTHER_GALLERY)
        and _same_previous(reopened, baseline, with_lakes), "%s: reabre vitória regional com inventário intacto" % label)
    _check(Ferrum.record_victory(reopened, OTHER_GALLERY) and saves.save_meta(id, reopened)
        and saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK,
        "%s: duas vitórias confirmadas no backup; simula ausência do primário" % label)
    var recovered: Dictionary = saves.load_meta(id)
    _check(Ferrum.is_defeated(recovered, GALLERY) and Ferrum.is_defeated(recovered, OTHER_GALLERY)
        and not Ferrum.is_defeated(recovered, ROOTS) and _same_previous(recovered, baseline, with_lakes)
        and saves.save_meta(id, recovered), "%s: backup recupera vitórias, selos e flags sem migração" % label)
    _check(_same_gallery(folder, bins) and (not with_lakes or _basin_unchanged(folder, basin, water_cell)),
        "%s: reabrir e restaurar não gravam nenhum byte de Galeria ou lago" % label)


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check_ferrum_regions()
    var saves := root.get_node("SaveManager")
    for with_lakes: bool in [true, false]:
        var id: String = saves.create_world("qa_ferrum_%d_%d" % [OS.get_process_id(), int(with_lakes)],
            SEED, Ids.MODE_SURVIVAL, 0, 2)
        if _check(not id.is_empty(), "cria fixture v3 %s" % ("com Lagos" if with_lakes else "sem Lagos")):
            _check_ferrum_disk(saves, id, with_lakes)
            saves.delete_world(id)
    print("ferrum_progress: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
