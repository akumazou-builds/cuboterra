extends "res://tools/check_barao_progress.gd"
## Reusa a mesma bacia real da fixture de progresso. Não executa combate.
const Reward = preload("res://scripts/core/barao_reward.gd")
const Items = preload("res://scripts/systems/item_database.gd")


func _has_seals(inventory: Inventory, tide: int) -> bool:
    return (inventory.count_of(Ids.BROCACO_SEAL) == 1 and inventory.count_of(Ids.BROTA_SEAL) == 1
        and inventory.count_of(Ids.VITRAL_SEAL) == 1 and inventory.count_of(Ids.BARAO_SEAL) == tide)


func _check_reward() -> void:
    var meta := {}
    var inventory := Inventory.new()
    _check(not Reward.is_pending(meta, A) and not Reward.claim(meta, A, inventory) and meta.is_empty(),
        "sem derrota do Barão, não existe selo ou flag de coleta")
    _check(Barao.record_victory(meta, A) and Barao.record_victory(meta, B)
        and Brocaco.record_victory(meta, MINE) and Brota.record_victory(meta, ROOTS) and Vitral.record_victory(meta, CRYSTAL)
        and not meta.has(Reward.META_KEY) and Reward.is_pending(meta, A) and Reward.is_pending(meta, B),
        "duas vitórias anteriores no Barão deixam um selo pendente no mundo")
    var before := meta.duplicate(true)
    inventory.add_item(Ids.STONE, Inventory.SIZE * Items.max_stack(Ids.STONE))
    var full := inventory.serialize()
    _check(not Reward.claim(meta, A, inventory) and not Reward.claim(meta, B, null) and not Reward.claim(meta, UNVISITED, inventory)
        and meta == before and inventory.serialize() == full, "mochila cheia, ausente ou região invicta não consome selo")
    inventory.consume_from_slot(0, Items.max_stack(Ids.STONE))
    var observed := {"sig": 0, "pair": false, "duplicated": true}
    var watch := func() -> void:
        observed.sig += 1
        if int(observed.sig) == 1:
            observed.pair = meta.get(Reward.META_KEY) == true and inventory.count_of(Ids.BARAO_SEAL) == 1
            observed.duplicated = Reward.claim(meta, A, inventory) or Reward.claim(meta, B, inventory)
    inventory.changed.connect(watch)
    _check(Reward.claim(meta, A, inventory) and observed.sig == 1 and observed.pair and not observed.duplicated,
        "listener vê flag e item juntos; clique reentrante em qualquer lago não duplica prêmio")
    inventory.changed.disconnect(watch)
    _check(Brocaco.is_pending(meta, MINE) and BrotaReward.is_pending(meta, ROOTS) and VitralReward.is_pending(meta, CRYSTAL)
        and not Reward.is_pending(meta, A) and not Reward.is_pending(meta, B),
        "coletar Maré primeiro deixa os três outros selos pendentes")
    for slot: int in [1, 2, 3]:
        inventory.consume_from_slot(slot, Items.max_stack(Ids.STONE))
    _check(Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL) and BrotaReward.claim(meta, ROOTS, inventory)
        and VitralReward.claim(meta, CRYSTAL, inventory) and _has_seals(inventory, 1),
        "quatro selos coexistem em quatro pilhas naturais no mesmo mundo")
    _check(not Reward.claim(meta, A, inventory) and not Reward.claim(meta, B, inventory)
        and not Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL)
        and not BrotaReward.claim(meta, ROOTS, inventory) and not VitralReward.claim(meta, CRYSTAL, inventory),
        "nenhum dos selos tem segunda concessão naquele mundo")
    _check(meta[Barao.META_KEY] == before[Barao.META_KEY] and meta[Brota.META_KEY] == before[Brota.META_KEY]
        and meta[Vitral.META_KEY] == before[Vitral.META_KEY], "coletar não altera bools regionais")
    _check(inventory.remove_item(Ids.BARAO_SEAL, 1) and not Reward.claim(meta, B, inventory)
        and _has_seals(inventory, 0), "sumir a pilha não reabre a coleta de Maré neste mundo")
    var other := before.duplicate(true)
    _check(Reward.claim(other, B, Inventory.new()) and not Reward.is_pending(other, A),
        "outro mundo tem sua própria recompensa natural")


