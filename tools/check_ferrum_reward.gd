extends "res://tools/check_ferrum_progress.gd"
## Usa os chunks de referência da Ferrugem, do Lago e da Catedral, sem simular combate.
const Reward = preload("res://scripts/core/ferrum_reward.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const CATHEDRAL_CHUNK := Vector2i(-27, 26)
const CATHEDRAL_SHA := "8267cbc2e6e50ba150963c7a2816fe4f7d17601e8476dfdca9d315d5052f20d0"


func _seal_counts(inventory: Inventory, tide: bool, magnetite: bool) -> bool:
    return (inventory.count_of(Ids.BROCACO_SEAL) == 1 and inventory.count_of(Ids.BROTA_SEAL) == 1
        and inventory.count_of(Ids.VITRAL_SEAL) == 1 and inventory.count_of(Ids.BARAO_SEAL) == int(tide)
        and inventory.count_of(Ids.FERRUM_SEAL) == int(magnetite))


func _check_magnetite_first() -> void:
    var meta := {}
    var inventory := Inventory.new()
    _check(not Reward.claim(meta, GALLERY, inventory) and not Reward.is_pending(meta, GALLERY) and meta.is_empty(),
        "sem Ferrúm vencido, não nasce prêmio nem flag")
    _check(Ferrum.record_victory(meta, GALLERY) and Ferrum.record_victory(meta, OTHER_GALLERY)
        and Brocaco.record_victory(meta, MINE) and Brota.record_victory(meta, ROOTS) and Vitral.record_victory(meta, CRYSTAL)
        and Barao.record_victory(meta, A) and Reward.is_pending(meta, GALLERY) and Reward.is_pending(meta, OTHER_GALLERY)
        and not meta.has(Reward.META_KEY), "vitória antiga em qualquer Galeria deixa Magnetita pendente")
    var first := meta.duplicate(true)
    inventory.add_item(Ids.STONE, Inventory.SIZE * ItemDB.max_stack(Ids.STONE))
    var full := inventory.serialize()
    _check(not Reward.claim(meta, GALLERY, inventory) and not Reward.claim(meta, GALLERY, null)
        and not Reward.claim(meta, CRYSTAL, inventory) and meta == first and inventory.serialize() == full,
        "mochila cheia, mochila ausente ou tema invicto não consomem a coleta")
    inventory.consume_from_slot(0, ItemDB.max_stack(Ids.STONE))
    var observed := {"signals": 0, "pair": false, "dup": true}
    var listener := func() -> void:
        observed.signals += 1
        if int(observed.signals) == 1:
            observed.pair = meta.get(Reward.META_KEY) == true and inventory.count_of(Ids.FERRUM_SEAL) == 1
            observed.dup = Reward.claim(meta, GALLERY, inventory) or Reward.claim(meta, OTHER_GALLERY, inventory)
    inventory.changed.connect(listener)
    _check(Reward.claim(meta, GALLERY, inventory) and observed.signals == 1 and observed.pair and not observed.dup,
        "sinal reentrante observa flag/item juntos e não pega em outra Galeria")
    inventory.changed.disconnect(listener)
    _check(Brocaco.is_pending(meta, MINE) and BrotaReward.is_pending(meta, ROOTS)
        and VitralReward.is_pending(meta, CRYSTAL) and BaraoReward.is_pending(meta, A)
        and not Reward.is_pending(meta, GALLERY) and not Reward.is_pending(meta, OTHER_GALLERY),
        "coletar Magnetita primeiro conserva as outras quatro pendências")
    for slot: int in [1, 2, 3, 4]:
        inventory.consume_from_slot(slot, ItemDB.max_stack(Ids.STONE))
    _check(Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL) and BrotaReward.claim(meta, ROOTS, inventory)
        and VitralReward.claim(meta, CRYSTAL, inventory) and BaraoReward.claim(meta, A, inventory)
        and _seal_counts(inventory, true, true), "cinco selos coexistem quando Magnetita entra primeiro")
    _check(not Reward.claim(meta, GALLERY, inventory) and not Reward.claim(meta, OTHER_GALLERY, inventory)
        and not Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL) and not BrotaReward.claim(meta, ROOTS, inventory)
        and not VitralReward.claim(meta, CRYSTAL, inventory) and not BaraoReward.claim(meta, A, inventory)
        and meta[Ferrum.META_KEY] == first[Ferrum.META_KEY], "nenhum selo duplica ou altera vitória regional")
    _check(inventory.remove_item(Ids.FERRUM_SEAL, 1) and not Reward.claim(meta, OTHER_GALLERY, inventory)
        and _seal_counts(inventory, true, false), "perder Magnetita não autoriza nova coleta naquele mundo")
    _check(Reward.claim(first.duplicate(true), OTHER_GALLERY, Inventory.new()),
        "outro mundo pode conceder sua própria Magnetita")


