extends RefCounted
## Codec independente de disco. O resultado vazio indica erro, nunca terreno vazio.
## CBT2 (little-endian): magic e contagem da paleta (u32), DEFLATE, SHA-256
## do cabeçalho e dos bytes comprimidos. A contagem zero indica IDs u16 diretos.
## Com paleta, a carga começa com os IDs u16 e termina com VOLUME índices u8.

const MAGIC := 0x43425432
const VOLUME := 32768
const HEADER := 8
const DIGEST := 32
const MAX_FILE := HEADER + 2 * VOLUME + 1024 + DIGEST


static func _valid(id: int) -> bool:
    return (id >= 0 and id <= 255) or (id >= 4096 and id <= 65535)


static func _digest(data: PackedByteArray) -> PackedByteArray:
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    context.update(data)
    return context.finish()


static func encode(blocks: PackedInt32Array, force_direct: bool = false) -> PackedByteArray:
    if blocks.size() != VOLUME:
        return PackedByteArray()
    var count := 0
    var raw := PackedByteArray()
    if not force_direct:
        var indices := PackedByteArray()
        indices.resize(VOLUME)
        var slots := {}
        for i in VOLUME:
            var id: int = blocks[i]
            var slot: int = slots.get(id, -1)
            if slot == -1:
                if not _valid(id):
                    return PackedByteArray()
                if count == 256:
                    force_direct = true
                    break
                slot = count
                slots[id] = slot
                count += 1
                raw.resize(count * 2)
                raw.encode_u16(slot * 2, id)
            indices[i] = slot
        if not force_direct:
            raw.append_array(indices)
    if force_direct:
        count = 0
        raw.resize(VOLUME * 2)
        for i in VOLUME:
            if not _valid(blocks[i]):
                return PackedByteArray()
            raw.encode_u16(i * 2, blocks[i])
    var payload := raw.compress(FileAccess.COMPRESSION_DEFLATE)
    if payload.is_empty() or payload.size() > MAX_FILE - HEADER - DIGEST:
        return PackedByteArray()
    var data := PackedByteArray()
    data.resize(HEADER)
    data.encode_u32(0, MAGIC)
    data.encode_u32(4, count)
    data.append_array(payload)
    data.append_array(_digest(data))
    return data


static func decode(data: PackedByteArray) -> PackedInt32Array:
    if data.size() <= HEADER + DIGEST or data.size() > MAX_FILE:
        return PackedInt32Array()
    var count := data.decode_u32(4)
    if data.decode_u32(0) != MAGIC or count > 256:
        return PackedInt32Array()
    var end := data.size() - DIGEST
    if _digest(data.slice(0, end)) != data.slice(end):
        return PackedInt32Array()
    var expected := VOLUME * 2 if count == 0 else VOLUME + count * 2
    var raw := data.slice(HEADER, end).decompress(expected, FileAccess.COMPRESSION_DEFLATE)
    if raw.size() != expected:
        return PackedInt32Array()
    var blocks := PackedInt32Array()
    blocks.resize(VOLUME)
    if count == 0:
        for i in VOLUME:
            var id := raw.decode_u16(2 * i)
            if not _valid(id):
                return PackedInt32Array()
            blocks[i] = id
        return blocks
    var palette := PackedInt32Array()
    for i in count:
        var id := raw.decode_u16(i * 2)
        if not _valid(id) or palette.has(id):
            return PackedInt32Array()
        palette.append(id)
    for i in VOLUME:
        var slot: int = raw[count * 2 + i]
        if slot >= count:
            return PackedInt32Array()
        blocks[i] = palette[slot]
    return blocks
