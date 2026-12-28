extends Node
## Transporte LAN/Radmin. Semente, presença, poses e deltas de terreno limitados.
## Inventários, entidades, chunks e arquivos de save não passam pela rede.
signal world_offered(seed: int)
signal transfer_preview(seed: int)
signal session_status(message: String)
signal session_failed(message: String)
signal remote_pose(peer_id: int, position: Vector3, yaw: float)
signal remote_left(peer_id: int)
signal terrain_requested(peer_id: int, cell: Vector3i, id: int)
signal terrain_edited(cell: Vector3i, id: int)
signal lan_player_updated(profile: Dictionary)
signal private_message_received(from_id: int, text: String)
signal private_message_refused
signal team_message_received(from_id: int, team_id: String, text: String)
signal team_message_refused
signal team_operator_changed(enabled: bool)
signal team_operator_result(error: int)
signal lan_player_departing(peer_id: int, key: String, position: Vector3, yaw: float)

enum Role { IDLE, HOST, GUEST }

const Ids = preload("res://scripts/core/ids.gd")
const Messages = preload("res://scripts/network/lan_message_codec.gd")
const LanTLS = preload("res://scripts/network/lan_tls.gd")
const PROTOCOL := 3
const HOST_ID := 1
const TerrainEnvelope = preload("res://scripts/core/terrain_snapshot_envelope.gd")
const TerrainFragments = preload("res://scripts/core/terrain_snapshot_fragments.gd")
const PublishedImage = preload("res://scripts/core/solo_snapshot_image.gd")
const PUBLISH_SUBPROTOCOL := "cuboterra-lan-terrain-v1"
const PUBLISH_TIMEOUT_MS := 90000
const PUBLISH_CHUNK_SHIFT := 4 # 16 blocks on each horizontal axis.
const TRANSFER_SUBPROTOCOL := "cuboterra-lan-transfer-v1"
const TRANSFER_FRAME_MAGIC := 0x534e5254
const TRANSFER_PREVIEW := 1
const TRANSFER_COMMIT := 2
const MIN_PLAYERS := 2
const DEFAULT_PLAYERS := 7
const MAX_PLAYERS := 24
const MAX_GUESTS := MAX_PLAYERS - 1
const MAX_SESSION_TEAMS := 12
const HELLO_TIMEOUT := 6.0
const SEND_INTERVAL_US := 100_000
const RECEIVE_INTERVAL_US := 40_000
const TERRAIN_REQUEST_INTERVAL_US := 250_000
const PEER_POSITION_TTL_US := 1_000_000
const MAX_TERRAIN_EDITS := 2048
const WORLD_HEIGHT := 128
const MAX_LAN_PROFILES := 128
const MAX_LAN_INVITES := 64
const MAX_ADDRESS_BANS := 64
const DEFAULT_LAN_PLANKS := 64
const MAX_LAN_PLANKS := MAX_TERRAIN_EDITS + DEFAULT_LAN_PLANKS
const HOST_PROFILE_KEY := "host"
const IDENTITY_PATH := "user://lan_identity.key"
const MAX_SEQUENCE := 2_147_483_647
const WORLD_LIMIT := 1_048_576.0
# JSON armazena a semente como número; preserve apenas inteiros exatos.
const MAX_EXACT_SEED := 9_007_199_254_740_991

var _role := Role.IDLE
var _peer: MultiplayerPeer
var _seed := 0
var _player_limit := DEFAULT_PLAYERS
var _radmin_host := false
var _accepted := false
var _members := {}         # id remoto validado -> geração da presença
var _pending := {}         # id de visitante ainda não aceito -> Timer
var _rejecting := {}
var _next_epoch := 1
var _guest_deadline: Timer
var _old_relay := true
var _send_sequence := 0
var _last_send_us := -SEND_INTERVAL_US
var _receive_sequence := {}
var _last_receive_us := {}
var _peer_positions: Dictionary[int, Vector3] = {}
var _peer_yaws: Dictionary[int, float] = {}
var _last_terrain_request_us: Dictionary[int, int] = {}
var _build_enabled := false
var _terrain_edits: Dictionary[Vector3i, int] = {}
var _guest_identity := ""
var _allow_staged_next_host := false
var _staged_admission := false
var _staged_ready := false
var _staged_committing := false
# A pending socket already holds one bounded pending slot; the reservation is not a member.
var _staged_reservations: Dictionary[int, Dictionary] = {}
var _published_image: PublishedImage
var _publish_bytes := PackedByteArray()
var _publish_peer := 0
var _publish_deadline_ms := 0
var _publish_verdict := {}
var _publish_sender: TerrainFragments.Sender
var _publish_receiver: TerrainFragments.Receiver
var _public_certificate := ""
var _invite_bindings: Dictionary[String, String] = {}
var _guest_secret := ""
var _guest_player: Dictionary = {}
var _player_profiles: Dictionary[String, Dictionary] = {}
var _profile_keys: Dictionary[int, String] = {}
var _profile_members: Dictionary[String, int] = {}
const Moderation = preload("res://scripts/network/lan_moderation_records.gd")
var _moderation: Dictionary = Moderation.empty()
# Host-only, explicitly entered IPv4 rules for this running room. Not sent or saved.
var _address_bans: Dictionary[String, bool] = {}
var _departing: Dictionary[int, bool] = {}
var _resetting := false
const IdlePolicy = preload("res://scripts/network/lan_idle_policy.gd")
var _idle_policy: IdlePolicy
var _last_message_us: Dictionary[int, int] = {}
var _last_delivery_us: Dictionary[int, int] = {}
# Estado de roteamento do anfitrião: não é replicado nem vai ao save.
var _session_teams: Dictionary[String, bool] = {}
var _team_members: Dictionary[int, Dictionary] = {}
var _team_operators: Dictionary[int, Vector2i] = {} # (connection epoch, grant generation)
var _operator_grant := 0
var _next_operator_grant := 1
var _last_operator_us: Dictionary[int, int] = {}


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _guest_deadline = _new_timer()
    _guest_deadline.timeout.connect(_on_guest_deadline)
    _attach_multiplayer_signals(multiplayer)


func _attach_multiplayer_signals(api: MultiplayerAPI) -> void:
    api.peer_connected.connect(_on_peer_connected)
    api.peer_disconnected.connect(_on_peer_disconnected)
    api.connected_to_server.connect(_on_connected_to_server)
    api.connection_failed.connect(_on_connection_failed)
    api.server_disconnected.connect(_on_server_disconnected)
    if api is SceneMultiplayer:
        (api as SceneMultiplayer).peer_packet.connect(_on_message_packet)


func _detach_multiplayer_signals(api: MultiplayerAPI) -> void:
    api.peer_connected.disconnect(_on_peer_connected)
    api.peer_disconnected.disconnect(_on_peer_disconnected)
    api.connected_to_server.disconnect(_on_connected_to_server)
    api.connection_failed.disconnect(_on_connection_failed)
    api.server_disconnected.disconnect(_on_server_disconnected)
    if api is SceneMultiplayer:
        (api as SceneMultiplayer).peer_packet.disconnect(_on_message_packet)


func _new_timer() -> Timer:
    var timer := Timer.new()
    timer.one_shot = true
    timer.ignore_time_scale = true
    add_child(timer)
    return timer


## Opt in on the next secure host start; legacy/ordinary client negotiation is unchanged.
func enable_transfer_admission_for_next_host() -> bool:
    if not is_inside_tree() or not _transport_available() or multiplayer.get_remote_sender_id() != 0:
        return false
    _allow_staged_next_host = true
    return true


## Só aceita IPv4 literal. Radmin exige um endereço 26.x local explícito.
## Sem DNS, descoberta, interface curinga, UPnP ou serviço de Internet.
func host(seed: int, port: int, bind_address: String = "", player_limit: int = DEFAULT_PLAYERS,
        build_enabled: bool = false, initial_edits: PackedInt32Array = PackedInt32Array(),
        initial_profiles: Dictionary = {}, initial_moderation: Dictionary = {},
        published_baseline: PackedByteArray = PackedByteArray()) -> Error:
    if not _transport_available():
        return ERR_ALREADY_IN_USE
    var allow_staged := _allow_staged_next_host
    _allow_staged_next_host = false
    if not _valid_port(port) or not _valid_seed(seed) or player_limit < MIN_PLAYERS or player_limit > MAX_PLAYERS:
        return ERR_INVALID_PARAMETER
    var published: PublishedImage
    if not published_baseline.is_empty():
        if not build_enabled:
            return ERR_INVALID_PARAMETER
        published = _unpack_published(published_baseline)
        if published == null or published.seed() != seed:
            return ERR_INVALID_DATA
    var initial_terrain := _decode_terrain(initial_edits, build_enabled)
    if initial_terrain.size() * 4 != initial_edits.size():
        return ERR_INVALID_DATA
    var players := _decode_profiles(initial_profiles, build_enabled)
    if players.size() != initial_profiles.size():
        return ERR_INVALID_DATA
    var restored: Variant = Moderation.empty() if initial_moderation.is_empty() else Moderation.normalize(initial_moderation)
    if restored == null or (not build_enabled and (not restored["records"].is_empty() or restored.has("allow"))):
        return ERR_INVALID_DATA
    var address := bind_address.strip_edges()
    if address.is_empty():
        address = _default_bind()
    var use_radmin := _radmin_ipv4(address)
    if use_radmin:
        if _local_radmin(address).is_empty():
            session_status.emit("Selecione um IP 26.x que esteja ativo neste computador.")
            return ERR_UNAVAILABLE
    elif not _private_ipv4(address):
        return ERR_INVALID_PARAMETER
    elif not address.begins_with("127.") and not IP.get_local_addresses().has(address):
        session_status.emit("Selecione um IP privado que esteja ativo neste computador.")
        return ERR_UNAVAILABLE
    var next: MultiplayerPeer
    var error: Error
    var invitation: Dictionary = {}
    if build_enabled:
        invitation = LanTLS.issue()
        var tls: TLSOptions = invitation.get("tls")
        if tls == null or String(invitation.get("public_pem", "")).is_empty():
            return ERR_CANT_CREATE
        var socket := _new_websocket(allow_staged, false, published != null)
        error = socket.create_server(port, address, tls)
        next = socket
    else:
        # Compatibilidade só com o ensaio antigo no próprio computador.
        if not address.begins_with("127."):
            return ERR_UNAVAILABLE
        var local := ENetMultiplayerPeer.new()
        local.set_bind_ip(address)
        error = local.create_server(port, player_limit - 1, 2)
        next = local
    if error != OK:
        return error
    _seed = seed
    _player_limit = player_limit
    _radmin_host = use_radmin
    _build_enabled = build_enabled
    _terrain_edits = initial_terrain
    _player_profiles = players
    _moderation = restored
    _public_certificate = invitation.get("public_pem", "")
    _published_image = published
    _publish_bytes = published_baseline.duplicate()
    _setup(next, Role.HOST)
    var room := "Radmin" if use_radmin else "LAN"
    session_status.emit(tr("Hospedando %s em %s:%d. Até %d visitantes.") % [room, address, port, player_limit - 1])
    return OK


