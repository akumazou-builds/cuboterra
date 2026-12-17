extends SceneTree
## Exercita um CBT1 descartável, sem converter arquivos do usuário.
const Codec = preload("res://scripts/voxel/chunk_codec.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
var failures := 0


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _fixture(raw: PackedByteArray, count: int) -> PackedByteArray:
    # Fabrica carga inválida com soma correta para exercitar a validação interna.
    var data := PackedByteArray()
    data.resize(8)
    data.encode_u32(0, Codec.MAGIC)
    data.encode_u32(4, count)
    data.append_array(raw.compress(FileAccess.COMPRESSION_DEFLATE))
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    context.update(data)
    data.append_array(context.finish())
    return data


func _bench(blocks: PackedInt32Array, direct: bool) -> void:
    const N := 9
    var times_in := PackedInt64Array()
    var times_out := PackedInt64Array()
    var bytes := 0
    var equal := true
    for i in N:
        var start := Time.get_ticks_usec()
        var data := Codec.encode(blocks, direct)
        var middle := Time.get_ticks_usec()
        var decoded := Codec.decode(data)
        times_out.append(Time.get_ticks_usec() - middle)
        times_in.append(middle - start)
        equal = equal and blocks == decoded
        bytes = data.size()
    times_in.sort()
    times_out.sort()
    check(equal, "releitura em todas as amostras")
    print("CBT2 ", "u16" if direct else "paleta", " bytes=", bytes,
        " mediana gravação em memória (us)=", times_in[4], " leitura (us)=", times_out[4])


func _initialize() -> void:
    var dir := "user://test_codec_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    var legacy := PackedByteArray()
    legacy.resize(Codec.VOLUME)
    for i in Codec.VOLUME:
        legacy[i] = i % 256
    check(Storage.write_chunk(dir, -3, 7, legacy), "criação de CBT1")
    var original := FileAccess.get_file_as_bytes(Storage.chunk_path(dir, -3, 7))
    var loaded := Storage.read_chunk(dir, -3, 7)
    check(legacy == loaded and original.decode_u32(0) == Storage.MAGIC, "leitura de CBT1")
    var blocks := PackedInt32Array(Array(loaded))
    var data := Codec.encode(blocks)
    check(Codec.decode(data) == blocks and data.decode_u32(4) == 256, "256 estados em CBT2")
    check(FileAccess.get_file_as_bytes(Storage.chunk_path(dir, -3, 7)) == original, "original intacto")
    DirAccess.remove_absolute(Storage.chunk_path(dir, -3, 7))
    DirAccess.remove_absolute(dir + "/chunks")
    DirAccess.remove_absolute(dir)
    check(Codec.decode(original).is_empty(), "versão legada exige leitor próprio")
    for offset in [0, 4, 8, data.size() - 1]:
        var bad := data.duplicate()
        bad[offset] ^= 1
        check(Codec.decode(bad).is_empty(), "corrupção no byte %d" % offset)
    check(Codec.decode(data.slice(0, 7)).is_empty(), "cabeçalho truncado")
    check(Codec.decode(data.slice(0, data.size() - 1)).is_empty(), "arquivo truncado")
    data.resize(Codec.MAX_FILE + 1)
    check(Codec.decode(data).is_empty(), "arquivo excessivo")
    blocks[0] = 65535
    data = Codec.encode(blocks)
    check(Codec.decode(data) == blocks and data.decode_u32(4) == 0, "257 estados e ID máximo")
    for id in [-1, 256, 4095, 65536]:
        blocks[0] = id
        check(Codec.encode(blocks).is_empty() and Codec.encode(blocks, true).is_empty(),
            "rejeita ID %d" % id)
    check(Codec.encode(blocks.slice(1)).is_empty(), "volume incorreto")
    var raw := PackedByteArray()
    raw.resize(Codec.VOLUME + 2)
    raw[2] = 1
    check(Codec.decode(_fixture(raw, 1)).is_empty(), "índice fora da paleta")
    raw[2] = 0
    raw.encode_u16(0, 256)
    check(Codec.decode(_fixture(raw, 1)).is_empty(), "item na paleta")
    raw.resize(2 * Codec.VOLUME)
    check(Codec.decode(_fixture(raw, 0)).is_empty(), "item em dados diretos")
    blocks.fill(4096)
    check(Codec.decode(Codec.encode(blocks)) == blocks, "paleta unitária")
    for i in Codec.VOLUME:
        blocks[i] = 4096 + ((i >> 5) % 12)
    _bench(blocks, false)
    _bench(blocks, true)
    quit(int(failures != 0))
