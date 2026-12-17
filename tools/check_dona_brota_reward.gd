extends SceneTree
## Claim único por mundo, reentrância e manifestação atômica com o inventário.
const Brota = preload("res://scripts/core/dona_brota_progress.gd")
const Reward = preload("res://scripts/core/dona_brota_reward.gd")
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Vitral = preload("res://scripts/core/vitral_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const A := Vector2i(-2, 3)
const B := Vector2i(5, -10)
const UNVISITED := Vector2i(7, 4)
const MINE := "-2,2"
const CRYSTAL := Vector2i(-4, 3)

var passed := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> bool:
    print("PASS " if ok else "FAIL ", title)
    passed += int(ok)
    failures += int(not ok)
    return ok


func _check_logic() -> void:
    var inventory := Inventory.new()
    var meta := {}
    var original := meta.duplicate(true)
    _check(not Reward.is_pending(meta, A) and not Reward.claim(meta, A, inventory)
        and meta == original and inventory.count_of(Ids.BROTA_SEAL) == 0, "mundo sem vitória não cria prêmio nem flag")
    _check(Brota.record_victory(meta, A) and Brota.record_victory(meta, B)
        and not meta.has(Reward.META_KEY) and Reward.is_pending(meta, A) and Reward.is_pending(meta, B),
        "vitória booleana antiga em qualquer Gruta fica pendente naquele mundo")
    original = meta.duplicate(true)
    _check(not Reward.claim(meta, UNVISITED, inventory) and not Reward.claim(meta, A, null) and meta == original,
        "claim sem vitória na região ou sem mochila é rejeitado sem efeito")
    inventory.add_item(Ids.STONE, Inventory.SIZE * ItemDB.max_stack(Ids.STONE))
    var filled := inventory.serialize()
    _check(not Reward.claim(meta, A, inventory) and meta == original and inventory.serialize() == filled,
        "mochila cheia conserva o selo pendente e não muda a mochila")
    inventory.consume_from_slot(0, ItemDB.max_stack(Ids.STONE))
    var observed := {"signals": 0, "flag": false, "quantity": 0, "reclaimed": true}
    var watcher := func() -> void:
        observed.signals += 1
        if int(observed.signals) == 1:
            observed.flag = meta.get(Reward.META_KEY) == true
            observed.quantity = inventory.count_of(Ids.BROTA_SEAL)
            observed.reclaimed = Reward.claim(meta, A, inventory) or Reward.claim(meta, B, inventory)
    inventory.changed.connect(watcher)
    _check(Reward.claim(meta, A, inventory) and observed.signals == 1 and observed.flag
        and observed.quantity == 1 and not observed.reclaimed and inventory.count_of(Ids.BROTA_SEAL) == 1,
        "listener reentrante vê uma pilha e flag já marcadas, sem duplicar na mesma Gruta ou outra")
    inventory.changed.disconnect(watcher)
    _check(meta.size() == original.size() + 1 and meta.get(Reward.META_KEY) == true
        and meta[Brota.META_KEY] == original[Brota.META_KEY], "claim não troca os bools regionais")
    _check(not Reward.is_pending(meta, A) and not Reward.is_pending(meta, B)
        and not Reward.claim(meta, A, inventory) and not Reward.claim(meta, B, inventory),
        "uma coleta desativa a recompensa em todas as Grutas daquele mundo")
    _check(inventory.remove_item(Ids.BROTA_SEAL, 1) and not Reward.claim(meta, B, inventory)
        and inventory.count_of(Ids.BROTA_SEAL) == 0, "guardar ou largar o item não concede outro")
    var other_world := original.duplicate(true)
    _check(Reward.is_pending(other_world, B) and Reward.claim(other_world, B, inventory)
        and inventory.count_of(Ids.BROTA_SEAL) == 1, "outro mundo conserva seu próprio selo")
    for malformed: Variant in [false, 1, "true", [true], null]:
        var legacy := original.duplicate(true)
        legacy[Reward.META_KEY] = malformed
        _check(Reward.is_pending(legacy, A) and Reward.claim(legacy, A, Inventory.new())
            and typeof(legacy[Reward.META_KEY]) == TYPE_BOOL and legacy[Reward.META_KEY],
            "apenas true booleano bloqueia a concessão, valor verificado: %s" % str(malformed))


func _paired(meta: Dictionary, quantity: int, claimed: bool) -> bool:
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    return (inventory.count_of(Ids.BROTA_SEAL) == quantity
        and (meta.get(Reward.META_KEY) == true if claimed else not meta.has(Reward.META_KEY))
        and Brota.is_defeated(meta, A) and Brota.is_defeated(meta, B)
        and Brocaco.is_defeated(meta, MINE) and not Brocaco.is_pending(meta, MINE)
        and inventory.count_of(Ids.BROCACO_SEAL) == 1 and Vitral.is_defeated(meta, CRYSTAL)
        and int(meta.get("version", 0)) == 3 and Saves.chunk_format(meta) == Storage.FORMAT_CBT1)


func _check_disk(saves, id: String) -> void:
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var chunk_path := Storage.chunk_path(folder, -14, 28)
    var blocks := PackedByteArray()
    blocks.resize(Chunk.VOLUME)
    blocks[500] = Ids.STONE
    var inventory := Inventory.new()
    var meta: Dictionary = saves.load_meta(id)
    var previous_bosses := (Brota.record_victory(meta, A) and Brota.record_victory(meta, B)
        and Brocaco.record_victory(meta, MINE) and Brocaco.claim(meta, MINE, inventory, Ids.BROCACO_SEAL)
        and Vitral.record_victory(meta, CRYSTAL))
    meta["player"] = {"inventory": inventory.serialize()}
    if not _check(previous_bosses and saves.save_meta(id, meta) and saves.save_meta(id, meta)
            and Storage.write_chunk(folder, -14, 28, blocks), "grava fixture anterior de v3 com três vitórias e CBT1"):
        return
    var chunk_bytes := FileAccess.get_file_as_bytes(chunk_path)
    meta = saves.load_meta(id)
    _check(_paired(meta, 0, false) and Reward.is_pending(meta, A), "mundo anterior reaberto oferece selo pendente")
    inventory.deserialize(meta.player.inventory)
    _check(Reward.claim(meta, B, inventory), "reivindica selo de uma segunda Gruta vencida")
    meta.player.inventory = inventory.serialize()
    if not _check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, meta),
            "simula erro de gravação do manifesto depois da coleta"):
        return
    var previous: Dictionary = saves.load_meta(id)
    _check(_paired(previous, 0, false) and Reward.is_pending(previous, A),
        "mundo em disco conserva o par anterior: nenhum selo e pendência verdadeira")
    _check(_paired(meta, 1, true) and not Reward.claim(meta, A, inventory),
        "sessão mantém novo par e não emite segundo selo durante a falha")
    if not _check(DirAccess.remove_absolute(path + ".tmp") == OK and saves.save_meta(id, meta),
            "retentar grava o mesmo par flag+item atomicamente"):
        return
    var reopened: Dictionary = saves.load_meta(id)
    _check(_paired(reopened, 1, true) and not Reward.is_pending(reopened, A),
        "reabertura preserva um selo, vitórias e formato do mundo")
    _check(saves.save_meta(id, reopened) and DirAccess.remove_absolute(path) == OK
        and _paired(saves.load_meta(id), 1, true),
        "backup também recupera flag e item juntos, sem segunda concessão")
    var read := Storage.read_checked(folder, -14, 28)
    _check(read.error == OK and read.format == Storage.FORMAT_CBT1 and read.blocks == blocks
        and FileAccess.get_file_as_bytes(chunk_path) == chunk_bytes, "gravar selo não altera voxels ou bytes de chunk")


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var config := OS.get_environment("XDG_CONFIG_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not config.begins_with("/tmp/") \
            or not user.begins_with(data.trim_suffix("/") + "/"):
        printerr("Use perfis XDG descartáveis em /tmp.")
        quit(1)
        return
    _check(Ids.BROTA_SEAL == 390 and ItemDB.is_valid(Ids.BROTA_SEAL)
        and not ItemDB.is_block(Ids.BROTA_SEAL) and ItemDB.max_stack(Ids.BROTA_SEAL) == 1,
        "ID físico 390 registrado, não é bloco e ocupa sua própria pilha")
    _check_logic()
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("qa_selo_brota_%d" % OS.get_process_id(), 1557406479, Ids.MODE_SURVIVAL, 0, 2)
    if _check(not id.is_empty(), "cria mundo v3 descartável"):
        _check_disk(saves, id)
        saves.delete_world(id)
    print("dona_brota_reward: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