func join(address: String, port: int, invite: String = "") -> Error:
    return _join(address, port, invite, "")


## Internal: only an isolated, explicitly consented admission can supply the
## existing destination identity. Never use this to fall back to global identity.
func join_staged(address: String, port: int, invite: String, destination_identity: String) -> Error:
    if not is_inside_tree() or multiplayer == get_tree().get_multiplayer():
        return ERR_UNAUTHORIZED
    if invite.is_empty() or not _is_hex_identity(destination_identity):
        return ERR_INVALID_PARAMETER
    return _join(address, port, invite, destination_identity)


func _join(address: String, port: int, invite: String, destination_identity: String) -> Error:
    if not _transport_available():
        return ERR_ALREADY_IN_USE
    address = address.strip_edges()
    if not _valid_port(port):
        return ERR_INVALID_PARAMETER
    var use_radmin := _radmin_ipv4(address)
    if not use_radmin and not _private_ipv4(address):
        return ERR_INVALID_PARAMETER
    if use_radmin and _local_radmin().is_empty():
        session_status.emit("Este computador não detectou um IPv4 26.x do Radmin. Confira o IP local no Radmin VPN e tente novamente.")
        return ERR_UNAVAILABLE
    var next: MultiplayerPeer
    var error: Error
    var identity := ""
    var secret := ""
    if not invite.is_empty():
        var opened := LanTLS.open_invite(invite)
        var tls: TLSOptions = opened.get("tls")
        secret = opened.get("secret", "")
        if tls == null or not _is_hex_identity(secret):
            session_status.emit("Convite LAN inválido.")
            return ERR_INVALID_DATA
        identity = _load_or_create_identity() if destination_identity.is_empty() else destination_identity
        if identity.is_empty():
            session_status.emit("Não foi possível abrir a identidade local de visitante.")
            return ERR_CANT_OPEN
        var socket := _new_websocket(false, destination_identity.is_empty())
        if not destination_identity.is_empty():
            socket.supported_protocols = PackedStringArray([TRANSFER_SUBPROTOCOL])
        error = socket.create_client("wss://%s:%d" % [address, port], tls)
        next = socket
    elif address.begins_with("127."):
        var local := ENetMultiplayerPeer.new()
        error = local.create_client(address, port, 2)
        next = local
    else:
        session_status.emit("Use o convite do anfitrião para entrar pela rede.")
        return ERR_CANT_OPEN
    if error != OK:
        return error
    _guest_identity = identity
    _staged_admission = not destination_identity.is_empty()
    _guest_secret = secret
    _setup(next, Role.GUEST)
    _guest_deadline.start(HELLO_TIMEOUT)
    if next is WebSocketMultiplayerPeer:
        session_status.emit("Conectando ao anfitrião com o convite seguro…")
    else:
        session_status.emit("Conectando ao teste local…")
    return OK


static func _new_websocket(allow_staged: bool = false, propose_publish: bool = false,
        require_publish: bool = false) -> WebSocketMultiplayerPeer:
    var socket := WebSocketMultiplayerPeer.new()
    var protocols := PackedStringArray([Messages.OPERATOR_SUBPROTOCOL, Messages.TEAM_SUBPROTOCOL, Messages.SUBPROTOCOL, "cuboterra-lan-v3"])
    if require_publish:
        protocols = PackedStringArray([PUBLISH_SUBPROTOCOL])
    else:
        if allow_staged:
            protocols.append(TRANSFER_SUBPROTOCOL)
        if propose_publish:
            protocols.insert(0, PUBLISH_SUBPROTOCOL)
    socket.supported_protocols = protocols
    return socket


func close() -> void:
    _reset()


func lan_build_enabled() -> bool:
    return _build_enabled and (_role == Role.HOST or (_role == Role.GUEST and _accepted))


func lan_invite() -> String:
    if _role != Role.HOST or not _build_enabled or _invite_bindings.size() >= MAX_LAN_INVITES:
        return ""
    var minted := LanTLS.mint_invite(_public_certificate)
    var secret: String = minted.get("secret", "")
    if not _is_hex_identity(secret):
        return ""
    var digest := secret.sha256_text()
    if _invite_bindings.has(digest):
        return ""
    _invite_bindings[digest] = ""
    return minted.get("invite", "")


## Only the accepting host or an admitted guest can access the RAM baseline.
func published_terrain_image() -> PublishedImage:
    return _published_image if lan_build_enabled() and not _resetting else null


## Cópia em grupos x, y, z, id das tábuas já confirmadas pelo anfitrião.
## AIR remove uma tábua em jogo e não ocupa espaço na oferta inicial.
func terrain_snapshot() -> PackedInt32Array:
    var flat := PackedInt32Array()
    flat.resize(_terrain_edits.size() * 4)
    var index := 0
    for cell: Vector3i in _terrain_edits:
        flat[index] = cell.x
        flat[index + 1] = cell.y
        flat[index + 2] = cell.z
        flat[index + 3] = _terrain_edits[cell]
        index += 4
    return flat


func request_terrain_edit(cell: Vector3i, id: int) -> bool:
    if _role != Role.GUEST or not lan_build_enabled() or not _valid_terrain_edit(cell, id):
        return false
    return rpc_id(HOST_ID, &"_rpc_request_terrain_edit", cell, id) == OK


## A camada de mundo deve verificar este limite antes de persistir, e chamar
## commit apenas depois que a persistência tiver sucesso, sem ceder controle.
func can_commit_terrain_edit(cell: Vector3i, id: int) -> bool:
    return _role == Role.HOST and lan_build_enabled() and _can_apply_terrain_edit(cell, id)


func commit_terrain_edit(cell: Vector3i, id: int) -> bool:
    if not can_commit_terrain_edit(cell, id):
        return false
    _apply_terrain_edit(cell, id)
    for destination: int in _members:
        _rpc_terrain_edited.rpc_id(destination, cell, id)
    terrain_edited.emit(cell, id)
    return true


## Última pose recente aceita pelo transporte; não é física autoritativa.
func peer_position(peer_id: int) -> Vector3:
    if not _members.has(peer_id) or not _peer_positions.has(peer_id) \
            or Time.get_ticks_usec() - int(_last_receive_us[peer_id]) > PEER_POSITION_TTL_US:
        return Vector3.INF
    return _peer_positions[peer_id]


func peer_yaw(peer_id: int) -> float:
    return _peer_yaws.get(peer_id, NAN) if peer_position(peer_id).is_finite() else NAN


## No anfitrião, apenas visitantes atualmente na sessão.
func active_peer_ids() -> PackedInt32Array:
    var ids := PackedInt32Array()
    if _role == Role.HOST:
        for id: int in _members:
            if not _departing.has(id):
                ids.append(id)
    return ids


func _selected_message_protocol(id: int) -> String:
    if not _build_enabled or _resetting or not (_peer is WebSocketMultiplayerPeer) \
            or not (multiplayer is SceneMultiplayer) or multiplayer.multiplayer_peer != _peer:
        return ""
    if not multiplayer.get_peers().has(id):
        return ""
    var socket := (_peer as WebSocketMultiplayerPeer).get_peer(id)
    if socket == null or socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
        return ""
    return socket.get_selected_protocol()


func _message_connection(id: int) -> bool:
    var protocol := _selected_message_protocol(id)
    return protocol in [Messages.SUBPROTOCOL, Messages.TEAM_SUBPROTOCOL, Messages.OPERATOR_SUBPROTOCOL, TRANSFER_SUBPROTOCOL, PUBLISH_SUBPROTOCOL]


func _team_connection(id: int) -> bool:
    return _selected_message_protocol(id) in [Messages.TEAM_SUBPROTOCOL, Messages.OPERATOR_SUBPROTOCOL, TRANSFER_SUBPROTOCOL, PUBLISH_SUBPROTOCOL]


func _operator_connection(id: int) -> bool:
    return _selected_message_protocol(id) in [Messages.OPERATOR_SUBPROTOCOL, TRANSFER_SUBPROTOCOL, PUBLISH_SUBPROTOCOL]


func local_messages_allowed() -> bool:
    if multiplayer.get_remote_sender_id() != 0:
        return false
    return (_role == Role.HOST and _build_enabled and _peer is WebSocketMultiplayerPeer and local_admin_allowed()) \
        or (_role == Role.GUEST and _accepted and _message_connection(HOST_ID))


func message_peer_ids() -> PackedInt32Array:
    var ids := PackedInt32Array()
    if not local_messages_allowed():
        return ids
    if _role == Role.GUEST:
        ids.append(HOST_ID)
    for id: int in _members:
        if id > HOST_ID and not _departing.has(id):
            ids.append(id)
    return ids


func _message_epoch(id: int) -> int:
    if id == HOST_ID:
        return HOST_ID
    return int(_members.get(id, 0)) if not _departing.has(id) else 0


func _allow_message_rate(timestamps: Dictionary[int, int], id: int, interval: int) -> bool:
    var now := Time.get_ticks_usec()
    if now - int(timestamps.get(id, -interval)) < interval:
        return false
    timestamps[id] = now
    return true


func _message_packet_to(id: int, data: PackedByteArray) -> Error:
    if id <= 0 or not _message_connection(id):
        return ERR_DOES_NOT_EXIST
    return (multiplayer as SceneMultiplayer).send_bytes(data, id, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0)


func send_private_message(to_id: int, message: String) -> Error:
    if not local_messages_allowed():
        return ERR_UNAUTHORIZED
    if not Messages.valid_text(message):
        return ERR_INVALID_PARAMETER
    var local := multiplayer.get_unique_id()
    var epoch := _message_epoch(to_id)
    if to_id <= 0 or to_id > Messages.MAX_PEER or to_id == local or epoch == 0:
        return ERR_DOES_NOT_EXIST
    if not _allow_message_rate(_last_message_us, local, Messages.MESSAGE_INTERVAL_US):
        return ERR_BUSY
    if _role == Role.HOST:
        return _route_message(HOST_ID, to_id, epoch, message)
    return _message_packet_to(HOST_ID, Messages.envelope(Messages.REQUEST, to_id, epoch, message))