func _match_snapshot(meta: Dictionary, baseline: Dictionary, with_lakes: bool, claimed: bool) -> bool:
    if not meta.has("player") or not baseline.has("player"):
        return false
    var rest := meta.duplicate(true)
    rest.erase(Reward.META_KEY)
    var inventory := Inventory.new()
    var serialized: Array = rest.player.inventory
    inventory.deserialize(serialized)
    # Compara a mochila inteira descontando somente a Magnetita nova.
    for slot: int in serialized.size():
        var stack: Variant = serialized[slot]
        if stack is Array and not stack.is_empty() and int(stack[0]) == Ids.FERRUM_SEAL:
            serialized[slot] = null
    var remaining := Inventory.new()
    var expected := Inventory.new()
    remaining.deserialize(serialized)
    expected.deserialize(baseline.player.inventory)
    var normalized := baseline.duplicate(true)
    rest.player.inventory = remaining.serialize()
    normalized.player.inventory = expected.serialize()
    return (rest == normalized and _seal_counts(inventory, with_lakes, claimed)
        and meta.has(Reward.META_KEY) == claimed and (not claimed or meta.get(Reward.META_KEY) == true)
        and Reward.is_pending(meta, GALLERY) != claimed and Reward.is_pending(meta, OTHER_GALLERY) != claimed
        and int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1)


func _crystal_unchanged(folder: String, file_before: PackedByteArray) -> bool:
    var read := Storage.read_checked(folder, CATHEDRAL_CHUNK.x, CATHEDRAL_CHUNK.y)
    return (read.error == OK and read.format == Storage.FORMAT_CBT1 and _voxel_sha(read.blocks) == CATHEDRAL_SHA
        and FileAccess.get_file_as_bytes(Storage.chunk_path(folder, CATHEDRAL_CHUNK.x, CATHEDRAL_CHUNK.y)) == file_before)


