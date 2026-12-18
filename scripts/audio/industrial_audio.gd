extends RefCounted
## Efeitos originais e pontuais da oficina. PCM mono para os emissores 3D;
## geração preguiçosa uma vez por nome, sem samples externos ou loops.

const SAMPLE_RATE := 22050
const _DURATION := {
    "crank_click": 0.145,
    "hoist_move": 0.405,
    "piston_stroke": 0.245,
    "dispenser_click": 0.160,
    "machine_work": 0.315,
    "industrial_switch": 0.105,
}
static var _cache: Dictionary[String, AudioStreamWAV] = {}


static func clips() -> PackedStringArray:
    return PackedStringArray(_DURATION.keys())


static func render(clip: String) -> AudioStreamWAV:
    if not _DURATION.has(clip):
        return null
    if _cache.has(clip):
        return _cache[clip]
    var length: float = _DURATION[clip]
    var frames := roundi(length * SAMPLE_RATE)
    var pcm := PackedByteArray()
    pcm.resize(frames * 2)
    var rng := RandomNumberGenerator.new()
    rng.seed = int(clip.hash()) ^ 0x7314e
    var low := 0.0
    var mid := 0.0
    for i in range(frames):
        var t := float(i) / SAMPLE_RATE
        var white := rng.randf_range(-1.0, 1.0)
        low = lerpf(low, white, 0.045)
        mid = lerpf(mid, white, 0.26)
        var sample := _sample(clip, t, low, mid - low, white - mid)
        var fade := smoothstep(0.0, 0.002, t) * smoothstep(0.0, 0.024, length - t)
        pcm.encode_s16(i * 2, roundi(tanh(sample * 1.07) * fade * 25600.0))
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.stereo = false
    stream.mix_rate = SAMPLE_RATE
    stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
    stream.data = pcm
    _cache[clip] = stream
    return stream


static func _sample(clip: String, t: float, low: float, band: float, high: float) -> float:
    match clip:
        "crank_click":
            # Três dentes de uma catraca; o último bate no batente de madeira.
            return 0.25 * _tooth(t, 571.0, 87.0, band, high) \
                + 0.29 * _tooth(t - 0.032, 486.0, 79.0, band, high) \
                + 0.46 * _tooth(t - 0.072, 359.0, 68.0, band, high)
        "hoist_move":
            # Atrito da corda, intervalo rolando e a madeira assentando.
            var rope := _window(t - 0.012, 0.26) * (0.47 * band + 0.34 * low + 0.06 * high)
            rope += 0.16 * _window(t, 0.29) * sin(TAU * (82.0 * t + 55.0 * t * t) + 0.49 * sin(93.0 * t))
            return rope + 0.26 * _tooth(t - 0.093, 311.0, 46.0, band, high) \
                + 0.26 * _tooth(t - 0.198, 291.0, 52.0, band, high) + 0.55 * _body(t - 0.274, 105.0, 27.0)
        "piston_stroke":
            var push := _window(t, 0.078) * (0.69 * band + 0.31 * high)
            return push + 0.41 * _body(t, 143.0, 28.0) + 0.57 * _body(t - 0.061, 122.0, 28.0) \
                + 0.30 * _tooth(t - 0.066, 371.0, 54.0, band, high)
        "dispenser_click":
            return 0.39 * _tooth(t, 641.0, 95.0, band, high) \
                + 0.43 * _body(t - 0.036, 221.0, 53.0) \
                + 0.25 * _tooth(t - 0.045, 953.0, 96.0, band, high)
        "machine_work":
            var burr := _window(t - 0.015, 0.20) * (0.68 * band + 0.26 * low)
            burr += 0.17 * _window(t, 0.22) * sin(TAU * (123.0 * t + 63.0 * t * t) + 0.72 * sin(145.0 * t))
            return burr + 0.30 * _tooth(t - 0.048, 544.0, 48.0, band, high) \
                + 0.27 * _tooth(t - 0.120, 448.0, 50.0, band, high) + 0.42 * _body(t - 0.194, 157.0, 34.0)
        "industrial_switch":
            return 0.50 * _tooth(t, 883.0, 129.0, band, high) \
                + 0.39 * _tooth(t - 0.021, 1191.0, 137.0, band, high) + 0.20 * _body(t - 0.018, 254.0, 65.0)
    return 0.0


static func _window(t: float, span: float) -> float:
    if t <= 0.0 or t >= span:
        return 0.0
    return smoothstep(0.0, span * 0.22, t) * smoothstep(0.0, span * 0.37, span - t)


static func _tooth(t: float, pitch: float, damp: float, band: float, high: float) -> float:
    if t < 0.0:
        return 0.0
    var p := TAU * pitch * t
    return smoothstep(0.0, 0.0016, t) * exp(-damp * t) * (0.64 * sin(p) \
        + 0.21 * sin(p * 2.53) + 0.12 * sin(p * 4.21) + 0.41 * band + 0.28 * high)


static func _body(t: float, pitch: float, damp: float) -> float:
    if t < 0.0:
        return 0.0
    var p := TAU * (pitch * t + 0.28 * (1.0 - exp(-51.0 * t)))
    return smoothstep(0.0, 0.004, t) * exp(-damp * t) * (sin(p) + 0.23 * sin(p * 2.26))