func _route_message(from_id: int, to_id: int, epoch: int, text: String) -> Error:
    var source_epoch := _message_epoch(from_id)
    if source_epoch == 0 or to_id == from_id or epoch == 0 or _message_epoch(to_id) != epoch:
        return ERR_DOES_NOT_EXIST
    if to_id != HOST_ID and not _message_connection(to_id):
        return ERR_DOES_NOT_EXIST
    if not _allow_message_rate(_last_delivery_us, to_id, Messages.DELIVERY_INTERVAL_US):
        return ERR_BUSY
    if to_id == HOST_ID:
        private_message_received.emit(from_id, text)
        return OK
    return _message_packet_to(to_id, Messages.envelope(Messages.DELIVERY, from_id, source_epoch, text))


func local_team_chat_allowed() -> bool:
    if multiplayer.get_remote_sender_id() != 0:
        return false
    if _role == Role.HOST:
        return local_messages_allowed()
    return _role == Role.GUEST and _accepted and _team_connection(HOST_ID)


## Só o anfitrião pode consultar ou administrar equipes da sessão.
func team_catalog() -> PackedStringArray:
    if not local_admin_allowed() or not local_team_chat_allowed():
        return PackedStringArray()
    var ids := PackedStringArray(_session_teams.keys())
    ids.sort()
    return ids


func team_peer_ids() -> PackedInt32Array:
    if not local_admin_allowed() or not local_team_chat_allowed():
        return PackedInt32Array()
    var peers := PackedInt32Array([HOST_ID])
    for id: int in active_peer_ids():
        if _is_team_peer(id):
            peers.append(id)
    peers.sort()
    return peers


func _is_team_peer(id: int) -> bool:
    return id == HOST_ID or (_message_epoch(id) > 0 and not peer_profile_key(id).is_empty() \
        and _team_connection(id))


func team_admin(action: String, team_id: String, peer_id: int) -> Error:
    if not local_admin_allowed() or not local_team_chat_allowed():
        return ERR_UNAUTHORIZED
    if action != "leave" and not Messages.valid_team_id(team_id):
        return ERR_INVALID_PARAMETER
    match action:
        "add":
            if _session_teams.has(team_id):
                return ERR_ALREADY_EXISTS
            if _session_teams.size() >= MAX_SESSION_TEAMS:
                return ERR_OUT_OF_MEMORY
            _session_teams[team_id] = true
        "remove":
            if not _session_teams.erase(team_id):
                return ERR_DOES_NOT_EXIST
            for id: int in _team_members.keys():
                if _team_members[id]["team"] == team_id:
                    _team_members.erase(id)
        "join":
            if not _session_teams.has(team_id) or not _is_team_peer(peer_id):
                return ERR_DOES_NOT_EXIST
            _team_members[peer_id] = {"team": team_id, "epoch": _message_epoch(peer_id)}
        "leave":
            if not _is_team_peer(peer_id) or not _team_members.erase(peer_id):
                return ERR_DOES_NOT_EXIST
        _:
            return ERR_INVALID_PARAMETER
    return OK


## OP is authority over two exact team membership operations, never general commands.
func local_team_operator() -> bool:
    return _role == Role.GUEST and _operator_grant > 0 and local_team_chat_allowed() and _operator_connection(HOST_ID)


func _operator_eligible(id: int) -> bool:
    return id > HOST_ID and _is_team_peer(id) and _operator_connection(id)


func _operator_active(id: int) -> bool:
    return _operator_eligible(id) and _team_operators.get(id, Vector2i.ZERO).x == _message_epoch(id)


func team_operator_peer_ids() -> PackedInt32Array:
    var ids := PackedInt32Array()
    if local_admin_allowed() and local_team_chat_allowed():
        for id: int in active_peer_ids():
            if _operator_eligible(id):
                ids.append(id)
        ids.sort()
    return ids


func set_team_operator(peer_id: int, enabled: bool) -> Error:
    if not local_admin_allowed() or not local_team_chat_allowed():
        return ERR_UNAUTHORIZED
    if not _operator_eligible(peer_id):
        return ERR_DOES_NOT_EXIST
    if enabled and _operator_active(peer_id):
        return ERR_ALREADY_EXISTS
    if not enabled:
        if not _team_operators.erase(peer_id):
            return ERR_DOES_NOT_EXIST
        # Revocation is authoritative even if the guest disconnects before notice.
        _message_packet_to(peer_id, Messages.envelope(Messages.OPERATOR_STATE, 0, 0, ""))
        return OK
    if _next_operator_grant > Messages.MAX_PEER:
        return ERR_UNAVAILABLE
    var grant := _next_operator_grant
    var status := _message_packet_to(peer_id, Messages.envelope(Messages.OPERATOR_STATE, grant, 0, ""))
    if status == OK:
        _team_operators[peer_id] = Vector2i(_message_epoch(peer_id), grant)
        _next_operator_grant += 1
    return status


func request_operator_team(action: String, team_id: String, peer_id: int) -> Error:
    if not local_team_operator():
        return ERR_UNAUTHORIZED
    if peer_id <= HOST_ID or peer_id > Messages.MAX_PEER or peer_id == multiplayer.get_unique_id():
        return ERR_INVALID_PARAMETER
    var epoch := _message_epoch(peer_id)
    if epoch <= 0:
        return ERR_DOES_NOT_EXIST
    var kind := Messages.OPERATOR_LEAVE
    if action == "join" and Messages.valid_team_id(team_id):
        kind = Messages.OPERATOR_JOIN
    elif action != "leave" or not team_id.is_empty():
        return ERR_INVALID_PARAMETER
    if not _allow_message_rate(_last_operator_us, multiplayer.get_unique_id(), Messages.MESSAGE_INTERVAL_US):
        return ERR_BUSY
    var data := Messages.envelope(kind, peer_id, epoch, "")
    data.resize(Messages.HEADER + 4)
    data.encode_u32(Messages.HEADER, _operator_grant)
    data.append_array(team_id.to_ascii_buffer())
    return _message_packet_to(HOST_ID, data)


func _apply_operator_membership(source: int, grant: int, target: int, epoch: int, join: bool, team_id: String) -> Error:
    if not _operator_active(source) or _team_operators[source].y != grant \
            or target == source or target <= HOST_ID or _operator_active(target):
        return ERR_UNAUTHORIZED
    if not _operator_eligible(target) or _message_epoch(target) != epoch:
        return ERR_DOES_NOT_EXIST
    if join:
        if not _session_teams.has(team_id):
            return ERR_DOES_NOT_EXIST
        _team_members[target] = {"team": team_id, "epoch": epoch}
    elif not _team_members.erase(target):
        return ERR_DOES_NOT_EXIST
    return OK


func _on_operator_packet(peer_id: int, data: PackedByteArray) -> void:
    if not _operator_connection(peer_id):
        return
    var kind := data[4]
    var id := data.decode_u32(5)
    var epoch := data.decode_u32(9)
    if _role == Role.HOST:
        if kind not in [Messages.OPERATOR_JOIN, Messages.OPERATOR_LEAVE] or not _operator_eligible(peer_id) \
                or not _allow_message_rate(_last_operator_us, peer_id, Messages.MESSAGE_INTERVAL_US):
            return
        if id > Messages.MAX_PEER or epoch <= 0 or epoch > Messages.MAX_PEER or data.size() < Messages.HEADER + 4:
            return
        var grant := data.decode_u32(Messages.HEADER)
        var joined := kind == Messages.OPERATOR_JOIN
        var body := data.slice(Messages.HEADER + 4)
        if (joined and (body.is_empty() or body.size() > Messages.TEAM_ID_MAX)) or (not joined and not body.is_empty()):
            return
        var team_id := ""
        if joined:
            team_id = body.get_string_from_ascii()
            if not Messages.valid_team_id(team_id) or team_id.to_ascii_buffer() != body:
                return
        var status := _apply_operator_membership(peer_id, grant, id, epoch, joined, team_id)
        _message_packet_to(peer_id, Messages.envelope(Messages.OPERATOR_RESULT, status, 0, ""))
    elif _role == Role.GUEST and _accepted and peer_id == HOST_ID and data.size() == Messages.HEADER and epoch == 0:
        if kind == Messages.OPERATOR_STATE and id <= Messages.MAX_PEER:
            var changed := (id > 0) != (_operator_grant > 0)
            _operator_grant = id
            if changed:
                team_operator_changed.emit(id > 0)
        elif kind == Messages.OPERATOR_RESULT and id in [OK, ERR_UNAUTHORIZED, ERR_DOES_NOT_EXIST]:
            team_operator_result.emit(id)


func _active_team(peer_id: int) -> String:
    if not _is_team_peer(peer_id) or not _team_members.has(peer_id):
        return ""
    var membership := _team_members[peer_id]
    if int(membership["epoch"]) != _message_epoch(peer_id):
        return ""
    var team_id: String = membership["team"]
    return team_id if _session_teams.has(team_id) else ""


func send_team_message(text: String) -> Error:
    if not local_team_chat_allowed():
        return ERR_UNAUTHORIZED
    if not Messages.valid_text(text):
        return ERR_INVALID_PARAMETER
    var local := multiplayer.get_unique_id()
    if not _allow_message_rate(_last_message_us, local, Messages.MESSAGE_INTERVAL_US):
        return ERR_BUSY
    if _role == Role.HOST:
        return _route_team_message(HOST_ID, text)
    return _message_packet_to(HOST_ID, Messages.envelope(Messages.TEAM_REQUEST, 0, 0, text))


func _route_team_message(source: int, text: String) -> Error:
    var team_id := _active_team(source)
    if team_id.is_empty():
        return ERR_DOES_NOT_EXIST
    var now := Time.get_ticks_usec()
    var recipients := PackedInt32Array()
    for id: int in _team_members:
        if _active_team(id) != team_id:
            continue
        if now - int(_last_delivery_us.get(id, -Messages.DELIVERY_INTERVAL_US)) < Messages.DELIVERY_INTERVAL_US:
            return ERR_BUSY
        recipients.append(id)
    # Não use relay ou destinos de broadcast: só sessões admitidas da
    # mesma equipe recebem estes bytes, incluindo a confirmação ao autor.
    for id: int in recipients:
        _last_delivery_us[id] = now
        if id != HOST_ID:
            var epoch := 0 if id == source else _message_epoch(source)
            _message_packet_to(id, Messages.team_envelope(source, epoch, team_id, text))
    # Emita a confirmação do anfitrião depois das entregas; a UI pode
    # interromper a rede sincronicamente a partir do sinal.
    if recipients.has(HOST_ID):
        team_message_received.emit(source, team_id, text)
    return OK


