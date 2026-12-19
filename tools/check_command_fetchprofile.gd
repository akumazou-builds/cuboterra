extends SceneTree
## Offline Godot QA: all accepted live-chat calls go to a deterministic per-fixture service.
const Ids = preload("res://scripts/core/ids.gd")
const Profile = preload("res://scripts/systems/command_fetch_profile.gd")
const UID := "0123456789abcdef0123456789abcdef"
const DASHED := "01234567-89AB-CDEF-0123-456789ABCDEF"
const PRIVATE_FIELD := "QA_DO_NOT_DISPLAY"

class LookupStub:
    extends Node
    signal completed(status: int, profile_name: String, uuid: String)
    var calls: Array[PackedStringArray] = []
    var cancels := 0
    func begin(args: PackedStringArray) -> Error:
        if Profile.parse_lookup(args).is_empty():
            return ERR_INVALID_PARAMETER
        calls.append(args.duplicate())
        return OK
    func cancel() -> void:
        cancels += 1

var checks := 0
var failures := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)

func _interpret(key: Dictionary, code: int, data: String, status := HTTPRequest.RESULT_SUCCESS) -> Dictionary:
    return Profile.interpret_response(key, status, code, data.to_utf8_buffer())

func _service() -> void:
    var direct := Profile.parse_lookup(PackedStringArray(["name", "Test_User7"]))
    _check(direct.get("url") == Profile.NAME_ENDPOINT + "Test_User7", "valid Java name stays on pinned official name path")
    var by_id := Profile.parse_lookup(PackedStringArray(["id", DASHED]))
    _check(by_id.get("key") == UID and by_id.get("url") == Profile.UUID_ENDPOINT + UID,
        "UUID normalized and pinned to official UUID path")
    for args in [[], ["name"], ["name", "ab"], ["name", "a".repeat(17)], ["name", "élo"],
        ["name", "x?y"], ["name", "A%2FB"], ["name", "a/b"], ["name", "abc", "extra"],
        ["name", "@s"], ["name", "abc\n"], ["id", "01234567_89ab-cdef-0123-456789abcdef"],
        ["id", "z".repeat(32)], ["id", "0".repeat(31)], ["id", "https://example.invalid"], ["url", "abc"]]:
        _check(Profile.parse_lookup(PackedStringArray(args)).is_empty(), "offline parser rejects " + str(args).c_escape())
    var service := Profile.new()
    root.add_child(service)
    _check(service.begin(PackedStringArray(["name", "abc/def"])) == ERR_INVALID_PARAMETER and service.get_child_count() == 0,
        "invalid begin never creates HTTPRequest")
    service.free()
    var profile := {"id": DASHED, "name": "Test_User7", "properties": [{"name": "textures", "value": PRIVATE_FIELD}],
        "other": PRIVATE_FIELD}
    var serialized := JSON.stringify(profile)
    var expected := {"status": OK, "name": "Test_User7", "uuid": UID}
    _check(_interpret(direct, 200, serialized) == expected and _interpret(by_id, 200, serialized) == expected,
        "successful response can expose only name and canonical UUID, not other fields")
    _check(_interpret(direct, 200, serialized.replace("Test_User7", "Test_User8"))["status"] == ERR_INVALID_DATA
        and _interpret(by_id, 200, serialized.replace(DASHED, "1".repeat(32)))["status"] == ERR_INVALID_DATA,
        "response identity must match requested name or UUID")
    _check(_interpret(direct, 200, "{broken")[ "status"] == ERR_INVALID_DATA
        and _interpret(direct, 200, JSON.stringify([profile]))["status"] == ERR_INVALID_DATA
        and _interpret(direct, 200, JSON.stringify({"id":2, "name": "Test_User7"}))["status"] == ERR_INVALID_DATA,
        "malformed JSON, wrong container, and wrong types never produce identity")
    _check(_interpret(direct, 200, " ".repeat(Profile.BODY_LIMIT + 1))["status"] == ERR_INVALID_DATA,
        "oversize body rejected")
    _check(_interpret(direct, 204, "")["status"] == ERR_DOES_NOT_EXIST and _interpret(by_id, 404, "")["status"] == ERR_DOES_NOT_EXIST,
        "official no-result status codes map to no profile")
    _check(_interpret(direct, 301, serialized)["status"] != OK and _interpret(direct, 500, serialized)["status"] != OK
        and _interpret(direct, 200, serialized, HTTPRequest.RESULT_TIMEOUT)["status"] == ERR_TIMEOUT,
        "no identity returned for redirect, server error, or timeout")

