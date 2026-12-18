extends RefCounted
## Efeitos PCM originais, sem gravações externas. Um recurso mono por cue.

const RATE := 22050
const LENGTHS := {
    "cleric_talk": 0.52,
    "brocaco_windup": 0.51,
    "brocaco_impact": 0.22,
    "brocaco_stun": 0.39,
    "brocaco_down": 0.53,
    "dona_brota_warn": 0.61,
    "dona_brota_burst": 0.31,
    "dona_brota_down": 0.58,
}
static var _sounds: Dictionary = {}


static func render(clip: String) -> AudioStreamWAV:
    if not LENGTHS.has(clip):
        return null
    if _sounds.has(clip):
        return _sounds[clip]
    var duration: float = LENGTHS[clip]
    var rng := RandomNumberGenerator.new()
    rng.seed = clip.hash()
    var count := roundi(RATE * duration)
    var data := PackedByteArray()
    data.resize(count * 2)
    var smooth_noise := 0.0
    var grain := 0.0
    for i in range(count):
        var t := float(i) / RATE
        var raw := rng.randf_range(-1.0, 1.0)
        smooth_noise = lerpf(smooth_noise, raw, 0.09)
        grain = lerpf(grain, raw - smooth_noise, 0.38)
        var sample := _voice(clip, t, duration, smooth_noise, grain)
        var window := smoothstep(0.0, 0.004, t) * smoothstep(0.0, 0.042, duration - t)
        data.encode_s16(i * 2, roundi(clampf(sample * window, -0.86, 0.86) * 32767.0))
    var stream := AudioStreamWAV.new()
    stream.mix_rate = RATE
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.stereo = false
    stream.data = data
    _sounds[clip] = stream
    return stream


static func _voice(clip: String, t: float, duration: float, body: float, grain: float) -> float:
    match clip:
        "cleric_talk":
            # Três inflexões curtas de tom, duas bem próximas e uma resposta suave.
            return 0.25 * _bell(t, 493.883, 10.0) + 0.15 * _bell(t - 0.077, 587.330, 11.0) \
                + 0.17 * _bell(t - 0.172, 659.255, 9.0) + 0.08 * body * exp(-9.0 * t)
        "brocaco_windup":
            # Volante acelera junto com um chocalho de pedra e engrenagem.
            var p := t / duration
            var phase := TAU * (49.0 * t + 115.0 * t * t)
            var motor := sin(phase) + 0.34 * sin(phase * 2.03) + 0.15 * sin(phase * 4.18)
            var teeth := 0.5 + 0.5 * sin(TAU * (8.0 * t + 19.0 * t * t))
            var rise := smoothstep(0.01, 0.24, p)
            return rise * (0.33 * motor * (0.69 + 0.31 * teeth) + 0.30 * grain * teeth)
        "brocaco_impact":
            return 0.53 * _thud(t, 96.0, 22.0) + 0.42 * grain * exp(-23.0 * t) \
                + 0.13 * _thud(t - 0.037, 123.0, 32.0)
        "brocaco_stun":
            # Um impacto metálico vazio, diferente do estrondo na vítima.
            return 0.28 * _bell(t, 301.0, 12.0) + 0.27 * _thud(t, 61.0, 14.0) \
                + 0.19 * _bell(t - 0.061, 219.0, 16.0) + 0.20 * grain * exp(-29.0 * t)
        "brocaco_down":
            var spin := TAU * (116.0 * t - 77.0 * t * t)
            return (0.26 * sin(spin) + 0.10 * sin(spin * 3.01)) * exp(-4.6 * t) \
                + 0.35 * _thud(t - 0.22, 54.0, 15.0) + 0.15 * body * exp(-7.0 * t)
        "dona_brota_warn":
            # Madeira estalando em pulsos e folhas que crescem antes da erupção.
            var rise := smoothstep(0.02, 0.52, t)
            return 0.20 * _thud(t, 170.0, 20.0) + 0.19 * _thud(t - 0.136, 207.0, 19.0) \
                + 0.24 * _thud(t - 0.298, 240.0, 12.0) + 0.32 * grain * rise
        "dona_brota_burst":
            return 0.46 * _thud(t, 65.0, 18.0) + 0.34 * grain * exp(-16.0 * t) \
                + 0.23 * _thud(t - 0.064, 137.0, 24.0) + 0.16 * body * exp(-8.0 * t)
        "dona_brota_down":
            return 0.22 * _bell(t, 373.0, 8.0) + 0.17 * _bell(t - 0.103, 276.0, 9.0) \
                + 0.22 * _thud(t - 0.19, 120.0, 9.0) + 0.15 * grain * exp(-3.5 * t)
    return 0.0


static func _bell(t: float, hz: float, decay: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * hz * t
    return smoothstep(0.0, 0.008, t) * exp(-decay * t) \
        * (sin(phase) + 0.31 * exp(-9.0 * t) * sin(phase * 2.68) + 0.16 * sin(phase * 1.49))


static func _thud(t: float, hz: float, decay: float) -> float:
    if t < 0.0:
        return 0.0
    var phase := TAU * hz * (t + (1.0 - exp(-30.0 * t)) * 0.009)
    return smoothstep(0.0, 0.003, t) * exp(-decay * t) * (sin(phase) + 0.31 * sin(phase * 2.37))
