extends SceneTree
## I/O real em uma pasta descartável; nenhuma ferramenta de conversão de mundos.
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Codec = preload("res://scripts/voxel/chunk_codec.gd")
const LEGACY := Vector2i(-8, -4)
const EXPERIMENTAL := Vector2i(-9, -4)
var folder := "user://storage_v2_check_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var path := Storage.chunk_path(folder, EXPERIMENTAL.x, EXPERIMENTAL.y)
var blocks := PackedByteArray()
var failures := 0
var checks := 0


func check(ok: bool, title: String) -> void:
    checks += 1
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func reject(data: PackedByteArray, expected: Error, expected_format: int, title: String) -> void:
    if not Storage.atomic_write_bytes(path, data):
        check(false, "Preparação: " + title)
        return
    var result := Storage.read_checked(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, true)
    check(result.error == expected and result.format == expected_format and result.blocks.is_empty(), "Leitura: " + title)
    var default_refused := not Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, blocks)
    var opt_in_refused := not Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, blocks, Storage.FORMAT_CBT2)
    check(default_refused and opt_in_refused and FileAccess.get_file_as_bytes(path) == data, "Preservação: " + title)
    check(not FileAccess.file_exists(path + ".tmp"), "Sem temporário: " + title)


func check_byte_codec() -> void:
    var sample := PackedByteArray()
    sample.resize(Storage.VOLUME)
    var ids := PackedInt32Array()
    ids.resize(Storage.VOLUME)
    for cardinality in [1, 2, 17, 255, 256]:
        for i in Storage.VOLUME:
            var id: int = (cardinality - 1 - (i % cardinality)) ^ 73
            sample[i] = id
            ids[i] = id
        var reference := Codec.encode(ids)
        var fast := Codec.encode_bytes(sample)
        var read_byte := Codec.decode_bytes(fast)
        check(not reference.is_empty() and reference == fast and reference.decode_u32(4) == cardinality,
            "Bytes, paleta e digest idênticos ao genérico com %d IDs" % cardinality)
        check(read_byte.error == OK and read_byte.blocks == sample and Codec.decode(fast) == ids,
            "Decodificação byte e genérica concordam com %d IDs" % cardinality)
    var direct := Codec.encode(ids, true)
    var read_direct := Codec.decode_bytes(direct)
    check(direct.decode_u32(4) == 0 and read_direct.error == OK and read_direct.blocks == sample,
        "Leitura otimizada de u16 direto sem IDs largos")
    check(Codec.encode_bytes(sample.slice(1)).is_empty(), "Codec byte recusa volume incorreto")

    var invalid := PackedByteArray()
    invalid.resize(Storage.VOLUME + 4)
    invalid.encode_u16(0, 4096)
    invalid.encode_u16(2, 2)
    invalid[4] = 2
    var with_digest: PackedByteArray = Codec._encode_payload(invalid, 2)
    check(Codec.decode_bytes(with_digest).error == ERR_FILE_CORRUPT and Codec.decode(with_digest).is_empty(),
        "ID largo não esconde índice de paleta inválido")
    invalid[4] = 0
    invalid.encode_u16(2, 4096)
    with_digest = Codec._encode_payload(invalid, 2)
    check(Codec.decode_bytes(with_digest).error == ERR_FILE_CORRUPT and Codec.decode(with_digest).is_empty(),
        "ID largo repetido invalida a paleta")
    invalid.fill(1)
    invalid.encode_u16(0, 4096)
    invalid.encode_u16(2, 2)
    with_digest = Codec._encode_payload(invalid, 2)
    check(Codec.decode_bytes(with_digest).error == ERR_FILE_UNRECOGNIZED and not Codec.decode(with_digest).is_empty(),
        "Paleta com entrada ampla desconhecida é preservada, mesmo quando não usada")
    invalid.resize(Storage.VOLUME * 2)
    invalid.fill(0)
    invalid.encode_u16(0, 4096)
    invalid.encode_u16(Storage.VOLUME * 2 - 2, 256)
    with_digest = Codec._encode_payload(invalid, 0)
    check(Codec.decode_bytes(with_digest).error == ERR_FILE_CORRUPT and Codec.decode(with_digest).is_empty(),
        "ID largo não esconde ID inválido em u16 direto")