func _on_team_packet(peer_id: int, data: PackedByteArray) -> void:
    if not _team_connection(peer_id):
        return
    var kind := data[4]
    if _role == Role.HOST:
        if kind != Messages.TEAM_REQUEST or peer_id <= HOST_ID or _message_epoch(peer_id) == 0 \
                or data.decode_u32(5) != 0 or data.decode_u32(9) != 0:
            return
        if not _allow_message_rate(_last_message_us, peer_id, Messages.MESSAGE_INTERVAL_US):
            return
        var text := Messages.message_text(data)
        if text.is_empty() or _route_team_message(peer_id, text) != OK:
            _message_packet_to(peer_id, Messages.envelope(Messages.TEAM_REFUSED, 0, 0, ""))
    elif _role == Role.GUEST and _accepted and peer_id == HOST_ID:
        if kind == Messages.TEAM_REFUSED and data.size() == Messages.HEADER \
                and data.decode_u32(5) == 0 and data.decode_u32(9) == 0:
            team_message_refused.emit()
        elif kind == Messages.TEAM_DELIVERY:
            var source := data.decode_u32(5)
            var epoch := data.decode_u32(9)
            if source <= 0 or source > Messages.MAX_PEER:
                return
            if source == multiplayer.get_unique_id():
                if epoch != 0:
                    return
            elif epoch <= 0 or _message_epoch(source) != epoch:
                return
            var delivery := Messages.team_delivery(data)
            if not delivery.is_empty():
                team_message_received.emit(source, delivery["team"], delivery["text"])


func _on_message_packet(peer_id: int, data: PackedByteArray) -> void:
    if data.size() >= 5 and data.decode_u32(0) == TerrainFragments.MAGIC:
        _handle_publish_frame(peer_id, data)
        return
    if data.size() >= 5 and data.decode_u32(0) == TRANSFER_FRAME_MAGIC:
        _handle_transfer_packet(peer_id, data)
        return
    if not (Messages.has_header(data) or Messages.has_team_delivery_header(data)) or not _message_connection(peer_id):
        return
    var kind := data[4]
    if kind >= Messages.OPERATOR_STATE and kind <= Messages.OPERATOR_RESULT:
        _on_operator_packet(peer_id, data)
        return
    if kind in [Messages.TEAM_REQUEST, Messages.TEAM_DELIVERY, Messages.TEAM_REFUSED]:
        _on_team_packet(peer_id, data)
        return
    if _role == Role.HOST:
        if kind != Messages.REQUEST or peer_id <= HOST_ID or _message_epoch(peer_id) == 0 \
                or not _allow_message_rate(_last_message_us, peer_id, Messages.MESSAGE_INTERVAL_US):
            return
        var text := Messages.message_text(data)
        if text.is_empty():
            return
        var destination := data.decode_u32(5)
        var epoch := data.decode_u32(9)
        if destination > Messages.MAX_PEER or epoch > Messages.MAX_PEER or _route_message(peer_id, destination, epoch, text) != OK:
            _message_packet_to(peer_id, Messages.envelope(Messages.REFUSED, 0, 0, ""))
    elif _role == Role.GUEST and _accepted and peer_id == HOST_ID:
        if kind == Messages.REFUSED and data.size() == Messages.HEADER \
                and data.decode_u32(5) == 0 and data.decode_u32(9) == 0:
            private_message_refused.emit()
        elif kind == Messages.DELIVERY:
            var source := data.decode_u32(5)
            var epoch := data.decode_u32(9)
            if source <= 0 or source > Messages.MAX_PEER or source == multiplayer.get_unique_id() \
                    or epoch <= 0 or _message_epoch(source) != epoch:
                return
            var text := Messages.message_text(data)
            if not text.is_empty():
                private_message_received.emit(source, text)


## Host UI only. No RPC or client-side delegation.
func local_admin_allowed() -> bool:
    return _role == Role.HOST and not _resetting and _peer != null and multiplayer is SceneMultiplayer \
        and multiplayer.multiplayer_peer == _peer and multiplayer.is_server() and multiplayer.get_remote_sender_id() == 0


func set_idle_timeout(minutes: int, persist_departure: Callable, feedback: Callable) -> bool:
    if not local_admin_allowed() or minutes < 0 or minutes > IdlePolicy.MINUTES_MAX or not persist_departure.is_valid():
        return false
    if minutes == 0:
        _clear_idle_policy()
        return true
    if _idle_policy == null:
        _idle_policy = IdlePolicy.new()
        _idle_policy.name = "GuestIdlePolicy"
        add_child(_idle_policy)
    _idle_policy.configure(minutes, kick_guest.bind(persist_departure), feedback)
    for id: int in active_peer_ids():
        _idle_policy.admit(id, peer_position(id), peer_yaw(id))
    return true


func _clear_idle_policy() -> void:
    if _idle_policy != null:
        _idle_policy.stop()
        _idle_policy.queue_free()
        _idle_policy = null


## Called by host gameplay only after a terrain edit is committed and saved.
func note_guest_gameplay(peer_id: int) -> void:
    if _idle_policy != null and _role == Role.HOST and _members.has(peer_id) and not _departing.has(peer_id):
        _idle_policy.confirmed_gameplay(peer_id)


func kick_guest(peer_id: int, persist_departure: Callable) -> Error:
    if not local_admin_allowed():
        return ERR_UNAUTHORIZED
    if peer_id <= HOST_ID or not _members.has(peer_id) or _departing.has(peer_id):
        return ERR_DOES_NOT_EXIST
    if _build_enabled:
        var key := peer_profile_key(peer_id)
        if key.is_empty() or not persist_departure.is_valid():
            return ERR_CANT_CREATE
        # Suppress outgoing profile RPC and the post-disconnect checkpoint
        # while the native departure snapshot is being committed.
        _departing[peer_id] = true
        if not persist_departure.call(peer_id, key, _peer_positions.get(peer_id, Vector3.INF), _peer_yaws.get(peer_id, NAN)):
            _departing.erase(peer_id)
            return ERR_CANT_CREATE
    (multiplayer as SceneMultiplayer).disconnect_peer(peer_id)
    # Some peers report departure later; the common path is idempotent.
    if _members.has(peer_id):
        _on_peer_disconnected(peer_id)
    return OK


func change_address_ban(address: String, blocked: bool, persist_departure: Callable) -> Error:
    if not local_admin_allowed() or not _build_enabled or not _peer is WebSocketMultiplayerPeer:
        return ERR_UNAUTHORIZED
    # No DNS, prefixes, ranges, or discovery by player name.
    if not _remote_ipv4_allowed(address) or _parse_ipv4(address).is_empty():
        return ERR_INVALID_PARAMETER
    if not blocked:
        return OK if _address_bans.erase(address) else ERR_DOES_NOT_EXIST
    if _address_bans.has(address):
        return ERR_ALREADY_EXISTS
    if _address_bans.size() >= MAX_ADDRESS_BANS:
        return ERR_OUT_OF_MEMORY
    if not persist_departure.is_valid():
        return ERR_CANT_CREATE
    var guests := PackedInt32Array()
    # A small bounded roster, consulted only when the host submits the command.
    for id: int in _members:
        if _peer_ipv4(id) != address:
            continue
        var key := peer_profile_key(id)
        if _departing.has(id) or key.is_empty() \
                or not persist_departure.call(id, key, _peer_positions.get(id, Vector3.INF), _peer_yaws.get(id, NAN)):
            return ERR_CANT_CREATE
        guests.append(id)
    _address_bans[address] = true
    for id: int in guests:
        _departing[id] = true
    for id: int in guests:
        (multiplayer as SceneMultiplayer).disconnect_peer(id)
        if _members.has(id):
            _on_peer_disconnected(id)
    return OK


func ban_guest(peer_id: int, persist_departure: Callable, persist_moderation: Callable) -> Dictionary:
    if not local_admin_allowed() or not _build_enabled:
        return {"error": ERR_UNAUTHORIZED}
    if peer_id <= HOST_ID or not _members.has(peer_id) or _departing.has(peer_id):
        return {"error": ERR_DOES_NOT_EXIST}
    var association := peer_profile_key(peer_id)
    if association.is_empty() or not persist_departure.is_valid() or not persist_moderation.is_valid():
        return {"error": ERR_CANT_CREATE}
    var serial: int = _moderation["next"]
    if _moderation["records"].size() >= Moderation.MAX_BANS or serial >= Moderation.MAX_SERIAL:
        return {"error": ERR_OUT_OF_MEMORY}
    var candidate := _moderation.duplicate(true)
    candidate["next"] = serial + 1
    candidate["records"][association] = serial
    var prepare := func(id: int, key: String, feet: Vector3, yaw: float) -> bool:
        if key != association or not persist_departure.call(id, key, feet, yaw) or not persist_moderation.call(candidate):
            return false
        _moderation = candidate
        return true
    var result := kick_guest(peer_id, prepare)
    return {"error": result, "receipt": Moderation.receipt(serial)} if result == OK else {"error": result}


func ban_receipts() -> PackedStringArray:
    var output := PackedStringArray()
    if not local_admin_allowed() or not _build_enabled:
        return output
    var serials: Array = _moderation["records"].values()
    serials.sort()
    for serial: int in serials:
        output.append(Moderation.receipt(serial))
    return output


func pardon_guest(receipt_id: String, persist_moderation: Callable) -> Error:
    if not local_admin_allowed() or not _build_enabled:
        return ERR_UNAUTHORIZED
    var serial := Moderation.serial_for(receipt_id)
    var association: Variant = _moderation["records"].find_key(serial) if serial != 0 else null
    if association == null:
        return ERR_DOES_NOT_EXIST
    var candidate := _moderation.duplicate(true)
    candidate["records"].erase(association)
    if not persist_moderation.is_valid() or not persist_moderation.call(candidate):
        return ERR_CANT_CREATE
    _moderation = candidate
    return OK


func whitelist_status() -> Dictionary:
    if not local_admin_allowed() or not _build_enabled:
        return {}
    var list := Moderation.allow_state(_moderation)
    var serials: Array = list["entries"].values()
    serials.sort()
    var receipts := PackedStringArray()
    for serial: int in serials:
        receipts.append(Moderation.allow_receipt(serial))
    return {"enabled": list["enabled"], "receipts": receipts}


func whitelist_change(action: String, target: String, persist_moderation: Callable) -> Dictionary:
    if not local_admin_allowed() or not _build_enabled:
        return {"error": ERR_UNAUTHORIZED}
    var candidate := _moderation.duplicate(true)
    var list := Moderation.allow_state(candidate)
    var receipt := ""
    match action:
        "on", "off":
            list["enabled"] = action == "on"
        "add":
            var id := int(target)
            if id <= HOST_ID or not _members.has(id) or _departing.has(id):
                return {"error": ERR_DOES_NOT_EXIST}
            var association := peer_profile_key(id)
            if association.is_empty():
                return {"error": ERR_DOES_NOT_EXIST}
            if list["entries"].has(association):
                return {"error": OK, "receipt": Moderation.allow_receipt(list["entries"][association])}
            var serial: int = list["next"]
            if list["entries"].size() >= Moderation.MAX_ALLOWED or serial >= Moderation.MAX_SERIAL:
                return {"error": ERR_OUT_OF_MEMORY}
            list["entries"][association] = serial
            list["next"] = serial + 1
            receipt = Moderation.allow_receipt(serial)
        "remove":
            var serial := Moderation.allow_serial(target)
            var association: Variant = list["entries"].find_key(serial) if serial > 0 else null
            if association == null:
                return {"error": ERR_DOES_NOT_EXIST}
            list["entries"].erase(association)
            receipt = Moderation.allow_receipt(serial)
        _:
            return {"error": ERR_INVALID_PARAMETER}
    candidate["allow"] = list
    if not persist_moderation.is_valid() or not persist_moderation.call(candidate):
        return {"error": ERR_CANT_CREATE}
    _moderation = candidate
    return {"error": OK, "receipt": receipt}