func _matches(meta: Dictionary, pristine: Dictionary, claimed: bool) -> bool:
    var rest := meta.duplicate(true)
    rest.erase(Reward.META_KEY)
    var bag := Inventory.new()
    var serialized: Array = rest.get("player", {}).get("inventory", [])
    bag.deserialize(serialized)
    for slot: int in serialized.size():
        var stack: Variant = serialized[slot]
        if stack is Array and not stack.is_empty() and int(stack[0]) == Ids.BARAO_SEAL:
            serialized[slot] = null
    # JSON devolve os números de cada pilha como floats; compare via a mesma
    # decodificação do inventário, inclusive no instante anterior à escrita.
    var expected := pristine.duplicate(true)
    var expected_bag := Inventory.new()
    var remaining_bag := Inventory.new()
    expected_bag.deserialize(expected.get("player", {}).get("inventory", []))
    remaining_bag.deserialize(serialized)
    if not rest.has("player") or not expected.has("player"):
        return false
    rest.player.inventory = remaining_bag.serialize()
    expected.player.inventory = expected_bag.serialize()
    return (rest == expected and Saves.chunk_format(meta) == Storage.FORMAT_CBT1 and int(meta.get("version", 0)) == 3
        and _has_seals(bag, int(claimed)) and meta.has(Reward.META_KEY) == claimed
        and (not claimed or meta.get(Reward.META_KEY) == true)
        and Reward.is_pending(meta, A) != claimed and Reward.is_pending(meta, B) != claimed)


func _check_reward_disk(saves, id: String) -> void:
    var path: String = saves.world_path(id).path_join("world.json")
    var folder: String = saves.world_path(id)
    var meta: Dictionary = saves.load_meta(id)
    var generator := Terrain.new(SEED, 1.0, false, int(meta.get("cave_layout", 0)),
        int(meta.get("silent_lakes_layout", 0)))
    var plan := Lake.plan(generator, A)
    if not _check(not plan.is_empty() and _seed_seals(meta) and Barao.record_victory(meta, A)
            and Barao.record_victory(meta, B) and saves.save_meta(id, meta) and saves.save_meta(id, meta),
            "instala manifesto v3 pré-Maré com três selos e duas vitórias do Barão"):
        return
    var water_cell: Vector3i = Vector3i(plan.lake_center.x, plan.water_y, plan.lake_center.z)
    var basin := _write_basin(folder, generator)
    if not _check(basin.size() == 2 and _basin_unchanged(folder, basin, water_cell),
            "dois chunks reais salvos em CBT1 com água antes de coletar"):
        return
    var pristine: Dictionary = saves.load_meta(id)
    meta = pristine.duplicate(true)
    var inventory := Inventory.new()
    inventory.deserialize(meta.player.inventory)
    _check(_matches(pristine, pristine, false) and Reward.claim(meta, B, inventory),
        "vitória preexistente e três selos não bloqueiam Maré como quarto selo")
    meta.player.inventory = inventory.serialize()
    if not _check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, meta),
            "simula falha de gravação durante o quarto selo"):
        return
    _check(_matches(saves.load_meta(id), pristine, false),
        "disco mantém os três anteriores e Maré pendente após a falha")
    _check(_matches(meta, pristine, true) and not Reward.claim(meta, A, inventory),
        "sessão mantém quatro selos e impede reentrada durante a falha")
    if not _check(DirAccess.remove_absolute(path + ".tmp") == OK and saves.save_meta(id, meta),
            "retentativa grava as quatro pilhas e a flag juntas"):
        return
    var reopened: Dictionary = saves.load_meta(id)
    _check(_matches(reopened, pristine, true), "reabertura preserva quatro selos e todas as vitórias")
    _check(saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK
        and _matches(saves.load_meta(id), pristine, true), "recuperação pelo backup mantém as quatro pilhas e flags")
    _check(_basin_unchanged(folder, basin, water_cell), "água, voxels e CBT1 mantêm todos os bytes antes/depois da coleta")


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check(Ids.BARAO_SEAL == 392 and Items.is_valid(Ids.BARAO_SEAL) and not Items.is_block(Ids.BARAO_SEAL)
        and Items.max_stack(Ids.BARAO_SEAL) == 1, "ID392 é uma pilha própria de item, não bloco")
    _check_reward()
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("qa_mare_%d" % OS.get_process_id(), SEED, Ids.MODE_SURVIVAL, 0, 2)
    if _check(not id.is_empty(), "cria mundo normal descartável com Lagos"):
        _check_reward_disk(saves, id)
        saves.delete_world(id)
    print("barao_reward: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
