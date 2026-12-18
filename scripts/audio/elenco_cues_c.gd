extends RefCounted
## Efeitos originais procedurais do Cuboterra: cacos, eco e vocalização sem fala.
## Mono para posição real no mapa; nenhuma gravação, melodia ou voz externa.
## O consumidor reaproveita o recurso; nenhum custo de síntese a cada impacto.
const SAMPLE_RATE := 22050
const _LENGTHS := {
    "witch_talk": 0.63,
    "ferrum_deflect": 0.19,
    "ferrum_warn": 0.48,
    "ferrum_impact": 0.26,
    "ferrum_break": 0.76,
    "ardelume_deflect": 0.19,
    "ardelume_warn": 0.58,
    "ardelume_impact": 0.42,
    "ardelume_extinguish": 0.70,
    "odran_deflect": 0.22,
    "odran_warn": 0.54,
    "odran_impact": 0.43,
    "odran_break": 0.82,
}
static var _cache: Dictionary = {}


static func clips() -> PackedStringArray:
    return PackedStringArray(_LENGTHS.keys())


static func render(clip: String) -> AudioStreamWAV:
    if not _LENGTHS.has(clip):
        return null
    if _cache.has(clip):
        return _cache[clip]
    var duration: float = _LENGTHS[clip]
    var count := roundi(duration * SAMPLE_RATE)
    var samples := PackedByteArray()
    samples.resize(count * 2)
    var rng := RandomNumberGenerator.new()
    rng.seed = int(clip.hash()) ^ 0x17e10
    var low := 0.0
    var slow := 0.0
    for index in range(count):
        var t := float(index) / SAMPLE_RATE
        var white := rng.randf_range(-1.0, 1.0)
        low = lerpf(low, white, 0.15)
        slow = lerpf(slow, white, 0.036)
        var value := _voice(t, clip, slow, low, white - low)
        # O envelope global deixa início/fim contínuos até se o mixer reusar o canal.
        value *= smoothstep(0.0, 0.0025, t) * smoothstep(0.0, 0.055, duration - t)
        # Saturação suave no transiente; evita achatá-lo num limite de recorte.
        samples.encode_s16(index * 2, roundi(tanh(value * 1.12) * 28200.0))
    var sound := AudioStreamWAV.new()
    sound.format = AudioStreamWAV.FORMAT_16_BITS
    sound.mix_rate = SAMPLE_RATE
    sound.stereo = false
    sound.data = samples
    _cache[clip] = sound
    return sound


