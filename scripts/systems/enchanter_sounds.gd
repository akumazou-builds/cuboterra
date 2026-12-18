extends RefCounted
## SFX originais procedurais: nenhuma amostra externa. Geração preguiçosa, uma vez por tipo.
const SAMPLE_RATE := 22050
const CLERIC_LENGTH := 0.54
const MAGE_LENGTH := 0.64
const WITCH_LENGTH := 0.56
static var _cache: Dictionary = {}


static func clip(kind: String) -> AudioStreamWAV:
    var duration: float
    match kind:
        "cleric":
            duration = CLERIC_LENGTH
        "mage":
            duration = MAGE_LENGTH
        "witch":
            duration = WITCH_LENGTH
        _:
            return null
    if _cache.has(kind):
        return _cache[kind]
    var data := PackedByteArray()
    var samples := roundi(duration * SAMPLE_RATE)
    data.resize(samples * 2)
    for i in range(samples):
        var t := float(i) / SAMPLE_RATE
        var wave: float
        match kind:
            "cleric":
                wave = 0.22 * _bell(t, 523.251, 7.5) + 0.115 * _bell(t - 0.104, 783.991, 9.0)
            "mage":
                wave = 0.155 * _crystal(t, 987.767) + 0.12 * _crystal(t - 0.072, 1318.510)
                wave += 0.037 * _crystal(t - 0.143, 987.767) + 0.031 * _crystal(t - 0.216, 1318.510)
            _:
                wave = 0.21 * _bubble(t, 154.0, 830.0) + 0.15 * _bubble(t - 0.104, 211.0, 1010.0)
                wave += 0.14 * _bubble(t - 0.226, 132.0, 990.0)
        var tail := smoothstep(0.0, 0.072, duration - t)
        data.encode_s16(i * 2, roundi(clampf(wave * tail, -0.42, 0.42) * 32767.0))
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = SAMPLE_RATE
    stream.stereo = false
    stream.data = data
    _cache[kind] = stream
    return stream


static func _bell(t: float, hz: float, damping: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * hz * t
    var envelope := smoothstep(0.0, 0.014, t) * exp(-damping * t)
    return envelope * (sin(phase) + 0.17 * exp(-15.0 * t) * sin(phase * 2.0))


static func _crystal(t: float, hz: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * hz * t
    var envelope := smoothstep(0.0, 0.006, t) * exp(-11.0 * t)
    return envelope * (sin(phase) + 0.24 * sin(phase * 2.31) + 0.085 * sin(phase * 3.74))


static func _bubble(t: float, floor_hz: float, glide: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * (floor_hz + 0.5 * glide * t) * t
    var envelope := smoothstep(0.0, 0.008, t) * exp(-19.0 * t)
    var crackle := 0.18 * exp(-43.0 * t) * sin(phase * 4.23 + sin(phase * 2.77))
    return envelope * (sin(phase) + crackle)
