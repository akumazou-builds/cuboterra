extends RefCounted
## Bancos separados para não sintetizar nada em `_process` nem tocar áudio no escuro.
const A = preload("res://scripts/audio/elenco_cues_a.gd")
const B = preload("res://scripts/audio/elenco_cues_b.gd")
const C = preload("res://scripts/audio/elenco_cues_c.gd")


static func render(clip: String) -> AudioStreamWAV:
    if clip.begins_with("brocaco_") or clip.begins_with("dona_brota_") or clip == "cleric_talk":
        return A.render(clip)
    if clip.begins_with("vitral_") or clip.begins_with("barao_") or clip == "mage_talk":
        return B.render(clip)
    if clip.begins_with("ferrum_") or clip.begins_with("ardelume_") or clip.begins_with("odran_") or clip == "witch_talk":
        return C.render(clip)
    return null
