extends SceneTree

const Fragments = preload("res://scripts/core/terrain_snapshot_fragments.gd")
const Envelope = preload("res://scripts/core/terrain_snapshot_envelope.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
var passed := 0
var tested := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    tested += 1
    passed += int(ok)
    print("PASS " if ok else "FAIL ", label)

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME")
    if not profile.begins_with("/tmp/snapshot-qa-") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var files := {"world.json": '{"version":3,"mode":0,"seed":-78}'.to_utf8_buffer()}
    var terrain := PackedByteArray()
    terrain.resize(Storage.VOLUME)
    var random := RandomNumberGenerator.new()
    random.seed = 817
    for i in terrain.size():
        terrain[i] = random.randi_range(0, 255)
    files["chunks/c.-1.0.chk"] = Storage._encode_cbt1(terrain)
    var envelope := Envelope.pack_native_files(files)
    _check(envelope.size() > Fragments.FRAGMENT_BYTES * 2, "actual deterministic multi-frame terrain envelope")
    var sender := Fragments.Sender.new()
    var receiver := Fragments.Receiver.new()
    _check(not sender.begin(0, envelope) and not sender.begin(4, PackedByteArray()), "send start validates ID and size")
    _check(sender.begin(8, envelope) and not sender.begin(8, envelope), "only one sender window")
    var start := sender.next_frame()
    var bad := start.duplicate()
    bad.encode_u32(9, Envelope.MAX_BYTES + 1)
    _check(Fragments.announced_size(bad) == 0 and Fragments.announced_size(start) == envelope.size(), "preflight exposes bounded reservation before allocation")
    _check(not receiver.accept(bad) and receiver.accept(start), "receiver bounds allocation and accepts actual start")
    _check(not receiver.accept(start) and sender.next_frame().is_empty() and receiver.take_complete().is_empty(),
        "start and pending ACK prevent a second window or partial output")
    var start_ack := receiver.take_ack()
    bad = start_ack.duplicate()
    bad.encode_u32(5, 9)
    _check(not sender.accept_ack(bad) and sender.accept_ack(start_ack) and receiver.take_ack().is_empty(),
        "ACK must match live transfer and is consumed once")
    var frame := sender.next_frame()
    bad = frame.duplicate()
    bad.encode_u32(9, 4096)
    _check(not receiver.accept(bad) and not receiver.accept(frame.slice(0, frame.size() - 1)),
        "out-of-order and short full-size fragment rejected")
    _check(receiver.accept(frame) and not receiver.accept(frame), "first fragment only once")
    var ack := receiver.take_ack()
    _check(sender.accept_ack(ack) and not sender.accept_ack(ack) and not receiver.accept(frame), "no repeated ACK or fragment")
    var windows := 1
    var all_frames_valid := true
    while not sender.completed() and windows < 3000:
        frame = sender.next_frame()
        if frame.is_empty() or not receiver.accept(frame) or frame.size() > Fragments.MAX_FRAME_BYTES:
            all_frames_valid = false
            break
        ack = receiver.take_ack()
        if not sender.accept_ack(ack):
            all_frames_valid = false
            break
        windows += 1
    var payload := receiver.take_complete()
    _check(all_frames_valid and windows > 2 and sender.completed() and payload == envelope,
        "bounded sequential windows reconstruct the full native envelope")
    var image = Envelope.unpack_terrain(payload)
    _check(image != null and image.chunk_blocks(Vector2i(-1, 0)) == terrain,
        "reconstructed terrain is decoded naturally without disk")
    _check(receiver.take_complete().is_empty() and receiver.accept(start), "completion consumes receiver output and slot")
    receiver.abort()
    sender.abort()
    _check(receiver.take_ack().is_empty() and receiver.take_complete().is_empty() and sender.begin(9, envelope),
        "abort drops pending state and allows another session")
    print("TERRAIN FRAGMENT CHECKS %d/%d" % [passed, tested])
    quit(int(passed != tested))
