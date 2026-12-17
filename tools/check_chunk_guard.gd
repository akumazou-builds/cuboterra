extends SceneTree
## Exercita o destino real de gravação sem tocar em saves do jogador.
const Job = preload("res://scripts/voxel/gen_job.gd")
const Results = preload("res://scripts/voxel/chunk_results.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
var dir := "user://guard_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var path := Storage.chunk_path(dir, -4, 7)
var blocks := PackedByteArray()
var failures := 0
var checks := 0


func check(ok: bool, title: String) -> void:
    checks += 1
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func reject(bytes: PackedByteArray, error: Error, title: String) -> void:
    if not Storage.atomic_write_bytes(path, bytes):
        check(false, "preparar " + title)
        return
    var result := Storage.read_checked(dir, -4, 7)
    check(result.error == error and result.blocks.is_empty(), "leitura " + title)
    check(not Storage.write_chunk(dir, -4, 7, blocks) and FileAccess.get_file_as_bytes(path) == bytes, "proteção " + title)


func _initialize() -> void:
    var absent := Storage.read_checked(dir, -4, 7)
    check(absent.error == OK and absent.blocks.is_empty(), "ausente")
    blocks.resize(Storage.VOLUME)
    blocks.fill(255)
    check(Storage.write_chunk(dir, -4, 7, blocks), "primeira escrita")
    blocks[10] = 77
    check(Storage.write_chunk(dir, -4, 7, blocks) and Storage.read_chunk(dir, -4, 7) == blocks, "substituição CBT1")
    var original := FileAccess.get_file_as_bytes(path)
    check(not Storage.write_chunk(dir, -4, 7, blocks.slice(1)) and FileAccess.get_file_as_bytes(path) == original, "volume de entrada incorreto")
    var bad := original.duplicate()
    bad.encode_u32(0, 0x43425432)
    reject(bad, ERR_FILE_UNRECOGNIZED, "outra versão")
    var key := Vector2i(-4, 7)
    var job := Job.new()
    job.world_dir = dir
    job.key = key
    job.results = Results.new()
    job.run()
    var chunk = job.results.take_all()[0].chunk
    check(chunk.storage_error == ERR_FILE_UNRECOGNIZED, "worker conserva erro de versão")
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    world.world_dir = dir
    world.chunks[key] = chunk
    chunk.state = 1
    world._last_focus_chunk = key
    world._update_simulation(chunk, key)
    check(not chunk.simulating and not world.set_block(-64, 88, 112, 1), "terreno provisório sem simulação nem edição")
    chunk.modified = true
    world._modified_chunks[key] = true
    world._unload_chunk(key)
    check(world.chunks.has(key) and world.has_unsaved_chunks(), "falha de gravação conserva alterações")
    world.free()
    reject(PackedByteArray(), ERR_FILE_CORRUPT, "vazio")
    reject(original.slice(0, 7), ERR_FILE_CORRUPT, "cabeçalho parcial")
    reject(original.slice(0, original.size() - 1), ERR_FILE_CORRUPT, "carga truncada")
    bad = original.duplicate()
    bad.encode_u32(4, Storage.VOLUME + 1)
    reject(bad, ERR_FILE_CORRUPT, "volume incorreto")
    bad = original.duplicate()
    bad.encode_u32(8, 0xffffffff)
    reject(bad, ERR_FILE_CORRUPT, "tamanho abusivo")
    bad = original.duplicate()
    bad.encode_u32(8, 0)
    reject(bad, ERR_FILE_CORRUPT, "tamanho zero")
    bad = original.duplicate()
    bad.append(0)
    reject(bad, ERR_FILE_CORRUPT, "bytes extras")
    bad = original.slice(0, Storage.HEADER)
    var short_data := blocks.slice(0, 128).compress(FileAccess.COMPRESSION_DEFLATE)
    bad.encode_u32(8, short_data.size())
    bad.append_array(short_data)
    reject(bad, ERR_FILE_CORRUPT, "volume descomprimido incorreto")
    check(not FileAccess.file_exists(path + ".tmp"), "sem temporário abandonado")
    DirAccess.remove_absolute(path)
    DirAccess.remove_absolute(dir + "/chunks")
    DirAccess.remove_absolute(dir)
    print("Proteção de chunks: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))
