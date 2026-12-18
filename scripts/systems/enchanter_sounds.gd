extends RefCounted
## Interface de inspeção e prévia para os três diálogos.
const Cues = preload("res://scripts/audio/elenco_cues.gd")


static func clip(kind: String) -> AudioStreamWAV:
    return Cues.render(kind + "_talk") if kind in ["cleric", "mage", "witch"] else null
