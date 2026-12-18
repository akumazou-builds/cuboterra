extends Node
## Transporte LAN de exploração para duas pessoas. O anfitrião oferece a
## semente e aceita apenas posições cosméticas, nunca ações ou dados do mundo.
signal world_offered(seed: int)
signal session_status(message: String)
signal session_failed(message: String)
signal remote_pose(peer_id: int, position: Vector3, yaw: float)
signal remote_left(peer_id: int)

enum Role { IDLE, HOST, GUEST }

const PROTOCOL := 1
const HOST_ID := 1
const HELLO_TIMEOUT := 6.0
const SEND_INTERVAL_US := 100_000
const RECEIVE_INTERVAL_US := 40_000
const MAX_SEQUENCE := 2_147_483_647
const WORLD_LIMIT := 1_048_576.0
# World metadata is JSON; use only integers exactly representable as doubles.
const MAX_EXACT_SEED := 9_007_199_254_740_991

var _role := Role.IDLE
var _peer: ENetMultiplayerPeer
var _seed := 0
var _guest_id := 0
var _accepted := false
var _rejecting := false
var _deadline: Timer
var _send_sequence := 0
var _last_send_us := -SEND_INTERVAL_US
var _receive_sequence := 0
var _last_receive_us := -RECEIVE_INTERVAL_US


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _deadline = Timer.new()
    _deadline.one_shot = true
    _deadline.ignore_time_scale = true
    add_child(_deadline)
    _deadline.timeout.connect(_on_deadline)
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    multiplayer.connected_to_server.connect(_on_connected_to_server)
    multiplayer.connection_failed.connect(_on_connection_failed)
    multiplayer.server_disconnected.connect(_on_server_disconnected)


## Connect only to a literal IPv4 address in RFC 1918 or loopback.
## No DNS, broadcast discovery, wildcard listener, UPnP or Internet service.
func host(seed: int, port: int, bind_address: String = "") -> Error:
    if not _transport_available():
        return ERR_ALREADY_IN_USE
    if not _valid_port(port) or not _valid_seed(seed):
        return ERR_INVALID_PARAMETER
    var address := bind_address.strip_edges()
    if address.is_empty():
        address = _default_bind()
    if not _private_ipv4(address):
        return ERR_INVALID_PARAMETER
    var next := ENetMultiplayerPeer.new()
    next.set_bind_ip(address)
    var error := next.create_server(port, 1, 2)
    if error != OK:
        return error
    _seed = seed
    _setup(next, Role.HOST)
    session_status.emit("Hospedando LAN em %s:%d. Aguardando uma pessoa." % [address, port])
    return OK


func join(address: String, port: int) -> Error:
    if not _transport_available():
        return ERR_ALREADY_IN_USE
    address = address.strip_edges()
    if not _private_ipv4(address) or not _valid_port(port):
        return ERR_INVALID_PARAMETER
    var next := ENetMultiplayerPeer.new()
    var error := next.create_client(address, port, 2)
    if error != OK:
        return error
    _setup(next, Role.GUEST)
    _deadline.start(HELLO_TIMEOUT)
    session_status.emit("Conectando a %s:%d…" % [address, port])
    return OK


func close() -> void:
    _reset()


func send_pose(position: Vector3, yaw: float) -> void:
    if not _accepted or _peer == null or not is_finite(yaw):
        return
    var angle := wrapf(yaw, -PI, PI)
    if not _valid_pose(position, angle) or _send_sequence >= MAX_SEQUENCE:
        return
    var now := Time.get_ticks_usec()
    if now - _last_send_us < SEND_INTERVAL_US:
        return
    _last_send_us = now
    _send_sequence += 1
    if _role == Role.HOST:
        _rpc_host_pose.rpc_id(_guest_id, _send_sequence, position, angle)
    elif _role == Role.GUEST:
        _rpc_guest_pose.rpc_id(HOST_ID, _send_sequence, position, angle)


func _transport_available() -> bool:
    var current := multiplayer.multiplayer_peer
    return _role == Role.IDLE and (current == null or current is OfflineMultiplayerPeer)


func _setup(peer: ENetMultiplayerPeer, role: Role) -> void:
    _role = role
    _peer = peer
    multiplayer.multiplayer_peer = peer


func _reset() -> void:
    var id := _guest_id if _role == Role.HOST else HOST_ID
    var has_remote := _accepted
    var peer := _peer
    _deadline.stop()
    _role = Role.IDLE
    _peer = null
    _seed = 0
    _guest_id = 0
    _accepted = false
    _rejecting = false
    _reset_pose_clock()
    if peer != null:
        if multiplayer.multiplayer_peer == peer:
            multiplayer.multiplayer_peer = null
        peer.close()
    if has_remote:
        remote_left.emit(id)


func _reset_pose_clock() -> void:
    _send_sequence = 0
    _receive_sequence = 0
    _last_send_us = -SEND_INTERVAL_US
    _last_receive_us = -RECEIVE_INTERVAL_US


func _fail(message: String) -> void:
    _reset()
    session_failed.emit(message)


func _on_peer_connected(id: int) -> void:
    if _role != Role.HOST or _peer == null:
        return
    var endpoint := _peer.get_peer(id)
    if _guest_id != 0 or endpoint == null or not _remote_ipv4_allowed(endpoint.get_remote_address()):
        _peer.disconnect_peer(id)
        return
    _guest_id = id
    _deadline.start(HELLO_TIMEOUT)