func _initialize() -> void:
    check_byte_codec()
    for allow_cbt2 in [false, true]:
        var missing := Storage.read_checked(folder, LEGACY.x, LEGACY.y, allow_cbt2)
        check(missing.error == OK and missing.format == 0 and missing.blocks.is_empty(),
            "Sem dados somente para chunk ausente, opt-in=%s" % allow_cbt2)
    blocks.resize(Storage.VOLUME)
    var ids := PackedInt32Array()
    ids.resize(Storage.VOLUME)
    for i in Storage.VOLUME:
        blocks[i] = i & 255
        ids[i] = i & 255
    var legacy_path := Storage.chunk_path(folder, LEGACY.x, LEGACY.y)
    check(Storage.write_chunk(folder, LEGACY.x, LEGACY.y, blocks), "Gravação padrão continua CBT1")
    var legacy := FileAccess.get_file_as_bytes(legacy_path)

    # Reproduz a montagem histórica independentemente do adaptador.
    var payload := blocks.compress(FileAccess.COMPRESSION_DEFLATE)
    var reference := PackedByteArray()
    reference.resize(12)
    reference.encode_u32(0, 0x43425431)
    reference.encode_u32(4, Storage.VOLUME)
    reference.encode_u32(8, payload.size())
    reference.append_array(payload)
    check(reference == legacy, "Layout e bytes exatos do CBT1")
    for allow_cbt2 in [false, true]:
        var loaded := Storage.read_checked(folder, LEGACY.x, LEGACY.y, allow_cbt2)
        check(loaded.error == OK and loaded.format == Storage.FORMAT_CBT1 and loaded.blocks == blocks,
            "Leitura de CBT1, opt-in=%s" % allow_cbt2)

    check(Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, blocks, Storage.FORMAT_CBT2),
        "Gravação CBT2 explicitamente escolhida")
    var experimental := FileAccess.get_file_as_bytes(path)
    check(experimental.decode_u32(0) == Codec.MAGIC and Codec.decode(experimental) == ids,
        "CBT2 interoperável com codec e SHA-256")
    var default_read := Storage.read_checked(folder, EXPERIMENTAL.x, EXPERIMENTAL.y)
    check(default_read.error == ERR_FILE_UNRECOGNIZED and default_read.format == Storage.FORMAT_CBT2
        and default_read.blocks.is_empty(), "Leitura padrão recusa CBT2")
    check(not Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, blocks)
        and FileAccess.get_file_as_bytes(path) == experimental, "Nenhum downgrade implícito")
    var opt_in := Storage.read_checked(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, true)
    check(opt_in.error == OK and opt_in.format == Storage.FORMAT_CBT2 and opt_in.blocks == blocks,
        "Leitura CBT2 opt-in conserva os 256 valores byte")
    check(FileAccess.get_file_as_bytes(legacy_path) == legacy, "CBT1 vizinho preservado")

    var edited := blocks.duplicate()
    edited[0] = 15
    edited[Storage.VOLUME - 1] = 0
    check(Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, edited, Storage.FORMAT_CBT2)
        and Storage.read_checked(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, true).blocks == edited,
        "Substituição opt-in preserva edições nas extremidades")
    var durable := FileAccess.get_file_as_bytes(path)
    check(not Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, edited, 3)
        and FileAccess.get_file_as_bytes(path) == durable, "Versão de gravação desconhecida não sobrescreve")
    check(not Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, edited.slice(1), Storage.FORMAT_CBT2)
        and FileAccess.get_file_as_bytes(path) == durable, "Volume de gravação inválido não sobrescreve")
    var tmp := path + ".tmp"
    check(DirAccess.make_dir_absolute(tmp) == OK, "Injeção de erro de temporário")
    check(not Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, blocks, Storage.FORMAT_CBT2)
        and FileAccess.get_file_as_bytes(path) == durable, "Erro da escrita temporária conserva o CBT2 anterior")
    DirAccess.remove_absolute(tmp)
    check(Storage.write_chunk(folder, EXPERIMENTAL.x, EXPERIMENTAL.y, blocks, Storage.FORMAT_CBT2),
        "Nova tentativa depois do erro")

    # A conversão requer explícita gravação v2 de um arquivo válido.
    var converted_x := -10
    var converted_path := Storage.chunk_path(folder, converted_x, EXPERIMENTAL.y)
    check(Storage.write_chunk(folder, converted_x, EXPERIMENTAL.y, blocks)
        and Storage.write_chunk(folder, converted_x, EXPERIMENTAL.y, edited, Storage.FORMAT_CBT2)
        and Storage.read_checked(folder, converted_x, EXPERIMENTAL.y, true).blocks == edited
        and FileAccess.get_file_as_bytes(converted_path).decode_u32(0) == Codec.MAGIC,
        "Atualização explícita de CBT1 descartável para CBT2")
    check(FileAccess.get_file_as_bytes(legacy_path) == legacy, "Vizinhos legados continuam intocados")

    var bad := experimental.duplicate()
    bad[Codec.HEADER] ^= 1
    reject(bad, ERR_FILE_CORRUPT, Storage.FORMAT_CBT2, "payload não confere SHA-256")
    bad = experimental.duplicate()
    bad[bad.size() - 1] ^= 1
    reject(bad, ERR_FILE_CORRUPT, Storage.FORMAT_CBT2, "digest alterado")
    reject(experimental.slice(0, Codec.HEADER), ERR_FILE_CORRUPT, Storage.FORMAT_CBT2, "cabeçalho sem payload")
    reject(experimental.slice(0, experimental.size() - 1), ERR_FILE_CORRUPT, Storage.FORMAT_CBT2, "fim truncado")
    bad = experimental.duplicate()
    bad.resize(Codec.MAX_FILE + 1)
    reject(bad, ERR_FILE_CORRUPT, Storage.FORMAT_CBT2, "arquivo excede limite antes da leitura integral")
    bad = experimental.duplicate()
    bad.encode_u32(0, Codec.MAGIC + 1)
    reject(bad, ERR_FILE_UNRECOGNIZED, 0, "magic desconhecido")
    reject(legacy.slice(0, legacy.size() - 1), ERR_FILE_CORRUPT, Storage.FORMAT_CBT1, "CBT1 truncado também no opt-in")

    ids.fill(3)
    ids[Storage.VOLUME - 1] = 4096
    var wide := Codec.encode(ids)
    check(not wide.is_empty() and Codec.decode(wide) == ids and wide.decode_u32(4) > 0, "Fixture v2 válida com ID amplo em paleta")
    reject(wide, ERR_FILE_UNRECOGNIZED, Storage.FORMAT_CBT2, "ID de 16 bits em paleta não é truncado")
    for i in Storage.VOLUME:
        ids[i] = i & 255
    ids[Storage.VOLUME - 1] = 65535
    wide = Codec.encode(ids)
    check(not wide.is_empty() and Codec.decode(wide) == ids and wide.decode_u32(4) == 0, "Fixture v2 válida em u16 direto")
    reject(wide, ERR_FILE_UNRECOGNIZED, Storage.FORMAT_CBT2, "ID de 16 bits direto não é truncado")

    for saved in [legacy_path, path, converted_path, folder + "/chunks", folder]:
        check(DirAccess.remove_absolute(saved) == OK, "Limpeza descartável: " + str(saved).get_file())
    print("Storage CBT2 opt-in: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))
