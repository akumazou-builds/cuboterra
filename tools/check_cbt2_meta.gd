extends SceneTree
## Contrato, namespace e recuperação do manifesto CBT2 experimental.
## Execute com XDG_DATA_HOME/XDG_CONFIG_HOME descartáveis.
const Saves = preload("res://scripts/core/save_manager.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const SEED := 1557406479

var failures := 0
var passed := 0
var saves: Node


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)
    passed += int(ok)


func _encode(meta: Dictionary) -> PackedByteArray:
    return JSON.stringify(meta, "  ").to_utf8_buffer()


func _decode(path: String) -> Dictionary:
    var data = JSON.parse_string(FileAccess.get_file_as_string(path))
    return data if data is Dictionary else {}


func _with(meta: Dictionary, key: String, value: Variant) -> Dictionary:
    var result := meta.duplicate()
    result[key] = value
    return result


func _contract(normal_id: String, trial_id: String, normal: Dictionary, trial: Dictionary) -> void:
    var normal_folder: String = saves.world_path(normal_id)
    var trial_folder: String = saves.world_path(trial_id)
    var primary := _decode(trial_folder.path_join("world.json"))
    var backup := _decode(trial_folder.path_join("world.json.bak"))
    _check(Saves.SAVE_VERSION == 4 and Saves.DEFAULT_SAVE_VERSION == 3, "leitor suporta v4; criação padrão continua v3")
    _check(int(normal.get("version", 0)) == 3 and int(normal.get("cave_layout", 0)) == 2,
        "mundo novo normal preserva v3 e layout 2")
    _check(not normal.has("cbt2_trial") and not normal.has("chunk_format") and Saves.chunk_format(normal) == 1,
        "mundo normal continua CBT1 sem flags experimentais")
    _check(trial_id.begins_with(Saves.TRIAL_ID_PREFIX) and trial_folder.begins_with(Saves.TRIALS_DIR + "/")
        and normal_folder.begins_with(Saves.WORLDS_DIR + "/"), "trials e mundos normais têm namespaces separados")
    _check(int(trial.get("version", 0)) == 4 and int(trial.get("cave_layout", 0)) == 2
        and Saves.chunk_format(trial) == 2 and bool(trial.get("cbt2_trial", false)), "trial v4 tem handshake CBT2")
    _check(primary == trial and backup == trial and DirAccess.dir_exists_absolute(trial_folder.path_join("chunks")),
        "ID só existe com primário, backup v4 e pasta nova de chunks")
    _check(DirAccess.get_files_at(trial_folder.path_join("chunks")).size() == 0, "trial começa sem copiar chunks")
    var listed: Array = []
    for row: Dictionary in saves.list_worlds():
        listed.append(row.id)
    _check(normal_id in listed and not trial_id in listed, "lista normal não expõe o trial")
    _check(Saves.chunk_format(_with(trial, "version", 3)) == 0, "CBT2 em v3 não passa")
    _check(Saves.chunk_format(_with(trial, "chunk_format", 1)) == 0, "v4 com CBT1 não passa")
    _check(Saves.chunk_format(_with(trial, "chunk_format", "2")) == 0, "formato em string não passa")
    _check(Saves.chunk_format(_with(trial, "cbt2_trial", 1)) == 0, "flag numérica não passa")
    _check(Saves.chunk_format(_with(trial, "cbt2_trial", false)) == 0, "trial sem opt-in não passa")
    _check(Saves.chunk_format(_with(trial, "version", Saves.SAVE_VERSION + 1)) == 0, "versão futura não passa")
    _check(not saves.save_meta(normal_id, trial) and not saves.save_meta(trial_id, normal), "metadados não convertem mundos nos dois sentidos")
    _check(saves.load_meta(normal_id) == normal and saves.load_meta(trial_id) == trial,
        "rejeição de conversão preserva ambos os metadados")
    _check(saves.save_entities(trial_id, {"qa": 7}) and int(saves.load_entities(trial_id).get("qa", 0)) == 7
        and not FileAccess.file_exists(normal_folder.path_join("entities.json")), "entidades ficam no namespace do trial")
    _check(saves.world_size_bytes(trial_id) > 0, "tamanho usa a pasta isolada")
    for id: String in [":cbt2:", ":cbt2:1_2_3", ":cbt2:1__2_3_4", ":cbt2:1_2_3_4x", ":cbt2:1_2_3_4/extra", ":cbt2:1_2_3_.."]:
        _check(saves.world_path(id).is_empty() and saves.load_meta(id).is_empty()
            and not saves.save_meta(id, trial) and not saves.rename_world(id, "inválido")
            and saves.load_entities(id).is_empty() and not saves.save_entities(id, {})
            and saves.world_size_bytes(id) == 0, "ID malformado bloqueado: %s" % id)
        saves.delete_world(id)
    _check(saves.load_meta(normal_id) == normal and saves.load_meta(trial_id) == trial,
        "IDs malformados não afetam as fixtures válidas")


