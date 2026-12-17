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
    return _encode_payload(raw, count)


## O runtime ainda usa bytes. A mesma ordem da paleta genérica (primeira
## ocorrência) garante que os dois caminhos produzam o mesmo arquivo.
static func encode_bytes(blocks: PackedByteArray) -> PackedByteArray:
    if blocks.size() != VOLUME:
        return PackedByteArray()
    var raw := PackedByteArray()
    var first: int = blocks[0]
    if blocks.count(first) == VOLUME:
        raw.resize(VOLUME + 2)
        raw.encode_u16(0, first)
        return _encode_payload(raw, 1)
    var slots := PackedInt32Array()
    slots.resize(256)
    slots.fill(-1)
    var indices := PackedByteArray()
    indices.resize(VOLUME)
    raw.resize(512)
    var count := 0
    for i in VOLUME:
        var id: int = blocks[i]
        var slot: int = slots[id]
        if slot == -1:
            slot = count
            slots[id] = slot
            raw.encode_u16(slot * 2, id)
            count += 1
        indices[i] = slot
    raw.resize(count * 2)
    raw.append_array(indices)
    return _encode_payload(raw, count)


static func _encode_payload(raw: PackedByteArray, count: int) -> PackedByteArray:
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


static func _decode_payload(data: PackedByteArray) -> PackedByteArray:
    if data.size() <= HEADER + DIGEST or data.size() > MAX_FILE:
        return PackedByteArray()
    var count := data.decode_u32(4)
    if data.decode_u32(0) != MAGIC or count > 256:
        return PackedByteArray()
    var end := data.size() - DIGEST
    if _digest(data.slice(0, end)) != data.slice(end):
        return PackedByteArray()
    var expected := VOLUME * 2 if count == 0 else VOLUME + count * 2
    var raw := data.slice(HEADER, end).decompress(expected, FileAccess.COMPRESSION_DEFLATE)
    return raw if raw.size() == expected else PackedByteArray()


static func decode(data: PackedByteArray) -> PackedInt32Array:
    var raw := _decode_payload(data)
    if raw.is_empty():
        return PackedInt32Array()
    var count := data.decode_u32(4)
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



## Diferencia dados inválidos de um arquivo legítimo com IDs fora do
## runtime atual. Não deixe um ID amplo ocultar índices/IDs inválidos.
static func decode_bytes(data: PackedByteArray) -> Dictionary:
    var result := {"error": ERR_FILE_CORRUPT, "blocks": PackedByteArray()}
    var raw := _decode_payload(data)
    if raw.is_empty():
        return result
    var count := data.decode_u32(4)
    var blocks := PackedByteArray()
    blocks.resize(VOLUME)
    if count == 0:
        var wide := false
        for i in VOLUME:
            var hi: int = raw[i * 2 + 1]
            if hi != 0:
                if hi < 16:
                    return result
                wide = true
            else:
                blocks[i] = raw[i * 2]
        if wide:
            result.error = ERR_FILE_UNRECOGNIZED
            return result
    elif count == 1:
        var id := raw.decode_u16(0)
        if not _valid(id) or raw.slice(2).count(0) != VOLUME:
            return result
        if id > 255:
            result.error = ERR_FILE_UNRECOGNIZED
            return result
        blocks.fill(id)
    else:
        var palette := PackedByteArray()
        palette.resize(count)
        var used := PackedByteArray()
        used.resize(256)
        var wide_ids := {}
        for position in count:
            var id := raw.decode_u16(position * 2)
            if not _valid(id):
                return result
            if id > 255:
                if wide_ids.has(id):
                    return result
                wide_ids[id] = true
            else:
                if used[id] != 0:
                    return result
                used[id] = 1
                palette[position] = id
        var offset := count * 2
        if not wide_ids.is_empty():
            if count < 256:
                for i in VOLUME:
                    if raw[offset + i] >= count:
                        return result
            result.error = ERR_FILE_UNRECOGNIZED
            return result
        if count == 256:
            # Todo byte é um índice válido quando a paleta está cheia.
            for i in VOLUME:
                blocks[i] = palette[raw[offset + i]]
        else:
            for i in VOLUME:
                var slot: int = raw[offset + i]
                if slot >= count:
                    return result
                blocks[i] = palette[slot]
    result.error = OK
    result.blocks = blocks
    return result
