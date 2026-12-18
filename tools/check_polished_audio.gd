extends SceneTree
## Identidade, limites PCM, silêncio fora do alcance e cache no pool 3D real.
const Cues = preload("res://scripts/audio/elenco_cues.gd")
const A = preload("res://scripts/audio/elenco_cues_a.gd")
const B = preload("res://scripts/audio/elenco_cues_b.gd")
const C = preload("res://scripts/audio/elenco_cues_c.gd")
const EnchanterSounds = preload("res://scripts/systems/enchanter_sounds.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr("FAIL ", label)


func _run() -> void:
    var camera := Camera3D.new()
    root.add_child(camera)
    camera.make_current()
    await process_frame
    var sfx := root.get_node("Sfx")
    var keys: Array = A.LENGTHS.keys() + Array(B.clips()) + Array(C.clips())
    _check(keys.size() == 30, "trinta cues dos NPCs e chefes")
    var fingerprints: Dictionary = {}
    for key: String in keys:
        sfx.play_effect_at(key, Vector3(80,0,0), 481, -8.0, 1.0, 12.0)
        _check(not sfx._streams.has(key), key + " fora do raio não gera PCM")
        sfx.play_effect_at(key, Vector3(0,0,-2), 481, -8.0, 1.0, 12.0)
        var original := Cues.render(key)
        _check(original != null and sfx._streams.get(key) == original, key + " sintetiza e reutiliza o recurso")
        if original == null:
            continue
        var voice: AudioStreamPlayer3D = null
        for candidate: AudioStreamPlayer3D in sfx._animal_emitters:
            if candidate.get_meta("source_id", 0) == 481:
                voice = candidate
                break
        _check(voice != null and voice.stream == original and voice.bus == &"SFX" and voice.max_distance == 12.0,
            key + " passa pelo pool espacial e o barramento SFX")
        _check(not original.stereo and original.format == AudioStreamWAV.FORMAT_16_BITS and
            original.mix_rate == 22050 and original.loop_mode == AudioStreamWAV.LOOP_DISABLED and
            original.get_length() > .1 and original.get_length() < 1.65, key + " formato e duração")
        var waveform := original.data
        var peak := 0
        for i in range(0,waveform.size(),2):
            peak = maxi(peak,absi(waveform.decode_s16(i)))
        _check(peak > 1500 and peak < 31000, key + " presente e sem saturação")
        _check(abs(waveform.decode_s16(0)) <= 100 and abs(waveform.decode_s16(waveform.size()-2)) <= 100,
            key + " sem degrau nas pontas")
        fingerprints[hash(waveform)] = true
    _check(fingerprints.size() == keys.size(), "cada cue tem timbre próprio")
    for npc: String in ["cleric","mage","witch"]:
        _check(EnchanterSounds.clip(npc) == sfx._streams.get(npc+"_talk"), npc + " usa a saudação do elenco")
    _check(Cues.render("unknown_type") == null, "ausente não gera áudio")
    sfx.stop_playback()
    camera.queue_free()
    print("Elenco e áudio espacial: %d verificações, %d falhas" % [checks,failures])
    quit(int(failures > 0))