func _check_disk_claim(saves, id: String, with_lakes: bool) -> void:
    var label := "com Lagos" if with_lakes else "pré-Lagos"
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var meta: Dictionary = saves.load_meta(id)
    if not _check(_seed_previous(meta, with_lakes) and Ferrum.record_victory(meta, GALLERY)
            and Ferrum.record_victory(meta, OTHER_GALLERY) and saves.save_meta(id, meta) and saves.save_meta(id, meta),
            "%s: instala v3 anterior à Magnetita com os progressos existentes" % label):
        return
    var baseline: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(SEED, 1.0, false, int(meta.get("cave_layout", 0)),
        int(meta.get("silent_lakes_layout", 0)))
    var gallery := _write_gallery(folder, generator)
    var cathedral := Chunk.new(CATHEDRAL_CHUNK.x, CATHEDRAL_CHUNK.y)
    generator.generate_chunk(cathedral)
    if not _check(gallery.size() == GALLERY_VOXELS.size() and not Rust.plan(generator, GALLERY).is_empty()
            and not Crystal.plan(generator, CRYSTAL).is_empty() and _voxel_sha(cathedral.blocks) == CATHEDRAL_SHA
            and Storage.write_chunk(folder, CATHEDRAL_CHUNK.x, CATHEDRAL_CHUNK.y, cathedral.blocks),
            "%s: três chunks da Galeria e um da Catedral mantêm os hashes anteriores" % label):
        return
    var crystal_before := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, CATHEDRAL_CHUNK.x, CATHEDRAL_CHUNK.y))
    var basin := {}
    var water_cell := Vector3i.ZERO
    if with_lakes:
        var lake := Lake.plan(generator, A)
        if not _check(not lake.is_empty(), "a mesma seed também conserva o plano do Lago"):
            return
        basin = _write_basin(folder, generator)
        water_cell = Vector3i(lake.lake_center.x, lake.water_y, lake.lake_center.z)
        if not _check(basin.size() == 2 and _basin_unchanged(folder, basin, water_cell), "dois chunks CBT1 guardam a água"):
            return

    meta = baseline.duplicate(true)
    var inventory := Inventory.new()
    inventory.deserialize(meta.player.inventory)
    _check(_match_snapshot(baseline, baseline, with_lakes, false) and Reward.claim(meta, OTHER_GALLERY, inventory),
        "%s: vitória anterior permite Magnetita sem depender da coleta dos outros ou da flag de Lagos" % label)
    meta.player.inventory = inventory.serialize()
    if with_lakes:
        if not _check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, meta),
                "simula falha de gravação do quinto selo"):
            return
        _check(_match_snapshot(saves.load_meta(id), baseline, true, false),
            "durante a falha, disco mantém os quatro selos anteriores e Magnetita pendente")
        _check(_match_snapshot(meta, baseline, true, true) and not Reward.claim(meta, GALLERY, inventory),
            "a sessão mantém os cinco selos e não duplica Magnetita durante a falha")
        if not _check(DirAccess.remove_absolute(path + ".tmp") == OK, "libera retentativa após falha de escrita"):
            return
    if not _check(saves.save_meta(id, meta), "%s: confirma pilha e flag juntas no manifesto" % label):
        return
    var reopened: Dictionary = saves.load_meta(id)
    _check(_match_snapshot(reopened, baseline, with_lakes, true),
        "%s: reabre com Magnetita e todos os selos anteriores intactos" % label)
    _check(saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK
        and _match_snapshot(saves.load_meta(id), baseline, with_lakes, true),
        "%s: backup recupera todos os selos sem segunda concessão natural" % label)
    _check(_same_gallery(folder, gallery) and _crystal_unchanged(folder, crystal_before)
        and (not with_lakes or _basin_unchanged(folder, basin, water_cell)),
        "%s: galeria, terreno da Catedral e água existente mantêm os mesmos bytes CBT1" % label)
    _check(saves.load_meta(id).has("silent_lakes_layout") == with_lakes,
        "%s: salvar a Magnetita não converte layout nem injeta opção de Lagos" % label)


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check(Ids.FERRUM_SEAL == 393 and ItemDB.is_valid(Ids.FERRUM_SEAL) and not ItemDB.is_block(Ids.FERRUM_SEAL)
        and ItemDB.max_stack(Ids.FERRUM_SEAL) == 1, "393 registrado como item de uma pilha, não voxel")
    _check_magnetite_first()
    var saves := root.get_node("SaveManager")
    for with_lakes: bool in [true, false]:
        var id: String = saves.create_world("qa_magnetita_%d_%d" % [OS.get_process_id(), int(with_lakes)],
            SEED, Ids.MODE_SURVIVAL, 0, 2)
        if _check(not id.is_empty(), "cria perfil descartável de world v3"):
            _check_disk_claim(saves, id, with_lakes)
            saves.delete_world(id)
    print("ferrum_reward: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
