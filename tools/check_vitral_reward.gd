extends SceneTree
## Recompensas naturais isoladas e snapshot flag/inventário no SaveManager real.
const Vitral = preload("res://scripts/core/vitral_progress.gd")
const Brota = preload("res://scripts/core/dona_brota_progress.gd")
const Prism = preload("res://scripts/core/vitral_reward.gd")
const RootReward = preload("res://scripts/core/dona_brota_reward.gd")
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const A := Vector2i(-4, 3)
const B := Vector2i(8, -9)
const ROOTS := Vector2i(-2, 3)
const MINE := "-2,2"

var passed := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> bool:
    print("PASS " if ok else "FAIL ", title)
    passed += int(ok)
    failures += int(not ok)
    return ok


func _seed_victories(meta: Dictionary) -> bool:
    return (Vitral.record_victory(meta, A) and Vitral.record_victory(meta, B)
        and Brota.record_victory(meta, ROOTS) and Brocaco.record_victory(meta, MINE))


func _check_logic() -> void:
    var meta := {}
    var inventory := Inventory.new()
    _check(not Prism.is_pending(meta, A) and not Prism.claim(meta, A, inventory) and meta.is_empty(),
        "só Catedral vencida libera Selo do Prisma")
    _check(_seed_victories(meta) and not meta.has(Prism.META_KEY) and Prism.is_pending(meta, A)
        and Prism.is_pending(meta, B) and RootReward.is_pending(meta, ROOTS) and Brocaco.is_pending(meta, MINE),
        "vitórias antigas abrem três pendências independentes e nenhum campo novo")
    var original := meta.duplicate(true)
    inventory.add_item(Ids.STONE, Inventory.SIZE * Items.max_stack(Ids.STONE))
    var full := inventory.serialize()
    _check(not Prism.claim(meta, A, inventory) and not Prism.claim(meta, A, null)
        and meta == original and inventory.serialize() == full, "mochila cheia ou ausente não consome a pendência")
    inventory.consume_from_slot(0, Items.max_stack(Ids.STONE))
    var observed := {"calls": 0, "atomic": false, "duplicate": true}
    var watch := func() -> void:
        observed.calls += 1
        if int(observed.calls) == 1:
            observed.atomic = meta.get(Prism.META_KEY) == true and inventory.count_of(Ids.VITRAL_SEAL) == 1
            observed.duplicate = Prism.claim(meta, A, inventory) or Prism.claim(meta, B, inventory)
    inventory.changed.connect(watch)
    _check(Prism.claim(meta, A, inventory) and observed.calls == 1 and observed.atomic and not observed.duplicate,
        "flag e prisma já visíveis no sinal; segunda região não reentra para pegar outro")
    inventory.changed.disconnect(watch)
    _check(RootReward.is_pending(meta, ROOTS) and Brocaco.is_pending(meta, MINE)
        and not RootReward.claim(meta, ROOTS, inventory) and not Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL),
        "Prisma não consome os outros selos nem abre espaço extra na mochila")
    for slot: int in [1, 2]:
        inventory.consume_from_slot(slot, Items.max_stack(Ids.STONE))
    _check(RootReward.claim(meta, ROOTS, inventory) and Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL)
        and _has_seals(inventory, 1), "três selos coexistem em pilhas separadas após coletar Prisma primeiro")
    _check(not Prism.is_pending(meta, A) and not Prism.is_pending(meta, B)
        and not Prism.claim(meta, B, inventory) and not RootReward.claim(meta, ROOTS, inventory)
        and not Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL),
        "todas as concessões são idempotentes")
    _check(Vitral.is_defeated(meta, A) and Vitral.is_defeated(meta, B)
        and meta[Vitral.META_KEY] == original[Vitral.META_KEY] and meta[Brota.META_KEY] == original[Brota.META_KEY],
        "coletar mantém o mapa booleano regional de Dona e Vitral")
    _check(inventory.remove_item(Ids.VITRAL_SEAL, 1) and not Prism.claim(meta, B, inventory),
        "perder a pilha não autoriza outra coleta no mesmo mundo")
    var next_world := original.duplicate(true)
    _check(Prism.is_pending(next_world, B) and Prism.claim(next_world, B, Inventory.new()),
        "outro mundo recebe seu próprio Prisma")


