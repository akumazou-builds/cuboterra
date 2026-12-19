extends Node
## Parallel native LAN admission after consent. Preview validates a prebound
## profile, without admitting the guest. A confirmed offer is ordinary admission.
## This component does not replace the active game scene or transport.
signal preview_ready(seed: int)
signal offer_received(seed: int)
signal failed(reason: String)

const Transport = preload("res://scripts/network/lan_session.gd")

var _context: SceneMultiplayer
var _destination: Node
var _path: NodePath
var _offered := false


## No game chat, global identity reads, autoplay or save operations.
## Existing destination invitation must already bind destination_identity.
func begin_after_consent(address: String, port: int, invite: String, destination_identity: String) -> Error:
    if not is_inside_tree() or is_queued_for_deletion() or get_path() == NodePath("/root"):
        return ERR_UNCONFIGURED
    if _destination != null:
        return ERR_BUSY
    _path = get_path()
    _context = SceneMultiplayer.new()
    # Configure an independent subtree rooted here; both ends use relative "Lan" RPC paths.
    get_tree().set_multiplayer(_context, _path)
    var destination := Transport.new()
    destination.name = "Lan"
    _destination = destination
    destination.transfer_preview.connect(_on_preview.bind(destination))
    destination.world_offered.connect(_on_offer.bind(destination))
    destination.session_failed.connect(_on_failure.bind(destination))
    add_child(destination)
    var status := destination.join_staged(address, port, invite, destination_identity)
    if status != OK:
        cancel()
    return status


func commit_ready_destination() -> Error:
    if not is_instance_valid(_destination):
        return ERR_UNCONFIGURED
    return _destination.confirm_staged()


## Call from the game coordinator, deferred after offer_received. On success
## this adapter relinquishes the destination socket and can be freed safely.
func adopt_accepted_destination(active_lan: Node, expected_source: MultiplayerPeer) -> Error:
    if not _offered or not is_instance_valid(_destination) or not is_instance_valid(active_lan) \
            or active_lan.get_script() != Transport or _context == null:
        return ERR_UNCONFIGURED
    var status: Error = active_lan._adopt_staged_guest(_destination, _context, _path, expected_source)
    if status == OK:
        _destination = null
        _context = null
        _path = NodePath()
        _offered = false
    return status


func _on_preview(seed: int, destination: Node) -> void:
    if _destination == destination:
        preview_ready.emit(seed)


func cancel() -> void:
    _offered = false
    var destination := _destination
    _destination = null
    if is_instance_valid(destination):
        destination.close()
        remove_child(destination)
        destination.queue_free()
    _release_context()


func _release_context() -> void:
    if _context != null:
        var peer := _context.multiplayer_peer
        if peer != null:
            _context.multiplayer_peer = null
            peer.close()
        if is_inside_tree() and not _path.is_empty():
            get_tree().set_multiplayer(null, _path)
        _context = null
        _path = NodePath()


func _exit_tree() -> void:
    # Child already left the scene tree. Close its independent peer without
    # making a Lan call that expects the child to have a live SceneTree.
    _offered = false
    _destination = null
    _release_context()


func _on_offer(seed: int, destination: Node) -> void:
    if _destination != destination or _offered:
        return
    _offered = true
    offer_received.emit(seed)


func _on_failure(reason: String, destination: Node) -> void:
    _finish_failed.call_deferred(reason, destination)


func _finish_failed(reason: String, destination: Node) -> void:
    if _destination != destination:
        return
    cancel()
    failed.emit(reason)
