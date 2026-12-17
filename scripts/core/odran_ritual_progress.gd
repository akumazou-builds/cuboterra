extends RefCounted
## O ritual reconhece concessões naturais no manifesto, não itens na mochila.
## Ordem fixa dos bits: Brocaço, Dona Brota, Vitral, Barão, Ferrúm, Ardelume.
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Brota = preload("res://scripts/core/dona_brota_reward.gd")
const Vitral = preload("res://scripts/core/vitral_reward.gd")
const Barao = preload("res://scripts/core/barao_reward.gd")
const Ferrum = preload("res://scripts/core/ferrum_reward.gd")
const Ardelume = preload("res://scripts/core/ardelume_reward.gd")
const UniqueReward = preload("res://scripts/core/unique_boss_reward.gd")

const META_KEY := "odran_ritual"
const FULL_MASK := (1 << 6) - 1
const _CLAIM_KEYS := [Brota.META_KEY, Vitral.META_KEY, Barao.META_KEY, Ferrum.META_KEY, Ardelume.META_KEY]


static func _key(region: Vector2i) -> String:
    return "%d,%d" % [region.x, region.y]


static func _canonical_key(raw: Variant) -> String:
    if not (raw is String or raw is StringName):
        return ""
    var key := String(raw)
    if key.length() < 3 or key.length() > 23:
        return ""
    var parts := key.split(",")
    if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
        return ""
    var x := parts[0].to_int()
    var z := parts[1].to_int()
    if x < -2147483648 or x > 2147483647 or z < -2147483648 or z > 2147483647:
        return ""
    return key if key == _key(Vector2i(x, z)) else ""


static func _has_mine_claim(meta: Dictionary) -> bool:
    var entries: Variant = meta.get(Brocaco.META_KEY)
    if not entries is Dictionary:
        return false
    for region: Variant in entries:
        var state: Variant = entries[region]
        if (state is String or state is StringName) and String(state) == Brocaco.CLAIMED:
            if not _canonical_key(region).is_empty():
                return true
    return false


static func mask(meta: Dictionary) -> int:
    var result := int(_has_mine_claim(meta))
    for i in _CLAIM_KEYS.size():
        if UniqueReward.is_claimed(meta, _CLAIM_KEYS[i]):
            result |= 1 << (i + 1)
    return result


static func is_ready(meta: Dictionary) -> bool:
    return mask(meta) == FULL_MASK


## Identifica o registro canônico. O acesso efetivo ainda verifica os seis bits.
static func armed_region(meta: Dictionary) -> String:
    return _canonical_key(meta.get(META_KEY))


static func is_armed(meta: Dictionary, region: Vector2i) -> bool:
    return armed_region(meta) == _key(region) and is_ready(meta)


## Instala uma única região neste mundo. Nada é consumido ou concedido aqui.
static func arm(meta: Dictionary, region: Vector2i) -> bool:
    if not armed_region(meta).is_empty() or not is_ready(meta):
        return false
    meta[META_KEY] = _key(region)
    return true
