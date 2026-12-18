extends SceneTree
## Verificação do PCM real que o gerenciador toca; não simula ouvido/alto-falante.
const Cues = preload("res://scripts/audio/elenco_cues_c.gd")
const SOURCES := {
    "ferrum": "res://scripts/entities/ferrum_boss.gd",
    "ardelume": "res://scripts/entities/ardelume_boss.gd",
    "odran": "res://scripts/entities/odran_boss.gd",
}
var count := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    count += 1
    failures += int(not ok)


func _run() -> void:
    var usable := {}
    for label: String in Cues.clips():
        var stream := Cues.render(label)
        if stream == null:
            _check(false, "PCM ausente: " + label)
            continue
        var data := stream.data
        var square_sum := 0.0
        var peak := 0
        var samples := data.size() >> 1
        var has_initial_energy := false
        for t in range(samples):
            var v := data.decode_s16(t * 2)
            peak = maxi(peak, absi(v))
            square_sum += float(v) * v
            if t < stream.mix_rate * 0.12 and absi(v) > 1280:
                has_initial_energy = true
        var rms := sqrt(square_sum / maxi(1, samples))
        var duration := float(samples) / stream.mix_rate
        _check(stream.mix_rate == 22050 and not stream.stereo and stream.format == AudioStreamWAV.FORMAT_16_BITS
            and duration >= 0.18 and duration <= 0.85 and (data.size() & 1) == 0,
            "%s PCM 16-bit mono em %.3f s" % [label, duration])
        _check(peak >= 3000 and peak < 30000 and rms >= 400.0 and has_initial_energy
            and absi(data.decode_s16(0)) <= 1 and absi(data.decode_s16(data.size() - 2)) <= 1,
            "%s resposta inicial, pico %d, RMS %.0f, entrada/saída contínuas" % [label, peak, rms])
        var context := HashingContext.new()
        context.start(HashingContext.HASH_SHA256)
        context.update(data)
        usable[context.finish().hex_encode()] = label
        _check(is_same(Cues.render(label), stream), "%s reusa o recurso sem síntese repetida" % label)
        for prefix: String in SOURCES:
            if label.begins_with(prefix + "_"):
                var contents := FileAccess.get_file_as_string(SOURCES[prefix])
                _check(contents.count('_play_cue("' + label + '"') == 1, "%s chamado por um evento no chefe certo" % label)
                break
    _check(usable.size() == 13 and Cues.render("nao_existe") == null,
        "treze assinaturas PCM distintas e nomes desconhecidos não criam recurso")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.35, true, false, true).timeout
    print("Elenco C: %d verificações, %d falhas" % [count, failures])
    quit(int(failures > 0))