func _fallback(trial_id: String, normal: Dictionary, trial: Dictionary) -> void:
    var folder: String = saves.world_path(trial_id)
    var primary := folder.path_join("world.json")
    var backup := primary + ".bak"
    var legacy := _encode(normal)
    var current := FileAccess.get_file_as_bytes(primary)
    var truncated := "{".to_utf8_buffer()
    _check(Storage.atomic_write_bytes(backup, legacy), "instala backup v3 de teste")
    _check(saves.load_meta(trial_id) == trial, "primário v4 prevalece sobre backup v3")
    _check(Storage.atomic_write_bytes(primary, _encode(_with(trial, "cbt2_trial", false))),
        "simula manifesto v4 sem handshake")
    _check(saves.load_meta(trial_id).is_empty() and not saves.save_meta(trial_id, trial),
        "manifesto v4 inválido não abre nem grava via fallback v3")
    _check(Storage.atomic_write_bytes(primary, truncated), "simula primário truncado")
    _check(saves.load_meta(trial_id).is_empty() and not saves.save_meta(trial_id, trial),
        "namespace experimental rejeita até backup v3 sem primário legível")
    _check(FileAccess.get_file_as_bytes(backup) == legacy and FileAccess.get_file_as_bytes(primary) == truncated,
        "rejeições preservam ambos os arquivos")
    _check(Storage.atomic_write_bytes(backup, current), "restaura backup v4 de teste")
    _check(saves.load_meta(trial_id) == trial, "backup v4 íntegro recupera manifesto truncado")
    _check(saves.save_meta(trial_id, trial) and saves.load_meta(trial_id) == trial, "round-trip de recuperação v4")
    _check(FileAccess.get_file_as_bytes(backup) == current, "recuperação não destrói o último backup v4")
    _check(DirAccess.remove_absolute(primary) == OK and saves.load_meta(trial_id) == trial,
        "backup v4 também recupera primário ausente")
    _check(saves.save_meta(trial_id, trial), "recupera primário ausente sem trocar formato")


func _normal_fallback(normal_id: String, normal: Dictionary, trial: Dictionary) -> void:
    var folder: String = saves.world_path(normal_id)
    var primary := folder.path_join("world.json")
    var legacy := FileAccess.get_file_as_bytes(primary)
    _check(Storage.atomic_write_bytes(primary + ".bak", legacy), "prepara backup v3 no namespace comum")
    for probe: Dictionary in [trial, _with(trial, "cbt2_trial", false), _with(trial, "version", 3)]:
        var protected := _encode(probe)
        _check(Storage.atomic_write_bytes(primary, protected), "injeta manifesto que pede CBT2 na fixture normal")
        _check(saves.load_meta(normal_id).is_empty() and not saves.save_meta(normal_id, normal),
            "pedido CBT2 fora do contrato bloqueia antes do fallback")
        _check(FileAccess.get_file_as_bytes(primary) == protected and FileAccess.get_file_as_bytes(primary + ".bak") == legacy,
            "fallback v3 não sobrescreve os manifestos de teste")
    _check(Storage.atomic_write_bytes(primary, legacy) and saves.load_meta(normal_id) == normal,
        "restauração do manifesto normal mantém formato e versão")


func _actual_old_reader_fixtures(normal: Dictionary, trial: Dictionary) -> void:
    # Comando explicitamente opt-in para repetir no snapshot v3 do leitor,
    # no mesmo perfil temporário. As cópias são fixtures novas, não mundo real.
    var prefix := "qa_cbt2_old_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    var ids := [prefix + "_v4", prefix + "_mixed", prefix + "_v3"]
    for i in ids.size():
        var folder: String = saves.world_path(ids[i])
        if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
            _check(false, "cria fixture nova para leitor antigo")
            return
        var path := folder.path_join("world.json")
        _check(Storage.atomic_write_bytes(path, _encode(normal if i == 2 else trial))
            and Storage.atomic_write_bytes(path + ".bak", _encode(trial if i == 0 else normal)),
            "grava fixtures do leitor antigo")
    print("OLD_READER_FIXTURES ", " ".join(ids))


func _run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use XDG_DATA_HOME descartável.")
        quit(1)
        return
    saves = root.get_node("SaveManager")
    var name := "QA CBT2 %d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    var normal_id: String = saves.create_world(name, SEED, 0, 1, 2)
    var trial_id: String = saves.create_cbt2_trial_world(name, SEED, 0, 1, 2)
    var trial_two: String = saves.create_cbt2_trial_world(name, SEED, 0, 1, 2)
    _check(not normal_id.is_empty() and not trial_id.is_empty() and not trial_two.is_empty()
        and trial_id != trial_two, "criações explícitas usam pastas distintas")
    if normal_id.is_empty() or trial_id.is_empty() or trial_two.is_empty():
        quit(1)
        return
    var normal: Dictionary = saves.load_meta(normal_id)
    var trial: Dictionary = saves.load_meta(trial_id)
    _contract(normal_id, trial_id, normal, trial)
    _fallback(trial_id, normal, trial)
    _normal_fallback(normal_id, normal, trial)
    if "--old-reader-fixtures" in OS.get_cmdline_user_args():
        _actual_old_reader_fixtures(normal, trial)
    saves.delete_world(trial_id)
    _check(saves.load_meta(trial_id).is_empty() and not saves.load_meta(trial_two).is_empty()
        and saves.load_meta(normal_id) == normal, "descartar um trial não mexe em outro nem em mundo normal")
    saves.delete_world(trial_two)
    saves.delete_world(normal_id)
    print("cbt2_meta: %d passaram, %d falharam" % [passed, failures])
    quit(int(failures != 0))