## A chave estável nunca é enviada aos clientes nem retorna em seu processo.
func peer_profile_key(peer_id: int) -> String:
    if _role != Role.HOST:
        return ""
    return HOST_PROFILE_KEY if peer_id == HOST_ID else _profile_keys.get(peer_id, "")


func lan_initial_player() -> Dictionary:
    if not lan_build_enabled():
        return {}
    if _role == Role.HOST:
        return _player_profiles.get(HOST_PROFILE_KEY, {}).duplicate(true)
    return _guest_player.duplicate(true)


## Depois de gravar no mundo do anfitrião, atualiza a oferta futura e, se
## ainda conectado, apenas o visitante a quem o perfil pertence.
func sync_lan_player(peer_id: int, profile: Dictionary) -> bool:
    if _role != Role.HOST or not _build_enabled:
        return false
    var key := peer_profile_key(peer_id)
    var wire := _encode_profile(profile)
    if key.is_empty() or wire.is_empty():
        return false
    _player_profiles[key] = _decode_profile(wire)
    if peer_id != HOST_ID and not _resetting and not _departing.has(peer_id):
        _rpc_lan_player.rpc_id(peer_id, wire)
    return true


func send_pose(position: Vector3, yaw: float) -> void:
    if _peer == null or not is_finite(yaw) or _send_sequence >= MAX_SEQUENCE:
        return
    if (_role == Role.HOST and _members.is_empty()) or (_role == Role.GUEST and not _accepted):
        return
    var angle := wrapf(yaw, -PI, PI)
    if not _valid_pose(position, angle):
        return
    var now := Time.get_ticks_usec()
    if now - _last_send_us < SEND_INTERVAL_US:
        return
    _last_send_us = now
    _send_sequence += 1
    if _role == Role.HOST:
        _relay_pose(HOST_ID, HOST_ID, _send_sequence, position, angle)
    elif _role == Role.GUEST:
        _rpc_guest_pose.rpc_id(HOST_ID, _send_sequence, position, angle)


func _transport_available() -> bool:
    var current := multiplayer.multiplayer_peer
    return _role == Role.IDLE and (current == null or current is OfflineMultiplayerPeer)


func _setup(peer: MultiplayerPeer, role: Role) -> void:
    _role = role
    _peer = peer
    if multiplayer is SceneMultiplayer:
        var scene := multiplayer as SceneMultiplayer
        _old_relay = scene.server_relay
        scene.server_relay = false
    multiplayer.multiplayer_peer = peer


## Internal game-thread handoff. Caller must freeze/replace the origin scene,
## and call deferred after the accepted offer (not from inside an RPC).
func _adopt_staged_guest(stage: Node, context: SceneMultiplayer, branch: NodePath,
        expected_source: MultiplayerPeer) -> Error:
    if not is_inside_tree() or get_path() != NodePath("/root/Lan") or _resetting or _role != Role.GUEST \
            or not _accepted or not _build_enabled or not (_peer is WebSocketMultiplayerPeer) \
            or _peer != expected_source or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
        return ERR_UNAUTHORIZED
    var tree := get_tree()
    var original := multiplayer as SceneMultiplayer
    if original == null or original != tree.get_multiplayer() or original.multiplayer_peer != expected_source \
            or original.get_remote_sender_id() != 0:
        return ERR_BUSY
    if not is_instance_valid(stage) or stage.get_script() != get_script() or not stage.is_inside_tree() \
            or stage.get_parent() == null or stage.get_parent().get_path() != branch \
            or stage.name != "Lan" or context == null or original == context or stage.multiplayer != context \
            or context.root_path != branch or context.get_remote_sender_id() != 0 \
            or stage.is_queued_for_deletion() or stage._role != Role.GUEST or not stage._staged_admission \
            or not stage._staged_committing or not stage._accepted or not stage._build_enabled \
            or not stage._is_staged_peer(HOST_ID):
        return ERR_UNCONFIGURED
    var accepted_peer: MultiplayerPeer = context.multiplayer_peer
    if not (accepted_peer is WebSocketMultiplayerPeer) or stage._peer != accepted_peer \
            or accepted_peer == expected_source or accepted_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED \
            or not context.get_peers().has(HOST_ID):
        return ERR_CANT_CONNECT

    # Mutate only after all preconditions. Do not touch accepted_peer or clear
    # SceneMultiplayer: it owns the live RPC cache and reliable connection.
    _reset(false)
    _detach_multiplayer_signals(original)
    stage._detach_multiplayer_signals(context)
    _role = Role.GUEST
    _peer = accepted_peer
    _old_relay = stage._old_relay
    _seed = stage._seed
    _accepted = true
    _build_enabled = true
    _members = stage._members.duplicate()
    _terrain_edits = stage._terrain_edits.duplicate()
    _guest_player = stage._guest_player.duplicate(true)
    _departing = stage._departing.duplicate()
    _send_sequence = stage._send_sequence
    _last_send_us = stage._last_send_us
    _receive_sequence = stage._receive_sequence.duplicate()
    _last_receive_us = stage._last_receive_us.duplicate()
    _peer_positions = stage._peer_positions.duplicate()
    _peer_yaws = stage._peer_yaws.duplicate()
    _last_message_us = stage._last_message_us.duplicate()
    _last_delivery_us = stage._last_delivery_us.duplicate()
    _last_operator_us = stage._last_operator_us.duplicate()
    _operator_grant = stage._operator_grant
    stage._peer = null

    # Godot's incoming RPC cache first resolves the old node object ID, then
    # falls back to the relative path. Free the former "Lan" synchronously,
    # before returning to polling; the same relative path now resolves here.
    stage.free()
    tree.set_multiplayer(null, branch)
    tree.set_multiplayer(context)
    _attach_multiplayer_signals(context)
    return OK


func _reset(notify_game: bool = true) -> void:
    if _resetting:
        return
    _resetting = true
    _clear_idle_policy()
    var ids := _members.keys()
    var peer := _peer
    if _role == Role.HOST and _build_enabled:
        for id: int in ids:
            _emit_player_departing(id)
    _guest_deadline.stop()
    for id: int in _pending.keys():
        _clear_pending(id)
    _role = Role.IDLE
    _peer = null
    _seed = 0
    _player_limit = DEFAULT_PLAYERS
    _radmin_host = false
    _accepted = false
    _members.clear()
    _next_epoch = 1
    _send_sequence = 0
    _last_send_us = -SEND_INTERVAL_US
    _receive_sequence.clear()
    _last_receive_us.clear()
    _peer_positions.clear()
    _peer_yaws.clear()
    _last_terrain_request_us.clear()
    _last_message_us.clear()
    _last_delivery_us.clear()
    _session_teams.clear()
    _team_members.clear()
    _team_operators.clear()
    _last_operator_us.clear()
    var was_operator := _operator_grant > 0
    _operator_grant = 0
    _next_operator_grant = 1
    _build_enabled = false
    _terrain_edits.clear()
    _guest_identity = ""
    _allow_staged_next_host = false
    _staged_admission = false
    _staged_ready = false
    _staged_committing = false
    _staged_reservations.clear()
    _clear_publish_stream()
    if _publish_receiver != null:
        _publish_receiver.abort()
        _publish_receiver = null
    _published_image = null
    _publish_bytes = PackedByteArray()
    _guest_secret = ""
    _public_certificate = ""
    _invite_bindings.clear()
    _guest_player.clear()
    _player_profiles.clear()
    _profile_keys.clear()
    _profile_members.clear()
    _moderation = Moderation.empty()
    _address_bans.clear()
    _departing.clear()
    if peer != null:
        if multiplayer.multiplayer_peer == peer:
            multiplayer.multiplayer_peer = null
            if multiplayer is SceneMultiplayer:
                (multiplayer as SceneMultiplayer).server_relay = _old_relay
        peer.close()
    if notify_game and was_operator:
        team_operator_changed.emit(false)
    _resetting = false
    if notify_game:
        for id: int in ids:
            remote_left.emit(id)


func _fail(message: String) -> void:
    _reset()
    session_failed.emit(message)


func _clear_pending(id: int) -> void:
    if id == _publish_peer:
        _clear_publish_stream()
    var timer: Timer = _pending.get(id)
    _pending.erase(id)
    _rejecting.erase(id)
    _staged_reservations.erase(id)
    if is_instance_valid(timer):
        timer.stop()
        timer.queue_free()


func _peer_ipv4(id: int) -> String:
    if _peer is WebSocketMultiplayerPeer:
        return (_peer as WebSocketMultiplayerPeer).get_peer_address(id).trim_prefix("::ffff:")
    if _peer is ENetMultiplayerPeer:
        var endpoint := (_peer as ENetMultiplayerPeer).get_peer(id)
        if endpoint != null:
            return endpoint.get_remote_address().trim_prefix("::ffff:")
    return ""


# A carga inicial pode bloquear o bombeamento do ENet por vários segundos.
# O prazo de apresentação continua separado. Restaure os padrões na primeira pose.
func _initial_timeout(id: int, loading: bool) -> void:
    if not _peer is ENetMultiplayerPeer or (_role == Role.GUEST and id != HOST_ID):
        return
    var endpoint := (_peer as ENetMultiplayerPeer).get_peer(id)
    if endpoint != null:
        if loading:
            endpoint.set_timeout(32,30000,45000)
        else:
            endpoint.set_timeout(0,0,0)


func _on_peer_connected(id: int) -> void:
    if _role != Role.HOST or _peer == null:
        return
    var address := _peer_ipv4(id)
    if id <= HOST_ID or _members.size() + _pending.size() >= _player_limit - 1 \
            or not _remote_ipv4_allowed(address) or (not _build_enabled and not address.begins_with("127.")) \
            or _address_bans.has(address):
        _peer.disconnect_peer(id)
        return
    _initial_timeout(id,true)
    var timer := _new_timer()
    _pending[id] = timer
    timer.timeout.connect(_on_pending_deadline.bind(id))
    timer.start(HELLO_TIMEOUT)


