extends SceneTree

const LAN = preload("res://scripts/network/lan_session.gd")
const Envelope = preload("res://scripts/core/terrain_snapshot_envelope.gd")
const Fragments = preload("res://scripts/core/terrain_snapshot_fragments.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const TLS = preload("res://scripts/network/lan_tls.gd")
var checks := 0
var fails := 0
var args: PackedStringArray
var lan: Node
var offers: Array[int] = []
var refusals: Array[String] = []
var starts := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    checks += 1
    fails += int(not ok)
    print("LAN_PUBLISH ", "PASS " if ok else "FAIL ", label)
    return ok

func _write(file: String, text: String = "1") -> void:
    var out := FileAccess.open(args[2].path_join(file), FileAccess.WRITE)
    out.store_string(text)
    out.close()

func _read(file: String) -> String:
    return FileAccess.get_file_as_string(args[2].path_join(file))

func _exists(file: String) -> bool:
    return FileAccess.file_exists(args[2].path_join(file))

func _wait(test: Callable) -> bool:
    var deadline := Time.get_ticks_msec()+13000
    while Time.get_ticks_msec() < deadline:
        if test.call():
            return true
        await process_frame
    return false

func _blocks() -> PackedByteArray:
    var blocks := PackedByteArray()
    blocks.resize(Storage.VOLUME)
    var random := RandomNumberGenerator.new()
    random.seed = 718993
    for i in blocks.size():
        blocks[i] = random.randi_range(0, 255)
    return blocks

func _wire() -> PackedByteArray:
    return Envelope.pack_native_files({"world.json": '{"version":3,"mode":0,"seed":12345}'.to_utf8_buffer(),
        "chunks/c.-1.0.chk": Storage._encode_cbt1(_blocks())})

func _run() -> void:
    args = OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 3 or not profile.begins_with("/tmp/cubo-lan-publish-qa.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    lan = root.get_node("Lan")
    lan.world_offered.connect(func(seed_value: int): offers.append(seed_value))
    lan.session_failed.connect(func(reason: String): refusals.append(reason))
    (root.get_multiplayer() as SceneMultiplayer).peer_packet.connect(func(_peer: int, frame: PackedByteArray):
        if Fragments.announced_size(frame) > 0:
            starts += 1)
    if args[0] == "host":
        await _host()
    else:
        await _guest()
    print("LAN_PUBLISH ", args[0], " ",checks-fails,"/",checks)
    quit(int(fails > 0 or checks < 4))

func _host() -> void:
    var wire := _wire()
    _check(wire.size() > 2*Fragments.FRAGMENT_BYTES, "multiple real CBT1 fragments")
    _check(LAN._unpack_published(wire) != null, "local bounded envelope shape")
    var offgrid := wire.duplicate()
    offgrid.encode_s32(Envelope.HEADER, 2147483647)
    _check(LAN._unpack_published(offgrid) == null, "out-of-world chunk coordinates refused")
    _check(lan.host(12346, int(args[1]),"127.0.0.1",3,true,PackedInt32Array(),{},{},wire)==ERR_INVALID_DATA, "seed mismatch never opens host")
    _check(lan.host(12345, int(args[1]),"127.0.0.1",3,false,PackedInt32Array(),{},{},wire)==ERR_INVALID_PARAMETER, "plaintext host refuses published base")
    if not _check(lan.host(12345, int(args[1]),"127.0.0.1",3,true,PackedInt32Array(),{},{},wire)==OK, "published TLS listener ready"):
        return
    var invite: String=lan.lan_invite()
    var opened: Dictionary=TLS.open_invite(invite)
    var bad_invite: String=TLS.mint_invite(lan._public_certificate).invite
    var revoked_invite: String=lan.lan_invite()
    var revoked: Dictionary=TLS.open_invite(revoked_invite)
    _write("bad.invite",bad_invite)
    _write("revoked.invite",revoked_invite)
    if not _check(await _wait(func(): return lan._publish_peer != 0), "issued candidate begins pending upload"):
        return
    # Session rule changed by the destination administrator while loading.
    lan._address_bans["127.0.0.1"] = true
    if not _check(await _wait(func(): return _exists("revoked")), "address rule update aborts in-progress admission"):
        return
    _check(lan._invite_bindings.get(String(revoked.secret).sha256_text()) == "" and lan.active_peer_ids().is_empty()
        and lan._publish_sender==null, "moderated participant never consumes invitation nor enters roster")
    lan._address_bans.clear()
    _write("good.invite",invite)
    if not _check(await _wait(func(): return _exists("denied") and _exists("received")), "guest finishes negative and positive runs"):
        return
    _check(opened.secret.sha256_text() in lan._invite_bindings and lan.active_peer_ids().size()==1, "one admitted authenticated guest")
    _check(lan.published_terrain_image().chunk_blocks(Vector2i(-1,0))==_blocks() and lan._publish_peer==0 and lan._publish_sender==null, "host immutable RAM image and stream released")
    _check(lan.commit_terrain_edit(Vector3i(-1,33,0),LAN.Ids.PLANKS), "native edit remains separate")
    _check(await _wait(func(): return _exists("edit")), "guest receives later native edit")
    lan.close()
    _write("done")

func _guest() -> void:
    if not _check(await _wait(func(): return _exists("bad.invite") and _exists("revoked.invite")), "test invites ready"):
        return
    _check(lan.join("127.0.0.1", int(args[1]),_read("bad.invite"))==OK, "connect with valid TLS certificate, unknown invitation")
    _check(await _wait(func(): return not refusals.is_empty()) and offers.is_empty() and starts==0 and lan.published_terrain_image()==null, "no snapshot bytes before invitation admission")
    _write("denied")
    _check(lan.join("127.0.0.1", int(args[1]),_read("revoked.invite"))==OK, "connect with second issued invitation")
    _check(await _wait(func(): return refusals.size()==2) and starts==1 and offers.is_empty()
        and lan.published_terrain_image()==null, "new destination rule produces no native offer after START")
    _write("revoked")
    _check(await _wait(func(): return _exists("good.invite")), "good invitation remains separate")
    _check(lan.join("127.0.0.1", int(args[1]),_read("good.invite"))==OK, "connect with issued invitation")
    _check(await _wait(func(): return not offers.is_empty()) and offers==[12345] and starts==2, "one fully transferred snapshot precedes native offer")
    var image: Variant = lan.published_terrain_image()
    _check(image != null and image.chunk_blocks(Vector2i(-1,0))==_blocks(), "guest receives exact terrain cells entirely in RAM")
    _write("received")
    _check(await _wait(func(): return lan.terrain_snapshot()==PackedInt32Array([-1,33,0,LAN.Ids.PLANKS])), "later reliable edit applied after base")
    _write("edit")
    _check(await _wait(func(): return _exists("done")), "host closes room normally")
    lan.close()
