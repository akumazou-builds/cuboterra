extends SceneTree
## Confere formato, níveis digitais, bordas e cache; não a saída física.

const Bank = preload("res://scripts/audio/industrial_audio.gd")
const EXPECTED := ["crank_click", "hoist_move", "piston_stroke", "dispenser_click", "machine_work", "industrial_switch"]
var _checks := 0
var _failures := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    _checks += 1
    _failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)

func _run() -> void:
    root.get_node("Sfx").stop_playback()
    var distinct := {}
    var micros := 0
    _check(Array(Bank.clips()) == EXPECTED, "seis nomes de efeitos conhecidos")
    _check(Bank.render("não_existe") == null and Bank.render("") == null, "efeito desconhecido retorna null")
    for label: String in EXPECTED:
        var begun := Time.get_ticks_usec()
        var stream := Bank.render(label)
        micros += Time.get_ticks_usec() - begun
        var pcm := stream.data
        var frames := pcm.size() >> 1
        _check(stream.format == AudioStreamWAV.FORMAT_16_BITS and not stream.stereo
            and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED and stream.mix_rate == 22050
            and pcm.size() % 2 == 0 and stream.get_length() >= .10 and stream.get_length() < .45,
            "%s: PCM16 mono de impulso, %.3fs" % [label, stream.get_length()])
        var peak := 0
        var square := 0.0
        var mean := 0.0
        for i in range(frames):
            var value := pcm.decode_s16(i * 2)
            peak = maxi(peak, absi(value))
            square += float(value) * value
            mean += value
        var rms := sqrt(square / frames)
        _check(peak > 3500 and peak < 28000 and rms > 500.0 and rms < 9500.0 and absf(mean / frames) < 450.0
            and pcm.decode_s16(0) == 0 and absi(pcm.decode_s16(pcm.size() - 2)) <= 1,
            "%s: pico %.1f dBFS, RMS %.1f dBFS, fades e folga" %
                [label, linear_to_db(float(peak) / 32768.0), linear_to_db(rms / 32768.0)])
        var hash := HashingContext.new()
        hash.start(HashingContext.HASH_SHA256)
        hash.update(pcm)
        distinct[hash.finish().hex_encode()] = true
        _check(Bank.render(label) == stream, label + ": reaproveita o mesmo recurso")
    _check(distinct.size() == EXPECTED.size(), "seis formas de onda distintas")
    print("INDUSTRIAL_AUDIO_WITNESS %d/%d; síntese total %.2fms" %
        [_checks - _failures, _checks, micros * .001])
    quit(int(_failures > 0))
