extends "res://tools/check_ardelume_progress.gd"
## Verifica seis selos naturais e a atomicidade do manifesto; não simula combate.
const Reward = preload("res://scripts/core/ardelume_reward.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")


func _counts(inventory: Inventory, previous: bool, embers: bool) -> bool:
    for seal: int in PRIOR_SEALS:
        if inventory.count_of(seal) != int(previous):
            return false
    return inventory.count_of(Ids.ARDELUME_SEAL) == int(embers)


func _check_embers_first() -> void:
    var meta := {}
    var bag := Inventory.new()
    _check(not Reward.is_pending(meta, FORNALHA) and not Reward.claim(meta, FORNALHA, bag) and meta.is_empty(),
        "mundo invicto não ganha Brasa nem flag de coleta")
    _check(Ardelume.record_victory(meta, FORNALHA) and Ardelume.record_victory(meta, OTHER_FORNALHA)
        and Brocaco.record_victory(meta, MINE) and Brota.record_victory(meta, ROOTS)
        and Vitral.record_victory(meta, CRYSTAL) and Barao.record_victory(meta, A) and Ferrum.record_victory(meta, GALLERY)
        and not meta.has(Reward.META_KEY) and Reward.is_pending(meta, FORNALHA) and Reward.is_pending(meta, OTHER_FORNALHA),
        "duas vitórias anteriores oferecem uma Brasa no mundo")
    var baseline := meta.duplicate(true)
    bag.add_item(Ids.STONE, Inventory.SIZE * ItemDB.max_stack(Ids.STONE))
    var full := bag.serialize()
    _check(not Reward.claim(meta, FORNALHA, bag) and not Reward.claim(meta, FORNALHA, null)
        and not Reward.claim(meta, CRYSTAL, bag) and meta == baseline and bag.serialize() == full,
        "falta de espaço, mochila ausente ou Fornalha invicta mantêm o prêmio pendente")
    bag.consume_from_slot(0, ItemDB.max_stack(Ids.STONE))
    var observed := {"signals": 0, "pair": false, "duplicate": true}
    var witness := func() -> void:
        observed.signals += 1
        if int(observed.signals) == 1:
            observed.pair = meta.get(Reward.META_KEY) == true and bag.count_of(Ids.ARDELUME_SEAL) == 1
            observed.duplicate = Reward.claim(meta, FORNALHA, bag) or Reward.claim(meta, OTHER_FORNALHA, bag)
    bag.changed.connect(witness)
    _check(Reward.claim(meta, FORNALHA, bag) and observed.signals == 1 and observed.pair and not observed.duplicate,
        "listener reentrante observa flag e uma Brasa juntas sem premiar segunda Fornalha")
    bag.changed.disconnect(witness)
    _check(Brocaco.is_pending(meta, MINE) and BrotaReward.is_pending(meta, ROOTS)
        and VitralReward.is_pending(meta, CRYSTAL) and BaraoReward.is_pending(meta, A)
        and FerrumReward.is_pending(meta, GALLERY) and not Reward.is_pending(meta, FORNALHA)
        and not Reward.is_pending(meta, OTHER_FORNALHA),
        "Brasa coletada primeiro bloqueia só sua própria recompensa, não os outros cinco selos")
    for slot: int in [1, 2, 3, 4, 5]:
        bag.consume_from_slot(slot, ItemDB.max_stack(Ids.STONE))
    _check(Brocaco.claim(meta, MINE, bag, Ids.BROCACO_SEAL) and BrotaReward.claim(meta, ROOTS, bag)
        and VitralReward.claim(meta, CRYSTAL, bag) and BaraoReward.claim(meta, A, bag) and FerrumReward.claim(meta, GALLERY, bag)
        and _counts(bag, true, true), "seis selos coexistem quando Brasa é a primeira")
    _check(not Reward.claim(meta, OTHER_FORNALHA, bag) and not Brocaco.claim(meta, MINE, bag, Ids.BROCACO_SEAL)
        and not BrotaReward.claim(meta, ROOTS, bag) and not VitralReward.claim(meta, CRYSTAL, bag)
        and not BaraoReward.claim(meta, A, bag) and not FerrumReward.claim(meta, GALLERY, bag)
        and meta[Ardelume.META_KEY] == baseline[Ardelume.META_KEY], "sinais repetidos não duplicam prêmio nem mexem em vitórias")
    _check(bag.remove_item(Ids.ARDELUME_SEAL, 1) and not Reward.claim(meta, FORNALHA, bag) and _counts(bag, true, false),
        "perder a pilha de Brasa não reinicia sua recompensa mundial")
    _check(Reward.claim(baseline.duplicate(true), OTHER_FORNALHA, Inventory.new()),
        "outro mundo conserva sua coleta única de Brasa")


