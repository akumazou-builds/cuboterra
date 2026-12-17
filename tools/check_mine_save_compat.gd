extends SceneTree
## Exercita recuperação em world.json sem alterar mundos do jogador.
## Execute com XDG_DATA_HOME descartável.
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")

var saves := Saves.new()
var failures := 0
var passes := 0
var counter := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    if ok:
        passes += 1
    else:
        failures += 1


func _fixture() -> String:
    counter += 1
    var id := "qa_save_compat_%d_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec(), counter]
    if DirAccess.dir_exists_absolute(saves.world_path(id)):
        _check(false, "não tocar em pasta que já existe")
        return ""
    var err := DirAccess.make_dir_recursive_absolute(saves.world_path(id))
    _check(err == OK, "cria fixture isolada")
    return id if err == OK else ""


func _bytes(version: int, layout: int, label: String) -> PackedByteArray:
    return JSON.stringify({"name": label, "seed": 1557406479, "version": version, "cave_layout": layout}).to_utf8_buffer()


func _fallback_supported(corrupt: bool) -> void:
    var id := _fixture()
    if id.is_empty():
        return
    var primary := saves.world_path(id) + "/world.json"
    var backup := primary + ".bak"
    var retained := _bytes(2, 1, "mundo recuperado")
    _check(Storage.atomic_write_bytes(backup, retained), "instala backup legível")
    if corrupt:
        _check(Storage.atomic_write_bytes(primary, "{".to_utf8_buffer()), "simula primário truncado")
    var loaded: Dictionary = saves.load_meta(id)
    _check(loaded.get("name") == "mundo recuperado", "carrega backup legível sem primário válido")
    _check(saves.save_meta(id, loaded), "restaura o primário a partir do backup")
    var m: Dictionary = saves.load_meta(id)
    _check(int(m.get("version", 0)) == 2 and int(m.get("cave_layout", -1)) == 1, "preserva versão e layout durante recuperação")
    _check(FileAccess.get_file_as_bytes(backup) == retained, "preserva bytes do backup recuperado")
    saves.delete_world(id)


func _block_future_backup(corrupt: bool) -> void:
    var id := _fixture()
    if id.is_empty():
        return
    var primary := saves.world_path(id) + "/world.json"
    var backup := primary + ".bak"
    var retained := _bytes(Saves.SAVE_VERSION + 1, 2, "mundo da próxima versão")
    _check(Storage.atomic_write_bytes(backup, retained), "instala backup de versão futura")
    var before := PackedByteArray()
    if corrupt:
        before = "{".to_utf8_buffer()
        _check(Storage.atomic_write_bytes(primary, before), "simula primário truncado com backup futuro")
    _check(saves.load_meta(id).is_empty(), "não abre backup futuro")
    var stale := {"name": "sessão antiga", "seed": 1557406479, "version": 2, "cave_layout": 1}
    _check(not saves.save_meta(id, stale), "sessão antiga não encobre backup futuro")
    _check(not saves.save_meta(id, stale), "gravação repetida também não encobre backup futuro")
    _check(FileAccess.get_file_as_bytes(backup) == retained, "backup futuro preservado byte a byte")
    if corrupt:
        _check(FileAccess.get_file_as_bytes(primary) == before, "primário inválido não é substituído")
    else:
        _check(not FileAccess.file_exists(primary), "primário ausente não é criado por sessão antiga")
    saves.delete_world(id)


func _preserve_legacy(version: int, layout: int) -> void:
    var id := _fixture()
    if id.is_empty():
        return
    var primary := saves.world_path(id) + "/world.json"
    var legacy := {"name": "mundo legado", "seed": 1557406479, "version": version, "cave_layout": layout}
    if version == 2:
        legacy["brocaco_layout"] = 1
    var original := JSON.stringify(legacy).to_utf8_buffer()
    _check(Storage.atomic_write_bytes(primary, original), "instala mundo legado v%d" % version)
    var loaded: Dictionary = saves.load_meta(id)
    _check(int(loaded.get("version", 0)) == version and int(loaded.get("cave_layout", -1)) == layout, "abre v%d sem ativar layout mais novo" % version)
    _check(saves.rename_world(id, "novo nome"), "renomeia o mundo antigo v%d" % version)
    var updated: Dictionary = saves.load_meta(id)
    _check(updated.get("name") == "novo nome" and int(updated.get("version", 0)) == version
        and int(updated.get("cave_layout", -1)) == layout
        and int(updated.get("brocaco_layout", 0)) == int(legacy.get("brocaco_layout", 0)), "regrava v%d sem migrar chaves de layout" % version)
    _check(FileAccess.get_file_as_bytes(primary + ".bak") == original, "backup do v%d idêntico ao anterior" % version)
    saves.delete_world(id)


func _new_world_layout() -> void:
    var name := "qa_fresh_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    var id := saves.create_world(name, 1557406479, 0, 1, 8)
    _check(not id.is_empty(), "cria mundo com o layout atual")
    if id.is_empty():
        return
    var meta: Dictionary = saves.load_meta(id)
    var version := int(meta.get("version", 0))
    var layout := int(meta.get("cave_layout", 0))
    _check(version == Saves.DEFAULT_SAVE_VERSION and version >= layout + 1, "versão da metadata impede abrir layout mais novo em leitor antigo")
    if Saves.SAVE_VERSION >= 3:
        _check(layout == 2 and int(meta.get("brocaco_layout", 0)) == 1, "mundo v3 usa rampa do layout 2 e mantém Brocaço")
    saves.delete_world(id)


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use XDG_DATA_HOME descartável.")
        saves.free()
        quit(1)
        return
    _preserve_legacy(1, 0)
    _preserve_legacy(2, 1)
    _new_world_layout()
    for corrupt: bool in [false, true]:
        _fallback_supported(corrupt)
        _block_future_backup(corrupt)
    saves.free()
    print("mine_save_compat: %d OK, %d falhas" % [passes, failures])
    quit(0 if failures == 0 else 1)