static func _voice(t: float, clip: String, slow: float, noise: float, sharp: float) -> float:
    match clip:
        "witch_talk":
            return _cackle(t - 0.025, 173.0, -210.0, sharp) + _cackle(t - 0.163, 217.0, -350.0, sharp)                 + _cackle(t - 0.310, 199.0, -470.0, sharp) + 0.04 * _breath(t - 0.39, 0.21) * noise
        "ferrum_deflect":
            return _metal(t, 654.0, 19.0) * 0.38 + sharp * 0.28 * _decay(t, 96.0)
        "ferrum_warn":
            var scrape := _breath(t, 0.42) * (0.48 * noise + 0.15 * sharp + 0.14 * sin(TAU * (74.0 * t + 90.0 * t * t)))
            return scrape + 0.27 * _metal(t - 0.11, 248.0, 20.0) + 0.22 * _metal(t - 0.25, 371.0, 17.0)
        "ferrum_impact":
            return 0.27 * _metal(t, 273.0, 20.0) + 0.46 * _thud(t, 94.0, 26.0)                 + (0.46 * sharp + 0.52 * noise) * _decay(t, 61.0)
        "ferrum_break":
            return 0.45 * _metal(t, 207.0, 8.0) + 0.24 * _metal(t - 0.113, 147.0, 9.0)                 + 0.15 * _metal(t - 0.266, 108.0, 6.0) + 0.48 * noise * _decay(t, 8.0)
        "ardelume_deflect":
            return 0.37 * _thud(t, 151.0, 30.0) + (0.33 * sharp + 0.42 * noise) * _decay(t, 47.0)
        "ardelume_warn":
            var swell := _breath(t, 0.55) * (0.74 * noise + 0.20 * sharp)
            return swell + 0.21 * _breath(t, 0.55) * sin(TAU * (61.0 * t + 32.0 * t * t))                 + 0.15 * sharp * _decay(t - 0.37, 49.0)
        "ardelume_impact":
            return 0.57 * _thud(t, 84.0, 16.0) + (0.60 * slow + 0.48 * noise + 0.20 * sharp) * _decay(t, 13.0)                 + 0.18 * sharp * _decay(t - 0.116, 34.0)
        "ardelume_extinguish":
            return 0.25 * _thud(t, 69.0, 6.6) + 0.73 * noise * _decay(t, 5.0)                 + sharp * (0.17 * _decay(t - 0.15, 40.0) + 0.11 * _decay(t - 0.36, 43.0))
        "odran_deflect":
            return 0.33 * _jade(t, 510.0, 24.0) + 0.16 * _jade(t - 0.018, 811.0, 21.0) + sharp * 0.11 * _decay(t, 63.0)
        "odran_warn":
            return 0.27 * _jade(t, 303.0, 6.8) + 0.25 * _jade(t - 0.127, 268.0, 8.2)                 + 0.22 * _jade(t - 0.263, 196.0, 11.0) + 0.06 * _breath(t, 0.45) * noise
        "odran_impact":
            return 0.45 * _thud(t, 74.0, 10.0) + 0.22 * _jade(t - 0.02, 113.0, 9.0)                 + 0.22 * _jade(t - 0.062, 227.0, 11.0) + 0.31 * noise * _decay(t, 17.0)
        "odran_break":
            return 0.32 * _jade(t, 416.0, 6.2) + 0.24 * _jade(t - 0.127, 312.0, 5.7)                 + 0.19 * _jade(t - 0.303, 197.0, 4.7) + 0.25 * sharp * _decay(t, 27.0)
    return 0.0


static func _decay(t: float, damping: float) -> float:
    return exp(-t * damping) if t >= 0.0 else 0.0


static func _breath(t: float, span: float) -> float:
    if t < 0.0 or t >= span:
        return 0.0
    return smoothstep(0.0, span * 0.39, t) * smoothstep(0.0, span * 0.36, span - t)


static func _metal(t: float, base: float, damping: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * t * base
    return _decay(t, damping) * (sin(phase) + 0.46 * sin(phase * 2.32 + 0.2)         + 0.26 * _decay(t, 11.0) * sin(phase * 4.18) + 0.13 * _decay(t, 18.0) * sin(phase * 6.43))


static func _jade(t: float, base: float, damping: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * t * base
    var attack := smoothstep(0.0, 0.012, t)
    return attack * _decay(t, damping) * (sin(phase + 0.32 * sin(phase * 3.11) * _decay(t, 7.0))         + 0.22 * sin(phase * 4.57) * _decay(t, 12.0))


static func _thud(t: float, base: float, damping: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * (base * t + 0.27 * (1.0 - exp(-t * 44.0)))
    return smoothstep(0.0, 0.006, t) * _decay(t, damping) * (sin(phase) + 0.19 * sin(phase * 2.06))


static func _cackle(t: float, base: float, slope: float, noise: float) -> float:
    if t < 0.0 or t > 0.20:
        return 0.0
    var phase := TAU * (base * t + 0.5 * slope * t * t) + 0.42 * sin(t * 64.0)
    var open := _breath(t, 0.20) * _decay(t, 5.7)
    var voiced := 0.57 * sin(phase) + 0.28 * sin(phase * 3.0 + 0.3) + 0.21 * sin(phase * 5.0)
    return 0.58 * open * (voiced + 0.22 * noise)