func _on_peer_disconnected(id: int) -> void:
    if _role != Role.HOST:
        return
    _clear_pending(id)
    var epoch: int = _members.get(id, 0)
    if epoch == 0:
        return
    if _build_enabled:
        _emit_player_departing(id)
    if _role != Role.HOST or not _members.has(id):
        return
    _drop_member(id)
    for destination: int in _members:
        _rpc_member_left.rpc_id(destination, id, epoch)
    remote_left.emit(id)
    if _role == Role.HOST:
        session_status.emit(tr("Visitante saiu. %d/%d na sessão LAN.") % [_members.size() + 1, _player_limit])


func _drop_member(id: int) -> void:
    if _idle_policy != null:
        _idle_policy.remove(id)
    var key: String = _profile_keys.get(id, "")
    if not key.is_empty():
        _profile_members.erase(key)
        _profile_keys.erase(id)
    _departing.erase(id)
    _members.erase(id)
    _receive_sequence.erase(id)
    _last_receive_us.erase(id)
    _peer_positions.erase(id)
    _peer_yaws.erase(id)
    _last_terrain_request_us.erase(id)
    _last_message_us.erase(id)
    _last_delivery_us.erase(id)
    _team_members.erase(id)
    _team_operators.erase(id)
    _last_operator_us.erase(id)


func _on_connected_to_server() -> void:
    if _role == Role.GUEST:
        _initial_timeout(HOST_ID,true)
        if _staged_admission and not _is_staged_peer(HOST_ID):
            _fail(tr("O anfitrião não oferece admissão LAN de transferência."))
            return
        if _is_publish_peer(HOST_ID):
            _publish_receiver = TerrainFragments.Receiver.new()
        _rpc_hello.rpc_id(HOST_ID, PROTOCOL, _guest_identity, _guest_secret)
        _guest_identity = ""
        _guest_secret = ""


func _is_staged_peer(id: int) -> bool:
    if not (_peer is WebSocketMultiplayerPeer):
        return false
    var socket := (_peer as WebSocketMultiplayerPeer).get_peer(id)
    return socket != null and socket.get_selected_protocol() == TRANSFER_SUBPROTOCOL


func _is_publish_peer(id: int) -> bool:
    if not (_peer is WebSocketMultiplayerPeer) or not multiplayer is SceneMultiplayer:
        return false
    var socket := (_peer as WebSocketMultiplayerPeer).get_peer(id)
    return socket != null and socket.get_selected_protocol() == PUBLISH_SUBPROTOCOL


func _emit_player_departing(id: int) -> void:
    var key := peer_profile_key(id)
    if key.is_empty() or _departing.has(id):
        return
    _departing[id] = true
    lan_player_departing.emit(id, key, _peer_positions.get(id, Vector3.INF), _peer_yaws.get(id, NAN))


func _on_connection_failed() -> void:
    if _role == Role.GUEST:
        _fail("Não foi possível conectar ao anfitrião LAN.")


func _on_server_disconnected() -> void:
    if _role == Role.GUEST:
        _fail("O anfitrião LAN desconectou.")


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_hello(protocol: int, identity: String, secret: String) -> void:
    var id := multiplayer.get_remote_sender_id()
    if _role != Role.HOST or not _pending.has(id) or _rejecting.has(id):
        return
    var staged := _is_staged_peer(id)
    var published := not _publish_bytes.is_empty()
    if published and not _is_publish_peer(id):
        _reject_guest(id, tr("A sala exige suporte a terreno publicado."))
        return
    if _staged_reservations.has(id) or id == _publish_peer:
        return
    var verdict := _evaluate_lan_admission(protocol, identity, secret,
        _peer_ipv4(id) if not _address_bans.is_empty() else "", staged)
    if not String(verdict.message).is_empty():
        _reject_guest(id, verdict.message)
        return
    if published:
        _start_publish_stream(id, verdict)
        return
    if staged:
        _staged_reservations[id] = {"profile_key": verdict.profile_key, "invite_hash": verdict.invite_hash}
        var timer: Timer = _pending[id]
        timer.start(HELLO_TIMEOUT)
        if _send_transfer_frame(id, TRANSFER_PREVIEW, _seed) != OK:
            _reject_guest(id, "A sessão LAN não respondeu a tempo.")
        return
    _complete_lan_admission(id, verdict.profile_key, verdict.invite_hash)


## Bound the chunk coordinates against the actual 16-block world grid before
## decoding. The authenticated envelope carries no filesystem paths.
static func _unpack_published(data: PackedByteArray) -> PublishedImage:
    if data.size() < TerrainEnvelope.HEADER or data.size() > TerrainEnvelope.MAX_BYTES \
            or data.decode_u32(0) != TerrainEnvelope.MAGIC:
        return null
    var count := data.decode_u16(22)
    if count > TerrainEnvelope.MAX_CHUNKS:
        return null
    var offset := TerrainEnvelope.HEADER
    var chunk_limit := int(WORLD_LIMIT) >> PUBLISH_CHUNK_SHIFT
    for i in count:
        if data.size() - offset < TerrainEnvelope.RECORD:
            return null
        for coordinate_offset: int in [0, 4]:
            var chunk_axis := data.decode_s32(offset + coordinate_offset)
            if chunk_axis < -chunk_limit or chunk_axis >= chunk_limit:
                return null
        var length := data.decode_u32(offset + 8)
        offset += TerrainEnvelope.RECORD
        if length > data.size() - offset:
            return null
        offset += length
    if offset != data.size():
        return null
    return TerrainEnvelope.unpack_terrain(data) as PublishedImage


func _clear_publish_stream() -> void:
    _publish_peer = 0
    _publish_deadline_ms = 0
    _publish_verdict = {}
    if _publish_sender != null:
        _publish_sender.abort()
        _publish_sender = null


func _send_publish_frame(id: int, frame: PackedByteArray) -> Error:
    if frame.is_empty() or frame.size() > TerrainFragments.MAX_FRAME_BYTES or not _is_publish_peer(id):
        return ERR_INVALID_DATA
    return (multiplayer as SceneMultiplayer).send_bytes(frame, id, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0)


func _publish_left_ms() -> int:
    return _publish_deadline_ms - Time.get_ticks_msec()


func _start_publish_stream(id: int, verdict: Dictionary) -> void:
    if _publish_peer != 0:
        _reject_guest(id, tr("Outro visitante está carregando o terreno. Tente novamente."))
        return
    _publish_sender = TerrainFragments.Sender.new()
    _publish_peer = id
    _publish_verdict = verdict
    _publish_deadline_ms = Time.get_ticks_msec() + PUBLISH_TIMEOUT_MS
    var timer: Timer = _pending[id]
    timer.start(HELLO_TIMEOUT)
    if not _publish_sender.begin(_next_epoch, _publish_bytes) or _send_publish_frame(id, _publish_sender.next_frame()) != OK:
        _reject_guest(id, tr("Não foi possível enviar o terreno publicado."))


func _publish_profile_error(id: int) -> String:
    var address := _peer_ipv4(id)
    if _next_epoch >= MAX_SEQUENCE or not _remote_ipv4_allowed(address) \
            or _address_bans.has(address) or _members.size() + _pending.size() > _player_limit - 1:
        return tr("Conexão LAN recusada pelo anfitrião.")
    return _check_bound_profile(_publish_verdict.profile_key, _publish_verdict.invite_hash, false)


func _handle_publish_frame(id: int, frame: PackedByteArray) -> void:
    if not _is_publish_peer(id):
        return
    if _role == Role.HOST:
        if id != _publish_peer or not _pending.has(id) or _rejecting.has(id) or _publish_sender == null:
            return
        if _publish_left_ms() <= 0 or not _publish_sender.accept_ack(frame):
            _reject_guest(id, tr("Envio de terreno LAN não concluído."))
            return
        var reason := _publish_profile_error(id)
        if not reason.is_empty():
            _reject_guest(id, reason)
            return
        if _publish_sender.completed():
            # Snapshot was validated by the client before its final ACK.
            _complete_lan_admission(id, _publish_verdict.profile_key, _publish_verdict.invite_hash)
            return
        var timer: Timer = _pending[id]
        timer.start(clampf(float(_publish_left_ms()) / 1000.0, 0.001, HELLO_TIMEOUT))
        if _send_publish_frame(id, _publish_sender.next_frame()) != OK:
            _reject_guest(id, tr("Não foi possível enviar o terreno publicado."))
        return
    if _role != Role.GUEST or id != HOST_ID or _accepted or _publish_receiver == null:
        return
    if _publish_deadline_ms == 0:
        _publish_deadline_ms = Time.get_ticks_msec() + PUBLISH_TIMEOUT_MS
    if _publish_left_ms() <= 0 or not _publish_receiver.accept(frame):
        _fail(tr("Terreno LAN recebido é inválido ou incompleto."))
        return
    var ack := _publish_receiver.take_ack()
    var payload := _publish_receiver.take_complete()
    if not payload.is_empty():
        _published_image = _unpack_published(payload)
        _publish_receiver = null
        if _published_image == null or _publish_left_ms() <= 0:
            _fail(tr("Terreno LAN recebido é inválido ou incompleto."))
            return
    if _send_publish_frame(id, ack) != OK:
        _fail(tr("Não foi possível confirmar o terreno publicado."))
        return
    _guest_deadline.start(clampf(float(_publish_left_ms()) / 1000.0, 0.001, HELLO_TIMEOUT))


func _send_transfer_frame(id: int, kind: int, seed: int = 0) -> Error:
    if not _is_staged_peer(id) or not multiplayer is SceneMultiplayer:
        return ERR_UNAUTHORIZED
    var packet := PackedByteArray()
    packet.resize(13 if kind == TRANSFER_PREVIEW else 5)
    packet.encode_u32(0, TRANSFER_FRAME_MAGIC)
    packet[4] = kind
    if kind == TRANSFER_PREVIEW:
        packet.encode_s64(5, seed)
    return (multiplayer as SceneMultiplayer).send_bytes(packet, id, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0)


func _handle_transfer_packet(id: int, data: PackedByteArray) -> void:
    if not _is_staged_peer(id):
        return
    if _role == Role.GUEST and id == HOST_ID and data.size() == 13 and data[4] == TRANSFER_PREVIEW:
        var seed := data.decode_s64(5)
        if not _staged_admission or _accepted or _staged_ready or not _valid_seed(seed):
            return
        _staged_ready = true
        _guest_deadline.start(HELLO_TIMEOUT)
        transfer_preview.emit(seed)
    elif _role == Role.HOST and data.size() == 5 and data[4] == TRANSFER_COMMIT:
        _handle_transfer_commit(id)


