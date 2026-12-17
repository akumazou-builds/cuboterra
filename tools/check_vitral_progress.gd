extends SceneTree
## Vitória por Catedral, isolamento entre chefes e permanência no manifesto e backup.
## Execute com XDG_DATA_HOME/XDG_CONFIG_HOME descartáveis.
const Vitral = preload("res://scripts/core/vitral_progress.gd")
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Brota = preload("res://scripts/core/dona_brota_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const A := Vector2i(-4, 3)
const B := Vector2i(8, -9)
const UNVISITED := Vector2i(-5, 3)
const MINE := "-2,2"
const ROOTS := Vector2i(-2, 3)

var passed := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failures += int(not ok)
    return ok


func _check_regions() -> void:
    var meta := {}
    _check(not Vitral.is_defeated(meta, A) and meta.is_empty(), "metadata legado começa invicto sem ganhar campo")
    _check(Brocaco.record_victory(meta, "-4,3") and Brota.record_victory(meta, A)
        and not Vitral.is_defeated(meta, A), "Vitral não herda a vitória de outro chefe nem com a mesma chave")
    _check(Vitral.record_victory(meta, A) and Vitral.is_defeated(meta, &"-4,3")
        and Brocaco.is_pending(meta, "-4,3") and Brota.is_defeated(meta, A),
        "primeira vitória escreve apenas o mapa de Vitral")
    var first := meta.duplicate(true)
    _check(not Vitral.record_victory(meta, "-4,3") and meta == first, "vitória repetida não altera metadata")
    _check(not Vitral.is_defeated(meta, B) and Vitral.record_victory(meta, B) and Vitral.is_defeated(meta, A)
        and Vitral.is_defeated(meta, "8,-9") and not Vitral.is_defeated(meta, UNVISITED),
        "duas Catedrais guardam vitórias independentes")
    var corrupt := {Vitral.META_KEY: {"-4,3": 1, "8,-9": true, "-5,3": "true"}}
    _check(not Vitral.is_defeated(corrupt, A) and not Vitral.is_defeated(corrupt, UNVISITED)
        and Vitral.record_victory(corrupt, A) and Vitral.is_defeated(corrupt, B),
        "apenas true booleano confirma vitória; reparo preserva vitória vizinha")
    var before := corrupt.duplicate(true)
    var rejected := true
    for key: Variant in [null, 7, Vector2(-4, 3), "", "-04,3", "-4,+3", "-4,3 ", "-4,3,0", "2147483648,3"]:
        if Vitral.is_defeated(corrupt, key) or Vitral.record_victory(corrupt, key):
            rejected = false
    _check(rejected and corrupt == before, "chaves inválidas ou não canônicas não escrevem registro")
    corrupt[Vitral.META_KEY] = [true]
    _check(not Vitral.is_defeated(corrupt, A) and Vitral.record_victory(corrupt, A)
        and corrupt[Vitral.META_KEY] == {"-4,3": true}, "repara mapa inválido só após vitória válida")
    _check(Vitral.record_victory(meta, Vector2i(-2147483648, 2147483647))
        and Vitral.is_defeated(meta, "-2147483648,2147483647"), "preserva limite do Vector2i")


func _unchanged(meta: Dictionary, baseline: Dictionary, version: int) -> bool:
    var rest := meta.duplicate(true)
    rest.erase(Vitral.META_KEY)
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    return (rest == baseline and int(meta.get("version", 0)) == version
        and Saves.chunk_format(meta) == Storage.FORMAT_CBT1
        and Brocaco.is_defeated(meta, MINE) and not Brocaco.is_pending(meta, MINE)
        and Brota.is_defeated(meta, ROOTS) and inventory.count_of(Ids.BROCACO_SEAL) == 1)


func _check_disk(saves, id: String, version: int) -> void:
    var folder: String = saves.world_path(id)
    var path := folder.path_join("world.json")
    var chunk_path := Storage.chunk_path(folder, -27, 26)
    var inventory := Inventory.new()
    inventory.add_item(Ids.STONE, 5)
    var legacy: Dictionary = saves.load_meta(id)
    # A fixture v2 imita o layout anterior. Nenhum manifesto nasce com "vitral".
    if version == 2:
        legacy["version"] = 2
        legacy["cave_layout"] = 1
    var staged := (Brocaco.record_victory(legacy, MINE)
        and Brocaco.claim(legacy, MINE, inventory, Ids.BROCACO_SEAL)
        and Brota.record_victory(legacy, ROOTS))
    legacy["brocaco_keys"] = {MINE: true}
    legacy["player"] = {"inventory": inventory.serialize()}
    var blocks := PackedByteArray()
    blocks.resize(Chunk.VOLUME)
    blocks[324] = Ids.STONE
    if not _check(staged and saves.save_meta(id, legacy)
            and Storage.write_chunk(folder, -27, 26, blocks, Storage.FORMAT_CBT1),
            "grava mundo legado v%d com selo, chave, Dona Brota e chunk CBT1" % version):
        return
    var baseline: Dictionary = saves.load_meta(id)
    var pre_chunk := FileAccess.get_file_as_bytes(chunk_path)
    if not _check(not baseline.has(Vitral.META_KEY) and not Vitral.is_defeated(baseline, A)
            and _unchanged(baseline, baseline, version)
            and pre_chunk.size() >= 4 and pre_chunk.decode_u32(0) == Storage.MAGIC,
            "reabre v%d sem marcador de Vitral, sem migrar mundo ou chunk" % version):
        return

    var meta := baseline.duplicate(true)
    _check(Vitral.record_victory(meta, A) and not Vitral.record_victory(meta, A)
        and not Vitral.is_defeated(meta, B) and _unchanged(meta, baseline, version)
        and saves.save_meta(id, meta), "primeira vitória é o único campo alterado no v%d" % version)
    var reopened: Dictionary = saves.load_meta(id)
    _check(Vitral.is_defeated(reopened, A) and not Vitral.record_victory(reopened, A)
        and not Vitral.is_defeated(reopened, B) and Vitral.record_victory(reopened, B)
        and not Vitral.is_defeated(reopened, UNVISITED) and _unchanged(reopened, baseline, version),
        "reabertura v%d preserva vitória; outra Catedral continua jogável" % version)
    _check(saves.save_meta(id, reopened) and saves.save_meta(id, reopened),
        "primário e backup v%d contêm ambas as vitórias" % version)
    _check(DirAccess.remove_absolute(path) == OK, "simula ausência do manifesto primário v%d" % version)
    var recovered: Dictionary = saves.load_meta(id)
    _check(Vitral.is_defeated(recovered, A) and Vitral.is_defeated(recovered, B)
        and not Vitral.is_defeated(recovered, UNVISITED) and not Vitral.record_victory(recovered, B)
        and _unchanged(recovered, baseline, version) and saves.save_meta(id, recovered),
        "backup v%d mantém as duas vitórias, Brocaço, Dona, chave e selo único" % version)
    var read := Storage.read_checked(folder, -27, 26)
    _check(read.error == OK and read.format == Storage.FORMAT_CBT1 and read.blocks == blocks
        and FileAccess.get_file_as_bytes(chunk_path) == pre_chunk,
        "nenhum voxel ou ID novo no arquivo CBT1 v%d" % version)


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use XDG_DATA_HOME descartável.")
        quit(1)
        return
    _check_regions()
    var saves := root.get_node("SaveManager")
    for version: int in [3, 2]:
        var id: String = saves.create_world("qa_vitral_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()],
            1557406479, Ids.MODE_SURVIVAL, 0, 2)
        if _check(not id.is_empty(), "cria pasta descartável para fixture v%d" % version):
            _check_disk(saves, id, version)
            saves.delete_world(id)
    print("vitral_progress: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
