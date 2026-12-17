extends RefCounted
## Persistência de chunks e escrita atômica de arquivos (arquivo temporário + renomeação).

const MAGIC := 0x43425431  # "CBT1"
const VOLUME := 32768
const HEADER := 12
const MAX_COMPRESSED := VOLUME + 1024  # Folga para DEFLATE inclusive com dados aleatórios.


static func chunk_path(dir: String, cx: int, cz: int) -> String:
    return "%s/chunks/c.%d.%d.chk" % [dir, cx, cz]


## Só OK com blocks vazio identifica um chunk ausente. Um formato desconhecido
## exige um leitor compatível, mesmo se houver uma nova geração para a coordenada.
static func read_checked(dir: String, cx: int, cz: int) -> Dictionary:
    var path := chunk_path(dir, cx, cz)
    var result := {"error": OK, "blocks": PackedByteArray()}
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        var err := FileAccess.get_open_error()
        if err != ERR_FILE_NOT_FOUND:
            result.error = err
        return result
    var length := f.get_length()
    if length < 4:
        result.error = ERR_FILE_CORRUPT
    elif f.get_32() != MAGIC:
        result.error = ERR_FILE_UNRECOGNIZED
    elif length <= HEADER or length > HEADER + MAX_COMPRESSED or f.get_32() != VOLUME:
        result.error = ERR_FILE_CORRUPT
    elif f.get_32() != length - HEADER:
        result.error = ERR_FILE_CORRUPT
    else:
        var comp := f.get_buffer(length - HEADER)
        if comp.size() == length - HEADER:
            result.blocks = comp.decompress(VOLUME, FileAccess.COMPRESSION_DEFLATE)
        if result.blocks.size() != VOLUME:
            result.blocks = PackedByteArray()
            result.error = ERR_FILE_CORRUPT
    f.close()
    return result


static func read_chunk(dir: String, cx: int, cz: int) -> PackedByteArray:
    var result := read_checked(dir, cx, cz)
    if result.error != OK:
        push_warning("Chunk protegido contra gravação: %s (erro %d)" % [chunk_path(dir, cx, cz), result.error])
    return result.blocks


static func write_chunk(dir: String, cx: int, cz: int, blocks: PackedByteArray) -> bool:
    if blocks.size() != VOLUME:
        return false
    var folder := dir + "/chunks"
    if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) != OK:
        return false
    # Confere o destino na gravação, inclusive se mudou após a leitura pelo worker.
    var path := chunk_path(dir, cx, cz)
    var previous := read_checked(dir, cx, cz)
    if previous.error != OK:
        push_warning("Gravação bloqueada para preservar %s (erro %d)" % [path, previous.error])
        return false
    var comp := blocks.compress(FileAccess.COMPRESSION_DEFLATE)
    if comp.is_empty() or comp.size() > MAX_COMPRESSED:
        return false
    var data := PackedByteArray()
    data.resize(HEADER)
    data.encode_u32(0, MAGIC)
    data.encode_u32(4, VOLUME)
    data.encode_u32(8, comp.size())
    data.append_array(comp)
    return atomic_write_bytes(path, data)


static func atomic_write_bytes(path: String, bytes: PackedByteArray) -> bool:
    var tmp: String = path + ".tmp"
    var f := FileAccess.open(tmp, FileAccess.WRITE)
    if f == null:
        push_error("Não foi possível gravar %s (erro %d)" % [tmp, FileAccess.get_open_error()])
        return false
    var written := f.store_buffer(bytes)
    f.flush()
    var complete := written and f.get_error() == OK and f.get_length() == bytes.size()
    f.close()
    if not complete:
        push_error("Escrita incompleta em %s" % tmp)
        return false
    return replace_file(tmp, path)


static func replace_file(tmp: String, dest: String) -> bool:
    var err: int = DirAccess.rename_absolute(tmp, dest)
    if err != OK:
        # Uma segunda tentativa após apagar o original perderia o save se também falhasse.
        push_error("Falha ao substituir %s (erro %d)" % [dest, err])
        return false
    return true
