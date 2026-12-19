extends RefCounted
## Persistência de chunks e escrita atômica de arquivos (arquivo temporário + renomeação).

const Codec = preload("res://scripts/voxel/chunk_codec.gd")
const FORMAT_CBT1 := 1
const FORMAT_CBT2 := 2
const MAGIC := 0x43425431  # "CBT1"
const VOLUME := 32768
const HEADER := 12
const MAX_COMPRESSED := VOLUME + 1024  # Folga para DEFLATE inclusive com dados aleatórios.


static func chunk_path(dir: String, cx: int, cz: int) -> String:
    return "%s/chunks/c.%d.%d.chk" % [dir, cx, cz]


## Só OK com blocks vazio identifica um chunk ausente. Um formato desconhecido
## ou IDs fora da grade de bytes protegem o arquivo contra gravação.
static func read_checked(dir: String, cx: int, cz: int, allow_cbt2: bool = false) -> Dictionary:
    var path := chunk_path(dir, cx, cz)
    var result := {"error": OK, "blocks": PackedByteArray(), "format": 0}
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        var err := FileAccess.get_open_error()
        if err != ERR_FILE_NOT_FOUND:
            result.error = err
        return result
    var length := f.get_length()
    if length < 4:
        result.error = ERR_FILE_CORRUPT
    else:
        match f.get_32():
            MAGIC:
                result.format = FORMAT_CBT1
                _read_cbt1(f, length, result)
            Codec.MAGIC:
                result.format = FORMAT_CBT2
                if allow_cbt2:
                    _read_cbt2(f, length, result)
                else:
                    result.error = ERR_FILE_UNRECOGNIZED
            _:
                result.error = ERR_FILE_UNRECOGNIZED
    f.close()
    return result


static func _read_cbt1(f: FileAccess, length: int, result: Dictionary) -> void:
    if length <= HEADER or length > HEADER + MAX_COMPRESSED or f.get_32() != VOLUME:
        result.error = ERR_FILE_CORRUPT
        return
    if f.get_32() != length - HEADER:
        result.error = ERR_FILE_CORRUPT
        return
    var comp := f.get_buffer(length - HEADER)
    if comp.size() == length - HEADER:
        result.blocks = _inflate_cbt1(comp)
    if result.blocks.size() != VOLUME:
        result.blocks = PackedByteArray()
        result.error = ERR_FILE_CORRUPT


## Decodifica o mesmo CBT1 nativo de um buffer, sem abrir ou criar arquivos.
static func decode_cbt1_bytes(data: PackedByteArray) -> PackedByteArray:
    if data.size() <= HEADER or data.size() > HEADER + MAX_COMPRESSED \
            or data.decode_u32(0) != MAGIC or data.decode_u32(4) != VOLUME \
            or data.decode_u32(8) != data.size() - HEADER:
        return PackedByteArray()
    return _inflate_cbt1(data.slice(HEADER))


static func _inflate_cbt1(comp: PackedByteArray) -> PackedByteArray:
    var blocks := comp.decompress(VOLUME, FileAccess.COMPRESSION_DEFLATE)
    return blocks if blocks.size() == VOLUME else PackedByteArray()


static func _read_cbt2(f: FileAccess, length: int, result: Dictionary) -> void:
    # Limite de arquivo antes da leitura integral. O codec também limita
    # a descompressão e verifica o SHA-256 do cabeçalho e do payload.
    if length <= Codec.HEADER + Codec.DIGEST or length > Codec.MAX_FILE:
        result.error = ERR_FILE_CORRUPT
        return
    f.seek(0)
    var data := f.get_buffer(length)
    if data.size() != length:
        result.error = ERR_FILE_CORRUPT
        return
    var decoded := Codec.decode_bytes(data)
    result.error = decoded.error
    result.blocks = decoded.blocks


static func read_chunk(dir: String, cx: int, cz: int) -> PackedByteArray:
    var result := read_checked(dir, cx, cz)
    if result.error != OK:
        push_warning("Chunk protegido contra gravação: %s (erro %d)" % [chunk_path(dir, cx, cz), result.error])
    return result.blocks


## O formato 2 é opt-in; a gravação normal não muda o CBT1 nem rebaixa CBT2.
static func write_chunk(dir: String, cx: int, cz: int, blocks: PackedByteArray, format: int = FORMAT_CBT1) -> bool:
    if blocks.size() != VOLUME or (format != FORMAT_CBT1 and format != FORMAT_CBT2):
        return false
    var folder := dir + "/chunks"
    if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_recursive_absolute(folder) != OK:
        return false
    # Confere o destino na gravação, inclusive se mudou após a leitura pelo worker.
    var path := chunk_path(dir, cx, cz)
    var previous := read_checked(dir, cx, cz, format == FORMAT_CBT2)
    if previous.error != OK:
        push_warning("Gravação bloqueada para preservar %s (erro %d)" % [path, previous.error])
        return false
    var data := Codec.encode_bytes(blocks) if format == FORMAT_CBT2 else _encode_cbt1(blocks)
    return not data.is_empty() and atomic_write_bytes(path, data)


static func _encode_cbt1(blocks: PackedByteArray) -> PackedByteArray:
    var comp := blocks.compress(FileAccess.COMPRESSION_DEFLATE)
    if comp.is_empty() or comp.size() > MAX_COMPRESSED:
        return PackedByteArray()
    var data := PackedByteArray()
    data.resize(HEADER)
    data.encode_u32(0, MAGIC)
    data.encode_u32(4, VOLUME)
    data.encode_u32(8, comp.size())
    data.append_array(comp)
    return data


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