## Called only by the consent owner after validating the staged destination.
func confirm_staged() -> Error:
    if _role != Role.GUEST or not _staged_admission or not _staged_ready or _staged_committing \
            or _accepted or multiplayer.get_remote_sender_id() != 0:
        return ERR_UNAUTHORIZED
    var status := _send_transfer_frame(HOST_ID, TRANSFER_COMMIT)
    if status == OK:
        _staged_committing = true
        _guest_deadline.start(HELLO_TIMEOUT)
    return status


func _handle_transfer_commit(id: int) -> void:
    if not _pending.has(id) or _rejecting.has(id) or not _staged_reservations.has(id):
        return
    var reserved: Dictionary = _staged_reservations[id]
    var reason := _check_bound_profile(reserved.profile_key, reserved.invite_hash, true)
    if not _address_bans.is_empty() and _address_bans.has(_peer_ipv4(id)):
        reason = tr("Conexão LAN recusada pelo anfitrião.")
    if _next_epoch >= MAX_SEQUENCE:
        reason = "Reabra a sessão LAN para novas conexões."
    if not reason.is_empty():
        _reject_guest(id, reason)
        return
    _complete_lan_admission(id, reserved.profile_key, reserved.invite_hash)


func _complete_lan_admission(id: int, profile_key: String, invite_hash: String) -> void:
    _clear_pending(id)
    _next_epoch += 1
    var epoch := _next_epoch
    var roster := PackedInt32Array([HOST_ID, HOST_ID])
    for other: int in _members:
        roster.append(other)
        roster.append(_members[other])
        _rpc_member_joined.rpc_id(other, id, epoch)
    _members[id] = epoch
    if _idle_policy != null:
        _idle_policy.admit(id, Vector3.INF, NAN)
    if not profile_key.is_empty():
        _profile_keys[id] = profile_key
        _profile_members[profile_key] = id
        _invite_bindings[invite_hash] = profile_key
    # Oferta e deltas compartilham o mesmo canal confiável: a réplica
    # inicial é instalada antes de qualquer alteração posterior.
    var player_wire := PackedFloat64Array()
    if _build_enabled and _player_profiles.has(profile_key):
        player_wire = _encode_profile(_player_profiles[profile_key])
    _rpc_offer.rpc_id(id, PROTOCOL, _seed, roster, _build_enabled, terrain_snapshot(), player_wire)
    session_status.emit(tr("Visitante conectado. %d/%d na sessão LAN.") % [_members.size() + 1, _player_limit])


## Shared destination policy: checks only; does not bind invitations, reserve
## roster entries, advance epochs, or save any player/world data.
func _evaluate_lan_admission(protocol: int, identity: String, secret: String,
        address: String, previously_bound: bool = false) -> Dictionary:
    if _address_bans.has(address):
        return {"message": tr("Conexão LAN recusada pelo anfitrião.")}
    if protocol != PROTOCOL:
        return {"message": "Versão de protocolo LAN incompatível."}
    if _next_epoch >= MAX_SEQUENCE:
        return {"message": "Reabra a sessão LAN para novas conexões."}
    if not _build_enabled:
        if previously_bound or not identity.is_empty() or not secret.is_empty():
            return {"message": "Esta sessão de teste não recebe identidades ou convites."}
        return {"message": "", "profile_key": "", "invite_hash": ""}
    var invite_hash := _match_invite(secret)
    if invite_hash.is_empty():
        return {"message": "Convite LAN inválido."}
    if not _is_hex_identity(identity):
        return {"message": "Identidade de visitante incompatível."}
    var profile_key := identity.sha256_text()
    var error := _check_bound_profile(profile_key, invite_hash, previously_bound)
    return {"message": "", "profile_key": profile_key, "invite_hash": invite_hash} if error.is_empty() else {"message": error}


func _check_bound_profile(profile_key: String, invite_hash: String, previously_bound: bool) -> String:
    if not _invite_bindings.has(invite_hash):
        return "Convite LAN inválido."
    var bound: String = _invite_bindings[invite_hash]
    if previously_bound and bound.is_empty():
        return "O perfil precisa estar vinculado ao convite de destino."
    if not bound.is_empty() and bound != profile_key:
        return "Este convite pertence a outro visitante."
    if _moderation["records"].has(profile_key):
        return tr("Este perfil está banido deste mundo LAN.")
    var allow := Moderation.allow_state(_moderation)
    if allow["enabled"] and not allow["entries"].has(profile_key):
        return tr("Este perfil não está na lista de permissão deste mundo LAN.")
    if _profile_members.has(profile_key):
        return "Esta identidade de visitante já está na sessão LAN."
    if not _has_profile_slot(profile_key):
        return "Esta sala LAN atingiu o limite de perfis guardados."
    return ""


func _reject_guest(id: int, message: String) -> void:
    if id == _publish_peer:
        _clear_publish_stream()
    _rejecting[id] = true
    _rpc_rejected.rpc_id(id, message)
    var timer: Timer = _pending[id]
    # Dê tempo ao motivo confiável, depois libere apenas esta vaga.
    timer.start(0.35)


func _on_guest_deadline() -> void:
    if _role == Role.GUEST and not _accepted:
        _fail("A sessão LAN não respondeu a tempo.")


func _on_pending_deadline(id: int) -> void:
    if _role != Role.HOST or _peer == null or not _pending.has(id):
        return
    if _rejecting.has(id):
        _peer.disconnect_peer(id, true)
        _clear_pending(id)
    else:
        _reject_guest(id, "O visitante não concluiu o protocolo LAN.")


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_offer(protocol: int, seed: int, roster: PackedInt32Array, build_enabled: bool,
        initial_edits: PackedInt32Array, player_wire: PackedFloat64Array) -> void:
    if _role != Role.GUEST or _accepted or (_staged_admission and not _staged_committing) or multiplayer.get_remote_sender_id() != HOST_ID:
        return
    var initial_terrain := _decode_terrain(initial_edits, build_enabled)
    var initial_player := _decode_profile(player_wire)
    if protocol != PROTOCOL or not _valid_seed(seed) or initial_terrain.size() * 4 != initial_edits.size() \
            or (_is_publish_peer(HOST_ID) and (_published_image == null or _published_image.seed() != seed)) \
            or build_enabled != (_peer is WebSocketMultiplayerPeer) \
            or (not player_wire.is_empty() and (not build_enabled or initial_player.is_empty())) \
            or not _install_roster(roster):
        _fail("A oferta do anfitrião LAN é incompatível.")
        return
    _seed = seed
    _build_enabled = build_enabled
    _terrain_edits = initial_terrain
    _guest_player = initial_player
    _accepted = true
    _guest_deadline.stop()
    session_status.emit("Conectado à sessão LAN.")
    if _role == Role.GUEST and _accepted:
        world_offered.emit(seed)


func _install_roster(roster: PackedInt32Array) -> bool:
    if roster.size() < 2 or roster.size() > MAX_GUESTS * 2 or roster.size() % 2 != 0 \
            or roster[0] != HOST_ID or roster[1] != HOST_ID:
        return false
    var roster_ids := {HOST_ID: HOST_ID}
    var epochs := {HOST_ID: true}
    for i in range(2, roster.size(), 2):
        var id := roster[i]
        var epoch := roster[i + 1]
        if id <= HOST_ID or id == multiplayer.get_unique_id() or roster_ids.has(id) \
                or epoch <= HOST_ID or epochs.has(epoch):
            return false
        roster_ids[id] = epoch
        epochs[epoch] = true
    _members = roster_ids
    return true


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_member_joined(id: int, epoch: int) -> void:
    if not _from_host() or _members.size() >= MAX_GUESTS or _members.has(id) \
            or id <= HOST_ID or id > MAX_SEQUENCE or id == multiplayer.get_unique_id() \
            or epoch <= HOST_ID or epoch > MAX_SEQUENCE or _members.values().has(epoch):
        return
    _members[id] = epoch


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_member_left(id: int, epoch: int) -> void:
    if _from_host() and id > HOST_ID and _members.get(id) == epoch:
        _drop_member(id)
        remote_left.emit(id)


func _from_host() -> bool:
    return _role == Role.GUEST and _accepted and multiplayer.get_remote_sender_id() == HOST_ID


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_lan_player(wire: PackedFloat64Array) -> void:
    if not _from_host() or not _build_enabled:
        return
    var profile := _decode_profile(wire)
    if profile.is_empty():
        _fail("Perfil de visitante incompatível.")
        return
    _guest_player = profile
    lan_player_updated.emit(profile.duplicate(true))


@rpc("any_peer", "call_remote", "reliable", 0)
func _rpc_request_terrain_edit(cell: Vector3i, id: int) -> void:
    var sender := multiplayer.get_remote_sender_id()
    if _role != Role.HOST or not _build_enabled or not _members.has(sender):
        return
    var now := Time.get_ticks_usec()
    if now - _last_terrain_request_us.get(sender, -TERRAIN_REQUEST_INTERVAL_US) < TERRAIN_REQUEST_INTERVAL_US:
        return
    _last_terrain_request_us[sender] = now
    if can_commit_terrain_edit(cell, id) and peer_position(sender).is_finite():
        # O transporte não altera o mapa por conta de uma solicitação.
        # O mundo valida distância, alvo, permissões e a gravação antes do commit.
        terrain_requested.emit(sender, cell, id)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_terrain_edited(cell: Vector3i, id: int) -> void:
    if not _from_host():
        return
    if not _build_enabled or not _can_apply_terrain_edit(cell, id):
        _fail("Alteração de terreno LAN incompatível.")
        return
    _apply_terrain_edit(cell, id)
    terrain_edited.emit(cell, id)


func _can_apply_terrain_edit(cell: Vector3i, id: int) -> bool:
    if not _valid_terrain_edit(cell, id):
        return false
    if id == Ids.AIR:
        return _terrain_edits.has(cell)
    return not _terrain_edits.has(cell) and _terrain_edits.size() < MAX_TERRAIN_EDITS


func _apply_terrain_edit(cell: Vector3i, id: int) -> void:
    if id == Ids.AIR:
        _terrain_edits.erase(cell)
    else:
        _terrain_edits[cell] = id


func _has_profile_slot(key: String) -> bool:
    if _player_profiles.has(key):
        return true
    # Reserve uma vaga para o anfitrião e para cada visitante novo que já
    # entrou mas ainda não teve o primeiro estado confirmado no disco.
    var used := _player_profiles.size() + int(not _player_profiles.has(HOST_PROFILE_KEY))
    for member_key: String in _profile_members:
        if not _player_profiles.has(member_key):
            used += 1
    return used < MAX_LAN_PROFILES


func _match_invite(secret: String) -> String:
    if not _is_hex_identity(secret):
        return ""
    var digest := secret.sha256_text()
    var candidate := digest.to_ascii_buffer()
    var matched := false
    var crypto := Crypto.new()
    for stored: String in _invite_bindings:
        matched = crypto.constant_time_compare(stored.to_ascii_buffer(), candidate) or matched
    return digest if matched else ""


