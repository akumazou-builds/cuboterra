extends RefCounted
## Vitória de Ferrúm por Galeria Ferruginosa, no mesmo manifesto do mundo. Sem item ou estado de combate salvo.
## region_id aceita Vector2i ou a chave canônica JSON "x,z".

const META_KEY := "ferrum"
const Regional = preload("res://scripts/core/regional_boss_progress.gd")


static func is_defeated(meta: Dictionary, region_id: Variant) -> bool:
    return Regional.is_defeated(meta, META_KEY, region_id)


static func record_victory(meta: Dictionary, region_id: Variant) -> bool:
    return Regional.record_victory(meta, META_KEY, region_id)
