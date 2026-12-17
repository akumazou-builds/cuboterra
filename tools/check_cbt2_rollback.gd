extends SceneTree
## Fixture de recuperação. Não lê mundos do jogador nem é um migrador.
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const FIRST := Vector2i(-2, 3)
const SECOND := Vector2i(-1, 3)
const FILES := ["world.json", "world.json.bak", "entities.json", "chunks/c.-2.3.chk", "chunks/c.-1.3.chk"]
var failures := 0
var passes := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)
    passes += int(ok)


func digest(dir: String) -> Dictionary:
    var files := {}
    for entry: String in FILES:
        files[entry] = FileAccess.get_sha256(dir + "/" + entry)
    return files


func run() -> void:
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        printerr("Use um XDG_DATA_HOME descartável.")
        quit(1)
        return
    var saves := root.get_node("SaveManager")
    var source: String = saves.create_world("QA CBT1 original", 1557406479, 0, 2, 2)
    var trial: String = saves.create_cbt2_trial_world("QA CBT2 conversão parcial", 1557406479, 0, 2, 2)
    var restored: String = saves.create_world("QA CBT1 restaurado", 1557406479, 0, 2, 2)
    if source.is_empty() or trial.is_empty() or restored.is_empty():
        check(false, "três mundos QA foram criados")
        quit(1)
        return
    var source_dir: String = saves.world_path(source)
    var trial_dir: String = saves.world_path(trial)
    var restore_dir: String = saves.world_path(restored)
    check(source_dir != trial_dir and trial_dir != restore_dir and source_dir != restore_dir, "três caminhos independentes")
    var first := PackedByteArray()
    first.resize(Storage.VOLUME)
    first.fill(3)
    first[15 + (2 << 4) + (18 << 8)] = 19
    var second := first.duplicate()
    second[0 + (2 << 4) + (18 << 8)] = 24
    var meta: Dictionary = saves.load_meta(source)
    meta["player"] = {"pos": [-17.0, 18.0, 50.0], "inventory": [[389,1,0]]}
    check(saves.save_meta(source, meta), "metadata e backup do original descartável")
    check(saves.save_entities(source, {"-17,18,50": {"type": 3, "slots": [[256,1,0]]}}), "entidade original gravada")
    check(Storage.write_chunk(source_dir, FIRST.x, FIRST.y, first), "primeiro chunk CBT1")
    check(Storage.write_chunk(source_dir, SECOND.x, SECOND.y, second), "segundo chunk CBT1")
    var before := digest(source_dir)
    var snapshot := {}
    for entry: String in FILES:
        var bytes := FileAccess.get_file_as_bytes(source_dir + "/" + entry)
        check(not bytes.is_empty(), "snapshot incluiu " + entry)
        snapshot[entry] = bytes
    for entry: String in FILES.slice(3):
        check(Storage.atomic_write_bytes(trial_dir + "/" + entry, snapshot[entry]), "copiou chunk para trial sem metadata legada")
    check(saves.chunk_format(saves.load_meta(trial)) == 2, "cópia experimental conserva metadata própria")
    check(Storage.write_chunk(trial_dir, FIRST.x, FIRST.y, first, 2), "primeiro chunk converte só na cópia")
    var pending := Storage.chunk_path(trial_dir, SECOND.x, SECOND.y)
    var pending_before := FileAccess.get_sha256(pending)
    check(DirAccess.make_dir_absolute(pending + ".tmp") == OK, "I/O do segundo arquivo bloqueado em dados QA")
    check(not Storage.write_chunk(trial_dir, SECOND.x, SECOND.y, second, 2), "falha interrompe conversão do segundo arquivo")
    var partial1 := Storage.read_checked(trial_dir, FIRST.x, FIRST.y, true)
    var partial2 := Storage.read_checked(trial_dir, SECOND.x, SECOND.y, true)
    check(partial1.format == 2 and partial1.blocks == first and partial2.format == 1 and partial2.blocks == second,
        "cópia interrompida continua legível sem perder a edição")
    check(FileAccess.get_sha256(pending) == pending_before, "o destino da operação falha não mudou")
    check(digest(source_dir) == before, "original descartável não foi alterado")
    for entry: String in FILES:
        check(Storage.atomic_write_bytes(restore_dir + "/" + entry, snapshot[entry]), "restaurou cópia de " + entry)
    check(digest(restore_dir) == before, "todo o snapshot restaurado coincide byte a byte")
    var left := Storage.read_checked(restore_dir, FIRST.x, FIRST.y)
    var right := Storage.read_checked(restore_dir, SECOND.x, SECOND.y)
    check(left.error == OK and left.format == 1 and left.blocks == first and right.error == OK
        and right.format == 1 and right.blocks == second, "dados restaurados abrem no leitor CBT1 padrão")
    check(saves.chunk_format(saves.load_meta(restored)) == 1 and saves.load_meta(restored).get("player") == saves.load_meta(source).get("player")
        and saves.load_entities(restored) == saves.load_entities(source), "inventário e entidades acompanham a restauração")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("CBT2 cópia e rollback: %d PASS, %d FAIL" % [passes, failures])
    quit(int(failures != 0))
