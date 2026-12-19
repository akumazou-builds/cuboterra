extends RefCounted
## Optional, narrow TLS application frames. Never serialize Variants or commands.
const SUBPROTOCOL := "cuboterra-lan-chat-v1"
const USAGE := "/msg <host|guest-id> <message>"
const MAGIC := 0x314d5443  # "CTM1", little endian
const HEADER := 13
const REQUEST := 1
const DELIVERY := 2
const REFUSED := 3
const MAX_BYTES := 384
const MAX_CHARS := 140
const MAX_PEER := 2147483647
const MESSAGE_INTERVAL_US := 750000
const DELIVERY_INTERVAL_US := 200000


static func valid_text(value: String) -> bool:
    if value.is_empty() or value.length() > MAX_CHARS or value.strip_edges().is_empty() or value.to_utf8_buffer().size() > MAX_BYTES:
        return false
    for i in value.length():
        var cp := value.unicode_at(i)
        if cp < 32 or (cp >= 127 and cp <= 159) or cp in [0x061c, 0x200e, 0x200f, 0xfeff] \
                or (cp >= 0x2028 and cp <= 0x202e) or (cp >= 0x2060 and cp <= 0x206f):
            return false
    return true


static func valid_utf8(bytes: PackedByteArray) -> bool:
    var remaining := 0
    var least := 0x80
    var greatest := 0xbf
    for byte: int in bytes:
        if remaining > 0:
            if byte < least or byte > greatest:
                return false
            remaining -= 1
            least = 0x80
            greatest = 0xbf
        elif byte < 0x80:
            if byte < 32 or byte == 127:
                return false
            continue
        elif byte >= 0xc2 and byte <= 0xdf:
            remaining = 1
        elif byte >= 0xe0 and byte <= 0xef:
            remaining = 2
            least = 0xa0 if byte == 0xe0 else 0x80
            greatest = 0x9f if byte == 0xed else 0xbf
        elif byte >= 0xf0 and byte <= 0xf4:
            remaining = 3
            least = 0x90 if byte == 0xf0 else 0x80
            greatest = 0x8f if byte == 0xf4 else 0xbf
        else:
            return false
    return remaining == 0


static func envelope(kind: int, id: int, epoch: int, message: String) -> PackedByteArray:
    var data := PackedByteArray()
    data.resize(HEADER)
    data.encode_u32(0, MAGIC)
    data[4] = kind
    data.encode_u32(5, id)
    data.encode_u32(9, epoch)
    data.append_array(message.to_utf8_buffer())
    return data


static func has_header(data: PackedByteArray) -> bool:
    return data.size() >= HEADER and data.size() <= HEADER + MAX_BYTES and data.decode_u32(0) == MAGIC


static func message_text(data: PackedByteArray) -> String:
    var bytes := data.slice(HEADER)
    if not valid_utf8(bytes):
        return ""
    var value := bytes.get_string_from_utf8()
    return value if valid_text(value) and value.to_utf8_buffer() == bytes else ""
