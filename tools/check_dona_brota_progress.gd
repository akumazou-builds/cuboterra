extends SceneTree
## Vitória por gruta, manifesto real e recuperação após IO simulado.
## Use XDG_DATA_HOME/XDG_CONFIG_HOME descartáveis.
const Progress = preload("res://scripts/core/dona_brota_progress.gd")
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const A := Vector2i(-2, 3)
const B := Vector2i(-3, 3)
const C := Vector2i(1, -2)

var passed := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    passed += int(ok)
    failures += int(not ok)


func _check_malformed() -> void:
    var wrong_map := {"dona_brota": [true], "brocaco": {"-2,3": "pending"}}
    check(not Progress.is_defeated(wrong_map, A), "campo corrompido não registra vitória")
    check(Progress.record_victory(wrong_map, A) and Progress.is_defeated(wrong_map, &"-2,3"),
        "vitória válida recupera campo inválido")
    check(Brocaco.is_pending(wrong_map, "-2,3"), "reparo não toca Brocaço nem seu selo")
    var wrong_values := {"dona_brota": {"-2,3": true, "-3,3": 1, "1,-2": "true", "0,0": false}}
    check(not Progress.is_defeated(wrong_values, B) and not Progress.is_defeated(wrong_values, C)
        and not Progress.is_defeated(wrong_values, Vector2i.ZERO), "apenas true booleano confirma vitória")
    check(Progress.record_victory(wrong_values, B) and Progress.is_defeated(wrong_values, A)
        and Progress.is_defeated(wrong_values, B) and not Progress.is_defeated(wrong_values, C),
        "corrige valor inválido sem descartar vitória válida vizinha")
    var before := wrong_values.duplicate(true)
    for invalid in ["", "-02,3", "-2,3 ", "-2,+3", "-2,3,0", "2147483648,0", "0,-2147483649", null, 3, Vector2(-2, 3)]:
        check(not Progress.is_defeated(wrong_values, invalid) and not Progress.record_victory(wrong_values, invalid),
            "identificador inválido não cria registro: %s" % str(invalid))
    check(wrong_values == before, "entradas inválidas não alteram metadata")
    var edge := {}
    check(Progress.record_victory(edge, Vector2i(-2147483648, 2147483647))
        and Progress.is_defeated(edge, "-2147483648,2147483647"), "chaves representam todo o intervalo Vector2i")


func _check_disk() -> void:
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("QA Brota %d_%d" % [OS.get_process_id(), Time.get_ticks_usec()],
        1557406479, Ids.MODE_SURVIVAL, 1, 2)
    check(not id.is_empty(), "cria mundo normal descartável")
    if id.is_empty():
        return
    var path: String = saves.world_path(id) + "/world.json"
    var meta: Dictionary = saves.load_meta(id)
    check(not meta.has("dona_brota") and not Progress.is_defeated(meta, A), "mundo antigo sem campo começa invicto")
    check(int(meta.get("version", 0)) == Saves.DEFAULT_SAVE_VERSION and Saves.chunk_format(meta) == Storage.FORMAT_CBT1,
        "mundo normal segue v3/CBT1")
    var inventory := Inventory.new()
    inventory.add_item(Ids.STONE, 5)
    var fixture_inventory := inventory.serialize()
    meta["player"] = {"inventory": fixture_inventory.duplicate(true)}
    check(Brocaco.record_victory(meta, "-2,3"), "prepara Brocaço pendente na mesma chave regional")
    var isolated := meta.duplicate(true)
    check(Progress.record_victory(meta, A) and Progress.is_defeated(meta, "-2,3"), "registra primeira vitória de Dona Brota")
    var first := meta.duplicate(true)
    check(not Progress.record_victory(meta, "-2,3") and meta == first, "repetir a vitória não altera o manifesto")
    check(not Progress.is_defeated(meta, B) and not Progress.is_defeated(meta, C), "vencer uma gruta não derrota outras")
    var other_fields := meta.duplicate(true)
    other_fields.erase(Progress.META_KEY)
    check(other_fields == isolated, "record só escreve o registro da vitória, não inventário ou formato")
    check(saves.save_meta(id, meta), "grava vitória pelo SaveManager real")
    var loaded: Dictionary = saves.load_meta(id)
    check(Progress.is_defeated(loaded, A) and not Progress.record_victory(loaded, A)
        and not Progress.is_defeated(loaded, B), "reabertura preserva vitória independente e idempotência")
    var reopened_inventory := Inventory.new()
    reopened_inventory.deserialize(loaded.player.inventory)
    check(Brocaco.is_pending(loaded, "-2,3") and reopened_inventory.serialize() == fixture_inventory,
        "inventário e progresso de Brocaço persistem sem prêmio novo")
    check(Progress.record_victory(loaded, B) and Progress.is_defeated(loaded, A)
        and not Progress.is_defeated(loaded, C), "segunda vitória independente")
    check(saves.save_meta(id, loaded) and saves.save_meta(id, loaded), "primário e backup recebem as duas vitórias")
    var backup := FileAccess.get_file_as_bytes(path + ".bak")
    check(Storage.atomic_write_bytes(path, "{".to_utf8_buffer()), "simula manifesto truncado")
    var recovered: Dictionary = saves.load_meta(id)
    check(Progress.is_defeated(recovered, A) and Progress.is_defeated(recovered, B)
        and not Progress.is_defeated(recovered, C), "recupera vitórias corretas do backup")
    check(DirAccess.make_dir_absolute(path + ".tmp") == OK and not saves.save_meta(id, recovered),
        "simula falha de regravação sem perder backup")
    check(FileAccess.get_file_as_bytes(path + ".bak") == backup and Progress.is_defeated(saves.load_meta(id), A),
        "falha preserva a única cópia boa da vitória")
    check(DirAccess.remove_absolute(path + ".tmp") == OK and saves.save_meta(id, recovered),
        "tenta de novo e repara o primário")
    var repaired: Dictionary = saves.load_meta(id)
    check(not Progress.record_victory(repaired, A) and not Progress.record_victory(repaired, B)
        and Brocaco.is_pending(repaired, "-2,3"), "reparo não duplica vitórias nem altera o selo")
    check(int(repaired.get("version", 0)) == Saves.DEFAULT_SAVE_VERSION
        and Saves.chunk_format(repaired) == Storage.FORMAT_CBT1, "não migra versão nem formato")
    saves.delete_world(id)


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use XDG_DATA_HOME descartável.")
        quit(1)
        return
    _check_malformed()
    _check_disk()
    print("dona_brota_progress: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
