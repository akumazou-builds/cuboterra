extends RefCounted
## Optional, narrow TLS application frames. Never serialize Variants or commands.
const SUBPROTOCOL := "cuboterra-lan-chat-v1"
const TEAM_SUBPROTOCOL := "cuboterra-lan-chat-v2"
const OPERATOR_SUBPROTOCOL := "cuboterra-lan-chat-v3"
const USAGE := "/msg <host|guest-id> <message>"
const MAGIC := 0x314d5443  # "CTM1", little endian
const HEADER := 13
const REQUEST := 1
const DELIVERY := 2
const REFUSED := 3
const TEAM_REQUEST := 4
const TEAM_DELIVERY := 5
const TEAM_REFUSED := 6
const OPERATOR_STATE := 7
const OPERATOR_JOIN := 8
const OPERATOR_LEAVE := 9
const OPERATOR_RESULT := 10
const TEAM_ID_MAX := 16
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


static func valid_team_id(id: String) -> bool:
    if id.is_empty() or id.length() > TEAM_ID_MAX:
        return false
    for c: String in id:
        if c not in "abcdefghijklmnopqrstuvwxyz0123456789_-":
            return false
    return true


static func team_envelope(source: int, epoch: int, team_id: String, text: String) -> PackedByteArray:
    var data := envelope(TEAM_DELIVERY, source, epoch, "")
    data.append(team_id.length())
    data.append_array(team_id.to_ascii_buffer())
    data.append_array(text.to_utf8_buffer())
    return data


static func has_team_delivery_header(data: PackedByteArray) -> bool:
    return data.size() >= HEADER + 3 and data.size() <= HEADER + MAX_BYTES + TEAM_ID_MAX + 1 \
        and data.decode_u32(0) == MAGIC and data[4] == TEAM_DELIVERY


static func team_delivery(data: PackedByteArray) -> Dictionary:
    if not has_team_delivery_header(data):
        return {}
    var name_size: int = data[HEADER]
    var body_offset := HEADER + 1 + name_size
    if name_size <= 0 or name_size > TEAM_ID_MAX or body_offset >= data.size():
        return {}
    var name_bytes := data.slice(HEADER + 1, body_offset)
    var team_id := name_bytes.get_string_from_ascii()
    if not valid_team_id(team_id) or team_id.to_ascii_buffer() != name_bytes:
        return {}
    var bytes := data.slice(body_offset)
    if bytes.size() > MAX_BYTES or not valid_utf8(bytes):
        return {}
    var value := bytes.get_string_from_utf8()
    if not valid_text(value) or value.to_utf8_buffer() != bytes:
        return {}
    return {"team": team_id, "text": value}
