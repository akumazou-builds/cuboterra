extends RefCounted
## Efeitos originais do Cuboterra, sintetizados sem gravações externas.
## Voz sem palavras do mago, resposta de cristal do Vitral e água/madeira do Barão.
## PCM mono para áudio posicional. O banco reaproveita cada recurso pronto.

const SAMPLE_RATE := 22050
const _LENGTHS := {
    "mage_talk": 0.64,
    "vitral_deflect": 0.23,
    "vitral_warn": 0.74,
    "vitral_impact": 0.39,
    "vitral_break": 0.79,
    "barao_deflect": 0.24,
    "barao_warn": 0.73,
    "barao_impact": 0.63,
    "barao_break": 0.82,
}
static var _bank: Dictionary[String, AudioStreamWAV] = {}


static func clips() -> PackedStringArray:
    return PackedStringArray(_LENGTHS.keys())


static func render(clip: String) -> AudioStreamWAV:
    if not _LENGTHS.has(clip):
        return null
    if _bank.has(clip):
        return _bank[clip]
    var duration: float = _LENGTHS[clip]
    var count := roundi(duration * SAMPLE_RATE)
    var data := PackedByteArray()
    data.resize(count * 2)
    var rng := RandomNumberGenerator.new()
    rng.seed = int(clip.hash()) ^ 0x2ad1b
    var bass := 0.0
    var mid := 0.0
    for i in range(count):
        var t := float(i) / SAMPLE_RATE
        var white := rng.randf_range(-1.0, 1.0)
        bass = lerpf(bass, white, 0.034)
        mid = lerpf(mid, white, 0.15)
        var dry := _sample(clip, t, bass, mid - bass, white - mid)
        var fade := smoothstep(0.0, 0.004, t) * smoothstep(0.0, 0.048, duration - t)
        data.encode_s16(i * 2, roundi(tanh(dry * 1.10) * 27100.0 * fade))
    var stream := AudioStreamWAV.new()
    stream.mix_rate = SAMPLE_RATE
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.stereo = false
    stream.data = data
    _bank[clip] = stream
    return stream


static func _sample(clip: String, t: float, bass: float, band: float, air: float) -> float:
    match clip:
        "mage_talk":
            return 0.52 * _syllable(t - 0.018, 0.23, 132.0, 77.0, 0.39) \
                + 0.48 * _syllable(t - 0.237, 0.34, 161.0, -111.0, 0.52) \
                + 0.10 * band * _swell(t - 0.031, 0.51)
        "vitral_deflect":
            return 0.44 * _glass(t - 0.001, 1031.0, 25.0) \
                + 0.23 * _glass(t - 0.024, 1583.0, 30.0) + 0.19 * air * _decay(t, 101.0)
        "vitral_warn":
            return 0.24 * _glass(t - 0.012, 482.0, 8.4) + 0.25 * _glass(t - 0.143, 685.0, 8.6) \
                + 0.24 * _glass(t - 0.302, 941.0, 7.6) + 0.29 * _glass(t - 0.472, 1241.0, 10.2) \
                + 0.17 * air * _swell(t - 0.268, 0.42)
        "vitral_impact":
            return (0.48 * air + 0.38 * band) * _decay(t, 33.0) \
                + 0.34 * _glass(t, 807.0, 16.5) + 0.23 * _glass(t - 0.029, 1249.0, 21.5) \
                + 0.14 * _glass(t - 0.121, 558.0, 14.2)
        "vitral_break":
            return 0.28 * _thump(t, 132.0, 10.3) + 0.30 * _glass(t, 1017.0, 8.0) \
                + 0.24 * _glass(t - 0.111, 749.0, 8.0) + 0.19 * _glass(t - 0.246, 572.0, 9.0) \
                + 0.16 * _glass(t - 0.405, 426.0, 7.0) \
                + air * (0.43 * _decay(t, 28.0) + 0.22 * _decay(t - 0.177, 19.0))
        "barao_deflect":
            return 0.49 * _thump(t, 147.0, 29.0) + 0.18 * _thump(t - 0.016, 241.0, 37.0) \
                + (0.46 * band + 0.18 * air) * _decay(t, 61.0)
        "barao_warn":
            return 0.46 * _swell(t - 0.008, 0.68) * (bass + 0.46 * band + 0.15 * air) \
                + 0.22 * _swell(t - 0.019, 0.67) * sin(TAU * (55.0 * t + 52.0 * t * t) + 0.31 * sin(t * 90.0)) \
                + 0.15 * _bubble(t - 0.187, 102.0, 220.0) + 0.16 * _bubble(t - 0.416, 129.0, 294.0)
        "barao_impact":
            return 0.57 * _thump(t, 85.0, 13.2) + (0.92 * bass + 0.61 * band + 0.38 * air) * _decay(t, 6.8) \
                + 0.24 * _bubble(t - 0.074, 89.0, 280.0) + 0.19 * _bubble(t - 0.179, 128.0, 190.0) \
                + 0.16 * _bubble(t - 0.347, 96.0, 173.0)
        "barao_break":
            return 0.43 * _thump(t, 103.0, 8.7) + 0.25 * _thump(t - 0.113, 159.0, 13.7) \
                + (0.52 * bass + 0.37 * band + 0.09 * air) * _decay(t, 4.5) \
                + 0.22 * _bubble(t - 0.242, 87.0, 171.0) + 0.13 * _bubble(t - 0.482, 61.0, 143.0)
    return 0.0


static func _decay(t: float, damp: float) -> float:
    return exp(-damp * t) if t >= 0.0 else 0.0


static func _swell(t: float, length: float) -> float:
    if t < 0.0 or t >= length:
        return 0.0
    return smoothstep(0.0, 0.24 * length, t) * smoothstep(0.0, 0.39 * length, length - t)


static func _syllable(t: float, length: float, pitch: float, glide: float, open: float) -> float:
    if t < 0.0 or t >= length:
        return 0.0
    var phase := TAU * (pitch * t + 0.5 * glide * t * t) + 0.16 * sin(t * 37.0)
    var voice := 0.61 * sin(phase) + 0.25 * sin(phase * 2.0 + 0.32) + open * 0.40 * sin(phase * 3.0)
    voice += (1.0 - open) * 0.33 * sin(phase * 5.0 + 0.45 * sin(t * 17.0))
    return voice * _swell(t, length)


static func _glass(t: float, hz: float, damp: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * hz * t
    return smoothstep(0.0, 0.006, t) * _decay(t, damp) * (sin(phase) \
        + 0.41 * sin(phase * 2.31) * _decay(t, 12.0) + 0.22 * sin(phase * 3.73) * _decay(t, 21.0))


static func _thump(t: float, pitch: float, damp: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * (pitch * t + 0.64 * (1.0 - exp(-t * 48.0)))
    return smoothstep(0.0, 0.003, t) * _decay(t, damp) * (sin(phase) + 0.30 * sin(phase * 2.83))


static func _bubble(t: float, pitch: float, slope: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * (pitch * t + 0.5 * slope * t * t)
    return smoothstep(0.0, 0.011, t) * _decay(t, 13.0) * (sin(phase) + 0.22 * sin(phase * 2.43))
