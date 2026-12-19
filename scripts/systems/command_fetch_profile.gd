extends Node
## User-initiated lookup of public Minecraft Java profile identity. Never accepts a URL.
signal completed(status: int, profile_name: String, uuid: String)

const NAME_ENDPOINT := "https://api.mojang.com/users/profiles/minecraft/"
const UUID_ENDPOINT := "https://sessionserver.mojang.com/session/minecraft/profile/"
const BODY_LIMIT := 16 * 1024
const TIMEOUT_SECONDS := 8.0
const REQUEST_INTERVAL_MS := 2000

var _http: HTTPRequest
var _pending := {}
static var _last_attempt_ms := -REQUEST_INTERVAL_MS


## Exactly one invocation per explicit command. No polling, redirects, auth, or persistence.
func begin(args: PackedStringArray) -> Error:
    var lookup := parse_lookup(args)
    if lookup.is_empty():
        return ERR_INVALID_PARAMETER
    if not is_inside_tree() or is_queued_for_deletion():
        return ERR_UNCONFIGURED
    var now := Time.get_ticks_msec()
    if not _pending.is_empty() or now - _last_attempt_ms < REQUEST_INTERVAL_MS:
        return ERR_BUSY
    var request := HTTPRequest.new()
    request.body_size_limit = BODY_LIMIT
    request.timeout = TIMEOUT_SECONDS
    request.max_redirects = 0
    request.accept_gzip = false
    request.set_tls_options(TLSOptions.client())
    request.request_completed.connect(_on_request_completed.bind(request))
    _http = request
    add_child(request)
    _pending = lookup
    _last_attempt_ms = now
    var status := request.request(lookup["url"], PackedStringArray(["Accept: application/json"]), HTTPClient.METHOD_GET)
    if status != OK:
        cancel()
    return status


func _exit_tree() -> void:
    cancel()


func cancel() -> void:
    _pending.clear()
    var request := _http
    _http = null
    if is_instance_valid(request):
        request.request_completed.disconnect(_on_request_completed.bind(request))
        request.cancel_request()
        request.queue_free()


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray,
        body: PackedByteArray, request: HTTPRequest) -> void:
    if request != _http or _pending.is_empty() or not is_inside_tree() or is_queued_for_deletion():
        return
    var lookup := _pending
    _pending = {}
    _http = null
    request.queue_free()
    var profile := interpret_response(lookup, result, response_code, body)
    completed.emit(profile["status"], profile["name"], profile["uuid"])


static func valid_name(value: String) -> bool:
    if value.length() < 3 or value.length() > 16:
        return false
    for c: String in value:
        if c not in "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_":
            return false
    return true


## Return canonical lowercase, dashless UUID or an empty string.
static func normalize_uuid(value: String) -> String:
    if value.length() == 36:
        for index: int in [8, 13, 18, 23]:
            if value[index] != "-":
                return ""
        value = value.replace("-", "")
    if value.length() != 32:
        return ""
    value = value.to_lower()
    for c: String in value:
        if c not in "0123456789abcdef":
            return ""
    return value


static func parse_lookup(args: PackedStringArray) -> Dictionary:
    if args.size() != 2:
        return {}
    match args[0]:
        "name":
            if valid_name(args[1]):
                return {"kind": "name", "key": args[1], "url": NAME_ENDPOINT + args[1]}
        "id":
            var uuid := normalize_uuid(args[1])
            if not uuid.is_empty():
                return {"kind": "id", "key": uuid, "url": UUID_ENDPOINT + uuid}
    return {}


static func interpret_response(lookup: Dictionary, result: int, code: int, body: PackedByteArray) -> Dictionary:
    var outcome := {"status": ERR_CONNECTION_ERROR, "name": "", "uuid": ""}
    if result != HTTPRequest.RESULT_SUCCESS:
        if result == HTTPRequest.RESULT_TIMEOUT:
            outcome["status"] = ERR_TIMEOUT
        elif result in [HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED, HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED]:
            outcome["status"] = ERR_INVALID_DATA
        return outcome
    if code in [204, 404]:
        outcome["status"] = ERR_DOES_NOT_EXIST
        return outcome
    if code != 200:
        return outcome
    outcome["status"] = ERR_INVALID_DATA
    if body.is_empty() or body.size() > BODY_LIMIT:
        return outcome
    var json := JSON.new()
    var content := body.get_string_from_utf8()
    if content.to_utf8_buffer() != body or json.parse(content) != OK or not json.data is Dictionary:
        return outcome
    var fields: Dictionary = json.data
    if not fields.get("name") is String or not fields.get("id") is String:
        return outcome
    var name: String = fields["name"]
    var uuid := normalize_uuid(fields["id"])
    if not valid_name(name) or uuid.is_empty():
        return outcome
    match lookup.get("kind", ""):
        "name":
            if name.nocasecmp_to(lookup["key"]) != 0:
                return outcome
        "id":
            if uuid != lookup["key"]:
                return outcome
        _:
            return outcome
    return {"status": OK, "name": name, "uuid": uuid}