static func _decode_profiles(profiles: Dictionary, enabled: bool) -> Dictionary[String, Dictionary]:
    var out: Dictionary[String, Dictionary] = {}
    if not enabled or profiles.size() > MAX_LAN_PROFILES \
            or (profiles.size() == MAX_LAN_PROFILES and not profiles.has(HOST_PROFILE_KEY)):
        return out
    for key: Variant in profiles:
        if typeof(key) != TYPE_STRING or (key != HOST_PROFILE_KEY and not _is_hex_identity(key)) \
                or typeof(profiles[key]) != TYPE_DICTIONARY:
            out.clear()
            return out
        var profile := _decode_profile(_encode_profile(profiles[key]))
        if profile.is_empty():
            out.clear()
            return out
        out[key] = profile
    return out


## Pacote escalar: [tábuas] ou [tábuas, x, y, z, yaw].
static func _encode_profile(profile: Dictionary) -> PackedFloat64Array:
    if profile.size() != 3:
        return PackedFloat64Array()
    var planks: Variant = profile.get("planks")
    var pos: Variant = profile.get("pos")
    var yaw: Variant = profile.get("yaw")
    if not _valid_planks(planks) or not _finite_number(yaw) or absf(float(yaw)) > PI + 0.001 \
            or typeof(pos) != TYPE_ARRAY:
        return PackedFloat64Array()
    if pos.is_empty():
        return PackedFloat64Array([planks])
    if pos.size() != 3 or not _finite_number(pos[0]) or not _finite_number(pos[1]) or not _finite_number(pos[2]) \
            or not _valid_pose(Vector3(pos[0], pos[1], pos[2]), float(yaw)):
        return PackedFloat64Array()
    return PackedFloat64Array([planks, pos[0], pos[1], pos[2], yaw])


static func _decode_profile(wire: PackedFloat64Array) -> Dictionary:
    if (wire.size() != 1 and wire.size() != 5) or not _valid_planks(wire[0]):
        return {}
    if wire.size() == 1:
        return {"planks": int(wire[0]), "pos": [], "yaw": 0.0}
    if not _valid_pose(Vector3(wire[1], wire[2], wire[3]), wire[4]) \
            or absf(wire[1]) > WORLD_LIMIT or absf(wire[3]) > WORLD_LIMIT or wire[2] < -8.0 or wire[2] > 256.0:
        return {}
    return {"planks": int(wire[0]), "pos": [wire[1], wire[2], wire[3]], "yaw": wire[4]}


static func _finite_number(value: Variant) -> bool:
    return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value))


static func _valid_planks(value: Variant) -> bool:
    return _finite_number(value) and float(value) >= 0.0 and float(value) <= MAX_LAN_PLANKS \
        and floorf(float(value)) == float(value)


static func _is_hex_identity(identity: String) -> bool:
    if identity.length() != 64:
        return false
    for i in range(64):
        var unit := identity.unicode_at(i)
        if not (unit >= 48 and unit <= 57) and not (unit >= 97 and unit <= 102):
            return false
    return true


static func _read_identity() -> String:
    var stored := FileAccess.open(IDENTITY_PATH, FileAccess.READ)
    if stored == null or stored.get_length() != 64:
        return ""
    var key := stored.get_buffer(64).get_string_from_ascii()
    return key if _is_hex_identity(key) else ""


static func _load_or_create_identity() -> String:
    if FileAccess.file_exists(IDENTITY_PATH):
        return _read_identity()
    var lock := IDENTITY_PATH + ".lock"
    if DirAccess.make_dir_absolute(lock) != OK:
        return _read_identity()
    # Releia após reservar a criação, para nunca substituir uma identidade.
    var key := _read_identity()
    if not FileAccess.file_exists(IDENTITY_PATH):
        var random := Crypto.new().generate_random_bytes(32)
        if random.size() == 32:
            var temp := lock.path_join("next")
            var writer := FileAccess.open(temp, FileAccess.WRITE)
            if writer != null:
                writer.store_buffer(random.hex_encode().to_ascii_buffer())
                writer.flush()
                var ok := writer.get_error() == OK
                writer.close()
                if ok and OS.get_name() != "Windows":
                    ok = FileAccess.set_unix_permissions(temp,
                        FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER) == OK
                if ok:
                    if DirAccess.rename_absolute(temp, IDENTITY_PATH) == OK:
                        key = _read_identity()
                if FileAccess.file_exists(temp):
                    DirAccess.remove_absolute(temp)
    DirAccess.remove_absolute(lock)
    return key


static func _decode_terrain(flat: PackedInt32Array, enabled: bool) -> Dictionary[Vector3i, int]:
    var result: Dictionary[Vector3i, int] = {}
    if (not enabled and not flat.is_empty()) or flat.size() % 4 != 0 or flat.size() > MAX_TERRAIN_EDITS * 4:
        return result
    for i in range(0, flat.size(), 4):
        var cell := Vector3i(flat[i], flat[i + 1], flat[i + 2])
        var id := flat[i + 3]
        if id != Ids.PLANKS or not _valid_terrain_edit(cell, id) or result.has(cell):
            result.clear()
            return result
        result[cell] = id
    return result


static func _valid_terrain_edit(cell: Vector3i, id: int) -> bool:
    return absi(cell.x) <= int(WORLD_LIMIT) and absi(cell.z) <= int(WORLD_LIMIT) \
        and cell.y > 0 and cell.y < WORLD_HEIGHT and (id == Ids.AIR or id == Ids.PLANKS)


@rpc("authority", "call_remote", "reliable", 0)
func _rpc_rejected(message: String) -> void:
    if _role == Role.GUEST and not _accepted and multiplayer.get_remote_sender_id() == HOST_ID:
        _fail(message.left(160))


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_guest_pose(sequence: int, position: Vector3, yaw: float) -> void:
    var id := multiplayer.get_remote_sender_id()
    var epoch: int = _members.get(id, 0)
    # ENet entrega a identidade do remetente; o visitante não fornece ID.
    if _role != Role.HOST or epoch == 0 or not _accept_pose(id, sequence, position, yaw):
        return
    if _idle_policy != null:
        _idle_policy.accepted_pose(id, position, yaw)
    _relay_pose(id, epoch, sequence, position, yaw)
    remote_pose.emit(id, position, yaw)


func _relay_pose(source: int, epoch: int, sequence: int, position: Vector3, yaw: float) -> void:
    for destination: int in _members:
        if destination != source:
            _rpc_host_pose.rpc_id(destination, source, epoch, sequence, position, yaw)


# Várias origens compartilham o mesmo canal físico quando o servidor
# encaminha poses. Ordenar por sequência por origem, não pelo canal ENet.
@rpc("authority", "call_remote", "unreliable", 1)
func _rpc_host_pose(id: int, epoch: int, sequence: int, position: Vector3, yaw: float) -> void:
    if _from_host() and _members.get(id) == epoch and _accept_pose(id, sequence, position, yaw):
        remote_pose.emit(id, position, yaw)


func _accept_pose(id: int, sequence: int, position: Vector3, yaw: float) -> bool:
    if sequence <= int(_receive_sequence.get(id, 0)) or sequence > MAX_SEQUENCE or not _valid_pose(position, yaw):
        return false
    var now := Time.get_ticks_usec()
    if now - int(_last_receive_us.get(id, -RECEIVE_INTERVAL_US)) < RECEIVE_INTERVAL_US:
        return false
    if not _receive_sequence.has(id):
        _initial_timeout(id,false)
    _receive_sequence[id] = sequence
    _last_receive_us[id] = now
    _peer_positions[id] = position
    _peer_yaws[id] = yaw
    return true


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


## Pré-qualificação sintática para a UI. Host e join verificam se há
## interface local adequada antes de ouvir ou conectar.
static func is_supported_address(address: String) -> bool:
    address = address.strip_edges()
    return _private_ipv4(address) or _radmin_ipv4(address)


func _remote_ipv4_allowed(address: String) -> bool:
    var literal := address.trim_prefix("::ffff:")
    return _radmin_ipv4(literal) if _radmin_host else _private_ipv4(literal)


# O convidado precisa de um 26.x próprio. Para hospedar, a interface
# precisa corresponder exatamente ao endereço informado na criação.
static func _select_radmin(addresses: PackedStringArray, required: String = "") -> String:
    for raw: String in addresses:
        var address := raw.strip_edges().to_lower().trim_prefix("::ffff:")
        if (required.is_empty() or address == required) and _radmin_ipv4(address):
            return address
    return ""


static func _local_radmin(required: String = "") -> String:
    var address := _select_radmin(IP.get_local_addresses(), required)
    if not address.is_empty():
        return address
    for adapter: Dictionary in IP.get_local_interfaces():
        address = _select_radmin(adapter.addresses, required)
        if not address.is_empty():
            return address
    return _windows_radmin(required)


static func _windows_radmin(required: String = "") -> String:
    # Somente na tentativa de entrar/criar pelo Radmin. Não usa shell,
    # não recebe argumentos do usuário nem registra os dados dos adaptadores.
    if OS.get_name() != "Windows":
        return ""
    var root := OS.get_environment("SystemRoot")
    if not root.is_absolute_path():
        return ""
    var output := []
    if OS.execute(root.path_join("System32/ipconfig.exe"), PackedStringArray(), output) != OK:
        return ""
    for line: String in "".join(output).split("\n"):
        if "ipv4" not in line.to_lower():
            continue
        var candidate := _select_radmin(line.get_slice(":",1).split(" ",false), required)
        if candidate.is_empty():
            continue
        # Só aceitar IP que o Windows permite associar a um socket local.
        # Porta efêmera, sem conexão nem envio de pacotes.
        var local := PacketPeerUDP.new()
        if local.bind(0,candidate) == OK:
            local.close()
            return candidate
    return ""


static func _radmin_ipv4(address: String) -> bool:
    return address.begins_with("26.") and not _parse_ipv4(address).is_empty()


static func _private_ipv4(address: String) -> bool:
    var parts := _parse_ipv4(address)
    if parts.is_empty():
        return false
    var first: int = parts[0]
    var second: int = parts[1]
    return first == 127 or first == 10 or (first == 172 and second >= 16 and second <= 31) \
        or (first == 192 and second == 168)


static func _parse_ipv4(address: String) -> PackedInt32Array:
    var octets := PackedInt32Array()
    if address.length() < 7 or address.length() > 15:
        return octets
    var parts := address.split(".")
    if parts.size() != 4:
        return octets
    for part: String in parts:
        if part.is_empty() or part.length() > 3 or not part.is_valid_int():
            return PackedInt32Array()
        var octet := part.to_int()
        if octet < 0 or octet > 255 or str(octet) != part:
            return PackedInt32Array()
        octets.append(octet)
    return octets
