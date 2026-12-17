extends RefCounted
## Odran pertence à única região onde o ritual foi armado.
## O chamador salva o manifesto; a vitória não concede ou consome itens.
const Ritual = preload("res://scripts/core/odran_ritual_progress.gd")
const META_KEY := "odran_victory"


## A chave tem de ser a mesma região canônica do ritual. Ler uma vitória
## gravada não recalcula as seis concessões; elas são exigidas no registro.
static func victory_region(meta: Dictionary) -> String:
    var region := Ritual.armed_region(meta)
    var stored: Variant = meta.get(META_KEY)
    if not region.is_empty() and (stored is String or stored is StringName) and String(stored) == region:
        return region
    return ""


static func is_defeated(meta: Dictionary, region: Vector2i) -> bool:
    return victory_region(meta) == "%d,%d" % [region.x, region.y]


## True só na primeira vitória válida, com as seis concessões na mesma região.
static func record_victory(meta: Dictionary, region: Vector2i) -> bool:
    if not victory_region(meta).is_empty() or not Ritual.is_armed(meta, region):
        return false
    meta[META_KEY] = Ritual.armed_region(meta)
    return true
