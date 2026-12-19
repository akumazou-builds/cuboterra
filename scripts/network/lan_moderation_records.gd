extends RefCounted
## Host-only persisted schema. Public receipts are not derived from identity.
const MAX_BANS := 64
const MAX_SERIAL := 2147483647
const MAX_BYTES := 16384
const MAX_ALLOWED := 64
const FILE := "lan_moderation_v1.json"


static func empty() -> Dictionary:
    return {"next": 1, "records": {}}


static func normalize(state: Variant) -> Variant:
    if not state is Dictionary or not state.has("next") or not state.has("records") \
            or (state.size() != 2 and (state.size() != 3 or not state.has("allow"))):
        return null
    var next: Variant = state.get("next")
    var records: Variant = state.get("records")
    if not _whole(next, 1, MAX_SERIAL) or not records is Dictionary or records.size() > MAX_BANS:
        return null
    var checked := {}
    var seen := {}
    for association: Variant in records:
        if not association is String or not _association_valid(association):
            return null
        var serial: Variant = records[association]
        if not _whole(serial, 1, int(next) - 1) or seen.has(int(serial)):
            return null
        checked[association] = int(serial)
        seen[int(serial)] = true
    var result := {"next": int(next), "records": checked}
    if state.has("allow"):
        var allow: Variant = state["allow"]
        if not allow is Dictionary or allow.size() != 3 or not allow.get("enabled") is bool \
                or not _whole(allow.get("next"), 1, MAX_SERIAL) or not allow.get("entries") is Dictionary \
                or allow["entries"].size() > MAX_ALLOWED:
            return null
        var allowed := {}
        seen.clear()
        for key: Variant in allow["entries"]:
            var id: Variant = allow["entries"][key]
            if not key is String or not _association_valid(key) \
                    or not _whole(id, 1, int(allow["next"]) - 1) or seen.has(int(id)):
                return null
            allowed[key] = int(id)
            seen[int(id)] = true
        result["allow"] = {"enabled": allow["enabled"], "next": int(allow["next"]), "entries": allowed}
    return result


static func allow_state(state: Dictionary) -> Dictionary:
    return state.get("allow", {"enabled": false, "next": 1, "entries": {}})


static func allow_receipt(serial: int) -> String:
    return "allow-%06d" % serial


static func allow_serial(receipt_id: String) -> int:
    if not receipt_id.begins_with("allow-"):
        return 0
    return serial_for("ban-" + receipt_id.substr(6))


static func _whole(raw: Variant, minimum: int, maximum: int) -> bool:
    return (raw is int or raw is float) and is_finite(float(raw)) and float(raw) == floorf(float(raw)) and raw >= minimum and raw <= maximum


static func _association_valid(value: String) -> bool:
    if value.length() != 64:
        return false
    for c in value:
        if not c in "0123456789abcdef":
            return false
    return true


static func receipt(serial: int) -> String:
    return "ban-%06d" % serial


static func serial_for(receipt_id: String) -> int:
    if not receipt_id.begins_with("ban-") or receipt_id.length() > 14:
        return 0
    var digits := receipt_id.substr(4)
    if digits.length() < 6:
        return 0
    for c in digits:
        if not c in "0123456789":
            return 0
    var candidate := int(digits)
    return candidate if candidate > 0 and candidate <= MAX_SERIAL and receipt(candidate) == receipt_id else 0