func _matches(meta: Dictionary, baseline: Dictionary, recent: bool, claimed: bool) -> bool:
    if not meta.has("player") or not baseline.has("player"):
        return false
    var rest := meta.duplicate(true)
    rest.erase(Reward.META_KEY)
    var bag := Inventory.new()
    var serialized: Array = rest.player.inventory
    bag.deserialize(serialized)
    for i: int in serialized.size():
        var stack: Variant = serialized[i]
        if stack is Array and not stack.is_empty() and int(stack[0]) == Ids.ARDELUME_SEAL:
            serialized[i] = null
    var remaining := Inventory.new()
    var expected := Inventory.new()
    remaining.deserialize(serialized)
    expected.deserialize(baseline.player.inventory)
    var normalized := baseline.duplicate(true)
    rest.player.inventory = remaining.serialize()
    normalized.player.inventory = expected.serialize()
    return (rest == normalized and _counts(bag, recent, claimed)
        and meta.has(Reward.META_KEY) == claimed and (not claimed or meta.get(Reward.META_KEY) == true)
        and Reward.is_pending(meta, FORNALHA) != claimed and Reward.is_pending(meta, OTHER_FORNALHA) != claimed
        and int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1)


func _pristine_without_barao(meta: Dictionary) -> bool:
    return (not meta.has("silent_lakes_layout") and not meta.has(Barao.META_KEY)
        and not meta.has(BaraoReward.META_KEY) and not Barao.is_defeated(meta, A))


func _disk_reward(saves, id: String, recent: bool) -> void:
    var label := "v3 recente" if recent else "v3 pré-Lagos"
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var meta: Dictionary = saves.load_meta(id)
    if not recent:
        meta["player"] = {"inventory": Inventory.new().serialize()}
    if not _check(_stage_previous(meta, recent) and Ardelume.record_victory(meta, FORNALHA)
            and Ardelume.record_victory(meta, OTHER_FORNALHA) and saves.save_meta(id, meta) and saves.save_meta(id, meta),
            "%s: grava o manifesto anterior à Brasa" % label):
        return
    var baseline: Dictionary = saves.load_meta(id)
    if not recent:
        _check(_pristine_without_barao(baseline), "legado não inventa Lago, vitória do Barão ou flag da Maré")
    var generator := Terrain.new(SEED, 1.0, false, int(baseline.get("cave_layout", 0)),
        int(baseline.get("silent_lakes_layout", 0)))
    var before := _snapshot_terrain(folder, generator)
    if not _check(not Furnace.plan(generator, FORNALHA).is_empty() and before.size() == RAW_FURNACE.size(),
            "%s: Fornalha existe e o SHA de terreno original corresponde" % label):
        return
    var lake_chunks := {}
    var water := Vector3i.ZERO
    if recent:
        var lake := Lake.plan(generator, A)
        if not _check(not lake.is_empty(), "save com cinco selos também mantém o lago natural"):
            return
        water = Vector3i(lake.lake_center.x, lake.water_y, lake.lake_center.z)
        lake_chunks = _write_basin(folder, generator)
        if not _check(lake_chunks.size() == 2 and _basin_unchanged(folder, lake_chunks, water), "snapshot de água v3/CBT1"):
            return

    meta = baseline.duplicate(true)
    var bag := Inventory.new()
    bag.deserialize(meta.player.inventory)
    _check(_matches(baseline, baseline, recent, false) and Reward.claim(meta, OTHER_FORNALHA, bag),
        "%s: Ardelume vencido anteriormente pode receber Brasa" % label)
    meta.player.inventory = bag.serialize()
    if recent:
        if not _check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, meta),
                "falha de IO injetada durante a coleta do sexto selo"):
            return
        _check(_matches(saves.load_meta(id), baseline, true, false),
            "falha mantém o par antigo no disco: cinco selos e Brasa pendente")
        _check(_matches(meta, baseline, true, true) and not Reward.claim(meta, FORNALHA, bag),
            "sessão retém os seis e não duplica a Brasa durante falha de disco")
        if not _check(DirAccess.remove_absolute(path + ".tmp") == OK, "libera nova gravação do manifesto"):
            return
    if not _check(saves.save_meta(id, meta), "%s: confirma flag e pilha juntas" % label):
        return
    var reopened: Dictionary = saves.load_meta(id)
    _check(_matches(reopened, baseline, recent, true), "%s: reabre Brasa e preserva a mochila inteira" % label)
    _check(saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK
        and _matches(saves.load_meta(id), baseline, recent, true), "%s: backup mantém a flag e todos os selos existentes" % label)
    _check(_terrain_same(folder, before) and (not recent or _basin_unchanged(folder, lake_chunks, water)),
        "%s: terreno e água existentes continuam byte por byte em CBT1" % label)
    if not recent:
        _check(_pristine_without_barao(saves.load_meta(id)), "legado coletou Brasa sem desbloquear ou inventar Barão")


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check(Ids.ARDELUME_SEAL == 394 and ItemDB.is_valid(Ids.ARDELUME_SEAL) and not ItemDB.is_block(Ids.ARDELUME_SEAL)
        and ItemDB.max_stack(Ids.ARDELUME_SEAL) == 1, "394 é item registrado, de uma pilha, não voxel")
    _check_embers_first()
    var saves := root.get_node("SaveManager")
    for recent: bool in [true, false]:
        var id: String = saves.create_world("qa_brasa_%d_%d" % [OS.get_process_id(), int(recent)],
            SEED, Ids.MODE_SURVIVAL, 0, 2)
        if _check(not id.is_empty(), "cria mundo v3 descartável"):
            _disk_reward(saves, id, recent)
            saves.delete_world(id)
    print("ardelume_reward: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