func _submit(chat: Node, text: String) -> void:
    if not chat.visible:
        chat.open(text)
    chat.input.text = text
    chat.input.text_submitted.emit(text)

func _attach_stub(chat: Node) -> LookupStub:
    var stub := LookupStub.new()
    chat.add_child(stub)
    chat._profile_lookup = stub
    stub.completed.connect(chat._on_fetch_profile_completed)
    return stub

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/cuboterra-profile-qa.") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    _service()
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA public identity (offline)", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 40000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started"):
            break
        await process_frame
    if not is_instance_valid(current_scene) or not current_scene.get("started"):
        quit(2)
        return
    var game := current_scene
    var chat: Node = game.chat
    var stub := _attach_stub(chat)
    var original := FileAccess.get_file_as_bytes(saves.world_path(id).path_join("world.json"))
    var help: String = chat._command("help fetchprofile")
    _check("/fetchprofile" in help, "command has real in-game help")
    var check_automated: String = chat._command("fetchprofile name Test_User7")
    var check_nested: String = chat._command("fetchprofile name Test_User7", 1)
    _check(stub.calls.is_empty() and not check_automated.is_empty() and not check_nested.is_empty(),
        "automation and nested dispatcher cannot call external lookup")
    for invalid in ["/fetchprofile", "/fetchprofile name @s", "/fetchprofile name abc/def",
        "/fetchprofile id 1234", "/fetchprofile id " + UID + " extra"]:
        _submit(chat, invalid)
        if not is_instance_valid(stub) or stub.is_queued_for_deletion():
            stub = _attach_stub(chat)
        _check(stub.calls.is_empty(), "invalid user submission never calls lookup: " + invalid)
    game._lan_mode = true
    _submit(chat, "/fetchprofile name Test_User7")
    _check(stub.calls.is_empty(), "LAN does not call lookup")
    game._lan_mode = false
    if not is_instance_valid(stub) or stub.is_queued_for_deletion():
        stub = _attach_stub(chat)
    game.spectator = true
    _submit(chat, "/fetchprofile name Test_User7")
    _check(stub.calls.is_empty(), "spectator does not call lookup")
    game.spectator = false
    if not is_instance_valid(stub) or stub.is_queued_for_deletion():
        stub = _attach_stub(chat)
    game.hunger_games = true
    _submit(chat, "/fetchprofile name Test_User7")
    _check(stub.calls.is_empty(), "Hunger Games cannot call lookup")
    game.hunger_games = false
    chat.close()
    chat.input.text_submitted.emit("/fetchprofile name Test_User7")
    _check(stub.calls.is_empty(), "invisible command input cannot call lookup")
    _submit(chat, "/minecraft:fetchprofile name Test_User7")
    _check(stub.calls.size() == 1 and stub.calls[0] == PackedStringArray(["name", "Test_User7"]) and chat.visible,
        "explicit namespaced chat command alone reaches injected lookup")
    stub.completed.emit(OK, "Test_User7", UID)
    var transcript: String = chat._log.get_parsed_text()
    _check("Test_User7" in transcript and ("01234567" in transcript) and not PRIVATE_FIELD in transcript
        and not "https://" in transcript, "completed lookup shows display name and UUID, not URL or properties")
    _check(not "/minecraft:fetchprofile name Test_User7" in chat._history, "lookup identifier is excluded from arrow-key history")
    stub.completed.emit(ERR_DOES_NOT_EXIST, "", "")
    _check("not found" in chat._log.get_parsed_text().to_lower(), "missing profile is explained without narrowing to fabricated identity")
    chat.close()
    stub.completed.emit(OK, "LateResult", UID)
    _check(stub.cancels > 0 and not "LateResult" in chat._log.get_parsed_text(),
        "closing chat cancels lookup and ignores a late reply")
    _check(FileAccess.get_file_as_bytes(saves.world_path(id).path_join("world.json")) == original,
        "profile lookup does not persist local identity data or world changes")
    root.get_node("Sfx").stop_playback()
    print("FETCHPROFILE_QA ", checks - failures, "/", checks)
    quit(int(failures > 0))
