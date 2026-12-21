extends RefCounted
## Vitória regional de chefe. Cada chefe mantém sua própria chave no manifesto.


static func _region_key(region_id: Variant) -> String:
    if region_id is Vector2i:
        return "%d,%d" % [region_id.x, region_id.y]
    return canonical_key(region_id)


## Chaves já gravadas no manifesto só podem ser texto canônico.
static func canonical_key(region_id: Variant) -> String:
    if not (region_id is String or region_id is StringName):
        return ""
    var key := String(region_id)
    if key.length() < 3 or key.length() > 23:
        return ""
    var parts := key.split(",")
    if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
        return ""
    var x := parts[0].to_int()
    var z := parts[1].to_int()
    if x < -2147483648 or x > 2147483647 or z < -2147483648 or z > 2147483647:
        return ""
    return key if key == "%d,%d" % [x, z] else ""


static func _defeated(value: Variant) -> bool:
    return typeof(value) == TYPE_BOOL and value == true


static func is_defeated(meta: Dictionary, meta_key: String, region_id: Variant) -> bool:
    var key := _region_key(region_id)
    var states: Variant = meta.get(meta_key)
    return not key.is_empty() and states is Dictionary and _defeated(states.get(key))


## True só na primeira vitória desta região. O chamador grava o manifesto.
static func record_victory(meta: Dictionary, meta_key: String, region_id: Variant) -> bool:
    var key := _region_key(region_id)
    if key.is_empty():
        return false
    var raw: Variant = meta.get(meta_key)
    var states: Dictionary = raw if raw is Dictionary else {}
    if _defeated(states.get(key)):
        return false
    states[key] = true
    meta[meta_key] = states
    return true
