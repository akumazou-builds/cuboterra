extends RefCounted
## Stop-and-wait framing for a single terrain envelope over an ordered,
## reliable channel. Not transport/authentication; caller owns admission,
## global byte budget, timeout and disconnect cleanup.

const Envelope = preload("res://scripts/core/terrain_snapshot_envelope.gd")
const MAGIC := 0x31465254 # TRF1
const HEADER := 13
const START := 1
const DATA := 2
const ACK := 3
const FRAGMENT_BYTES := 8192
const MAX_FRAME_BYTES := HEADER + FRAGMENT_BYTES
const MAX_ID := 0xffffffff


## Lets a transport reserve a shared budget before asking Receiver to allocate.
static func announced_size(packet: PackedByteArray) -> int:
    return Wire.announced_size(packet)


class Wire:
    static func _frame(kind: int, id: int, field: int, body := PackedByteArray()) -> PackedByteArray:
        var result := PackedByteArray()
        result.resize(HEADER)
        result.encode_u32(0, MAGIC)
        result[4] = kind
        result.encode_u32(5, id)
        result.encode_u32(9, field)
        result.append_array(body)
        return result


    static func _is_kind(packet: PackedByteArray, kind: int) -> bool:
        return packet.size() >= HEADER and packet.size() <= MAX_FRAME_BYTES \
            and packet.decode_u32(0) == MAGIC and packet[4] == kind and packet.decode_u32(5) != 0

    static func announced_size(packet: PackedByteArray) -> int:
        if packet.size() != HEADER or not _is_kind(packet, START):
            return 0
        var n := packet.decode_u32(9)
        return n if n >= Envelope.HEADER and n <= Envelope.MAX_BYTES else 0


class Sender:
    var _id := 0
    var _payload := PackedByteArray()
    var _offset := -1
    var _awaiting := -1
    var _done := false

    func begin(transfer_id: int, payload: PackedByteArray) -> bool:
        if _id != 0 or transfer_id <= 0 or transfer_id > MAX_ID or payload.size() < Envelope.HEADER \
                or payload.size() > Envelope.MAX_BYTES:
            return false
        _id = transfer_id
        _payload = payload.duplicate()
        return true

    ## Empty until the current frame has a matching ACK. No implicit retries.
    func next_frame() -> PackedByteArray:
        if _id == 0 or _done or _awaiting >= 0:
            return PackedByteArray()
        if _offset < 0:
            _awaiting = 0
            return Wire._frame(START, _id, _payload.size())
        _awaiting = mini(_offset + FRAGMENT_BYTES, _payload.size())
        return Wire._frame(DATA, _id, _offset, _payload.slice(_offset, _awaiting))

    func accept_ack(packet: PackedByteArray) -> bool:
        if _id == 0 or _done or _awaiting < 0 or packet.size() != HEADER or not Wire._is_kind(packet, ACK) \
                or packet.decode_u32(5) != _id or packet.decode_u32(9) != _awaiting:
            return false
        _offset = _awaiting
        _awaiting = -1
        if _offset == _payload.size():
            _done = true
            _payload = PackedByteArray()
        return true

    func completed() -> bool:
        return _done

    func abort() -> void:
        _id = 0
        _payload = PackedByteArray()
        _offset = -1
        _awaiting = -1
        _done = false


class Receiver:
    var _id := 0
    var _expected_size := 0
    var _bytes := PackedByteArray()
    var _received := 0
    var _ack_pending := false

    ## Reserve one bounded envelope only after the caller authorizes START.
    ## Until take_ack(), reject every additional frame without modifying state.
    func accept(packet: PackedByteArray) -> bool:
        if _ack_pending:
            return false
        if _id == 0:
            var n := Wire.announced_size(packet)
            if n == 0:
                return false
            if _bytes.resize(n) != OK:
                return false
            _id = packet.decode_u32(5)
            _expected_size = n
            _ack_pending = true
            return true
        if _received == _expected_size or not Wire._is_kind(packet, DATA) or packet.decode_u32(5) != _id \
                or packet.decode_u32(9) != _received:
            return false
        var expected := mini(FRAGMENT_BYTES, _expected_size - _received)
        if packet.size() != HEADER + expected:
            return false
        for i in expected:
            _bytes[_received + i] = packet[HEADER + i]
        _received += expected
        _ack_pending = true
        return true

    func take_ack() -> PackedByteArray:
        if not _ack_pending:
            return PackedByteArray()
        _ack_pending = false
        return Wire._frame(ACK, _id, _received)

    ## Never return an incomplete payload; consumes both bytes and receiver
    ## slot after final ACK is obtained. Caller still validates the envelope.
    func take_complete() -> PackedByteArray:
        if _id == 0 or _received != _expected_size or _ack_pending:
            return PackedByteArray()
        var data := _bytes
        abort()
        return data

    func abort() -> void:
        _id = 0
        _expected_size = 0
        _bytes = PackedByteArray()
        _received = 0
        _ack_pending = false
