extends RefCounted
## Persistência de chunks e escrita atômica de arquivos (arquivo temporário + renomeação).

const MAGIC := 0x43425431  # "CBT1"
const VOLUME := 32768


static func chunk_path(dir: String, cx: int, cz: int) -> String:
    return "%s/chunks/c.%d.%d.chk" % [dir, cx, cz]


static func read_chunk(dir: String, cx: int, cz: int) -> PackedByteArray:
    var path: String = chunk_path(dir, cx, cz)
    if not FileAccess.file_exists(path):
        return PackedByteArray()
    var f := FileAccess.open(path, FileAccess.READ)
    if f == null:
        push_warning("Chunk ilegível: %s (erro %d)" % [path, FileAccess.get_open_error()])
        return PackedByteArray()
    var ok: bool = f.get_length() >= 12 and f.get_32() == MAGIC
    var raw_size: int = 0
    var comp := PackedByteArray()
    if ok:
        raw_size = f.get_32()
        var comp_size: int = f.get_32()
        if comp_size > 0 and comp_size <= f.get_length():
            comp = f.get_buffer(comp_size)
        ok = raw_size == VOLUME and comp.size() == comp_size
    f.close()
    if not ok:
        push_warning("Chunk corrompido (será regenerado): %s" % path)
        return PackedByteArray()
    var raw: PackedByteArray = comp.decompress(raw_size, FileAccess.COMPRESSION_DEFLATE)
    if raw.size() != VOLUME:
        push_warning("Chunk com tamanho inválido (será regenerado): %s" % path)
        return PackedByteArray()
    return raw


static func write_chunk(dir: String, cx: int, cz: int, blocks: PackedByteArray) -> bool:
    var folder: String = dir + "/chunks"
    if not DirAccess.dir_exists_absolute(folder):
        DirAccess.make_dir_recursive_absolute(folder)
    var comp: PackedByteArray = blocks.compress(FileAccess.COMPRESSION_DEFLATE)
    var path: String = chunk_path(dir, cx, cz)
    var tmp: String = path + ".tmp"
    var f := FileAccess.open(tmp, FileAccess.WRITE)
    if f == null:
        push_error("Não foi possível gravar o chunk %s (erro %d)" % [tmp, FileAccess.get_open_error()])
        return false
    f.store_32(MAGIC)
    f.store_32(blocks.size())
    f.store_32(comp.size())
    f.store_buffer(comp)
    f.flush()
    f.close()
    return replace_file(tmp, path)


static func atomic_write_bytes(path: String, bytes: PackedByteArray) -> bool:
    var tmp: String = path + ".tmp"
    var f := FileAccess.open(tmp, FileAccess.WRITE)
    if f == null:
        push_error("Não foi possível gravar %s (erro %d)" % [tmp, FileAccess.get_open_error()])
        return false
    f.store_buffer(bytes)
    f.flush()
    f.close()
    return replace_file(tmp, path)


static func replace_file(tmp: String, dest: String) -> bool:
    var err: int = DirAccess.rename_absolute(tmp, dest)
    if err == OK:
        return true
    if FileAccess.file_exists(dest):
        DirAccess.remove_absolute(dest)
        err = DirAccess.rename_absolute(tmp, dest)
    if err != OK:
        push_error("Falha ao substituir %s (erro %d)" % [dest, err])
        return false
    return true