func _has_seals(inventory: Inventory, prism_count: int) -> bool:
    return (inventory.count_of(Ids.BROCACO_SEAL) == 1 and inventory.count_of(Ids.BROTA_SEAL) == 1
        and inventory.count_of(Ids.VITRAL_SEAL) == prism_count)


func _check_snapshot(meta: Dictionary, claimed: bool) -> bool:
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    return (_has_seals(inventory, int(claimed)) and (meta.has(Prism.META_KEY) == claimed)
        and (not claimed or meta.get(Prism.META_KEY) == true)
        and Prism.is_pending(meta, A) != claimed and Prism.is_pending(meta, B) != claimed
        and meta.get(RootReward.META_KEY) == true and Vitral.is_defeated(meta, A) and Vitral.is_defeated(meta, B)
        and Brota.is_defeated(meta, ROOTS) and Brocaco.is_defeated(meta, MINE) and not Brocaco.is_pending(meta, MINE)
        and int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1)


func _check_disk(saves, id: String) -> void:
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var chunk_path := Storage.chunk_path(folder, -27, 26)
    var blocks := PackedByteArray()
    blocks.resize(Chunk.VOLUME)
    blocks[500] = Ids.STONE
    var inventory := Inventory.new()
    var meta: Dictionary = saves.load_meta(id)
    var seeded := (_seed_victories(meta) and Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL)
        and RootReward.claim(meta, ROOTS, inventory))
    meta["player"] = {"inventory": inventory.serialize()}
    if not _check(seeded and saves.save_meta(id, meta) and saves.save_meta(id, meta)
            and Storage.write_chunk(folder, -27, 26, blocks), "grava v3 anterior com Raiz e Sino, sem Prisma"):
        return
    var chunk_bytes := FileAccess.get_file_as_bytes(chunk_path)
    meta = saves.load_meta(id)
    inventory.deserialize(meta.player.inventory)
    _check(_check_snapshot(meta, false) and Prism.claim(meta, B, inventory),
        "Prisma continua disponível quando Raiz e Sino já foram coletados antes de reabrir")
    meta.player.inventory = inventory.serialize()
    if not _check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, meta),
            "simula falha de IO ao persistir o terceiro selo"):
        return
    _check(_check_snapshot(saves.load_meta(id), false),
        "falha mantém o save anterior coerente: dois selos, Prisma pendente")
    _check(_check_snapshot(meta, true) and not Prism.claim(meta, A, inventory),
        "sessão retém os três selos e não concede outro Prisma após a falha")
    if not _check(DirAccess.remove_absolute(path + ".tmp") == OK and saves.save_meta(id, meta),
            "retentativa confirma as três pilhas e a flag no mesmo manifesto"):
        return
    var reopened: Dictionary = saves.load_meta(id)
    _check(_check_snapshot(reopened, true), "reabertura v3 mantém três selos e ambas as vitórias do Vitral")
    _check(saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK
        and _check_snapshot(saves.load_meta(id), true), "recuperar pelo backup não perde nem duplica selo")
    var disk := Storage.read_checked(folder, -27, 26)
    _check(disk.error == OK and disk.format == Storage.FORMAT_CBT1 and disk.blocks == blocks
        and FileAccess.get_file_as_bytes(chunk_path) == chunk_bytes, "manifesto e selos não mudam o chunk CBT1")


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check(Ids.VITRAL_SEAL == 391 and Items.is_valid(Ids.VITRAL_SEAL)
        and not Items.is_block(Ids.VITRAL_SEAL) and Items.max_stack(Ids.VITRAL_SEAL) == 1,
        "391 registrado como item não empilhável, não como voxel")
    _check_logic()
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("qa_prisma_%d" % OS.get_process_id(), 1557406479, Ids.MODE_SURVIVAL, 0, 2)
    if _check(not id.is_empty(), "cria mundo descartável v3"):
        _check_disk(saves, id)
        saves.delete_world(id)
    print("vitral_reward: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