func _on_peer_disconnected(id: int) -> void:
    if _role != Role.HOST or id != _guest_id:
        return
    var was_accepted := _accepted
    _deadline.stop()
    _guest_id = 0
    _accepted = false
    _rejecting = false
    _reset_pose_clock()
    if was_accepted:
        remote_left.emit(id)
        if _role == Role.HOST:
            session_status.emit("Visitante saiu. Aguardando outra pessoa na LAN.")


func _on_connected_to_server() -> void:
    if _role == Role.GUEST:
        _rpc_hello.rpc_id(HOST_ID, PROTOCOL)


func _on_connection_failed() -> void:
    if _role == Role.GUEST:
        _fail("Não foi possível conectar ao anfitrião LAN.")


func _on_server_disconnected() -> void:
    if _role == Role.GUEST:
        _fail("O anfitrião LAN desconectou.")


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_hello(protocol: int) -> void:
    var id := multiplayer.get_remote_sender_id()
    if _role != Role.HOST or id == 0 or id != _guest_id or _accepted or _rejecting:
        return
    if protocol != PROTOCOL:
        _reject_guest(id, "Versão de protocolo LAN incompatível.")
        return
    _accepted = true
    _deadline.stop()
    _rpc_offer.rpc_id(id, PROTOCOL, _seed)
    session_status.emit("Visitante conectado à sessão LAN.")


func _reject_guest(id: int, message: String) -> void:
    if _rejecting:
        return
    _rejecting = true
    _rpc_rejected.rpc_id(id, message)
    # Leave time for the reliable reason to reach the client, then free the
    # one guest slot. The host session itself remains available.
    _deadline.start(0.35)


func _on_deadline() -> void:
    if _accepted:
        return
    if _role == Role.GUEST:
        _fail("A sessão LAN não respondeu a tempo.")
    elif _role == Role.HOST and _peer != null and _guest_id != 0:
        if _rejecting:
            var id := _guest_id
            _peer.disconnect_peer(id, true)
            _on_peer_disconnected(id)
        else:
            _reject_guest(_guest_id, "O visitante não concluiu o protocolo LAN.")


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_offer(protocol: int, seed: int) -> void:
    if _role != Role.GUEST or _accepted or multiplayer.get_remote_sender_id() != HOST_ID:
        return
    if protocol != PROTOCOL or not _valid_seed(seed):
        _fail("A oferta do anfitrião LAN é incompatível.")
        return
    _accepted = true
    _deadline.stop()
    session_status.emit("Conectado à sessão LAN.")
    if _role == Role.GUEST and _accepted:
        world_offered.emit(seed)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_rejected(message: String) -> void:
    if _role == Role.GUEST and not _accepted and multiplayer.get_remote_sender_id() == HOST_ID:
        _fail(message.left(160))


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_guest_pose(sequence: int, position: Vector3, yaw: float) -> void:
    var id := multiplayer.get_remote_sender_id()
    if _role == Role.HOST and _accepted and id != 0 and id == _guest_id:
        _apply_remote_pose(id, sequence, position, yaw)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _rpc_host_pose(sequence: int, position: Vector3, yaw: float) -> void:
    if _role == Role.GUEST and _accepted and multiplayer.get_remote_sender_id() == HOST_ID:
        _apply_remote_pose(HOST_ID, sequence, position, yaw)


func _apply_remote_pose(id: int, sequence: int, position: Vector3, yaw: float) -> void:
    if sequence <= _receive_sequence or sequence > MAX_SEQUENCE or not _valid_pose(position, yaw):
        return
    var now := Time.get_ticks_usec()
    if now - _last_receive_us < RECEIVE_INTERVAL_US:
        return
    _receive_sequence = sequence
    _last_receive_us = now
    remote_pose.emit(id, position, yaw)


static func _valid_pose(position: Vector3, yaw: float) -> bool:
    return position.is_finite() and is_finite(yaw) and absf(yaw) <= PI + 0.001 \
        and absf(position.x) <= WORLD_LIMIT and absf(position.z) <= WORLD_LIMIT \
        and position.y >= -8.0 and position.y <= 256.0


static func _valid_port(port: int) -> bool:
    return port >= 1024 and port <= 65535


static func _valid_seed(seed: int) -> bool:
    return seed >= -MAX_EXACT_SEED and seed <= MAX_EXACT_SEED


static func _default_bind() -> String:
    var choices := PackedStringArray()
    for address: String in IP.get_local_addresses():
        if not address.begins_with("127.") and _private_ipv4(address):
            choices.append(address)
    choices.sort()
    return "127.0.0.1" if choices.is_empty() else choices[0]


static func _remote_ipv4_allowed(address: String) -> bool:
    return _private_ipv4(address.trim_prefix("::ffff:"))


static func _private_ipv4(address: String) -> bool:
    if address.length() < 7 or address.length() > 15:
        return false
    var parts := address.split(".")
    if parts.size() != 4:
        return false
    for part: String in parts:
        if part.is_empty() or part.length() > 3 or not part.is_valid_int():
            return false
        var octet := part.to_int()
        if octet < 0 or octet > 255 or str(octet) != part:
            return false
    var first := parts[0].to_int()
    var second := parts[1].to_int()
    return first == 127 or first == 10 or (first == 172 and second >= 16 and second <= 31) \
        or (first == 192 and second == 168)
