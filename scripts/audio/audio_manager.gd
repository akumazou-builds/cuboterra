extends Node
## Áudio (autoload "Sfx"): efeitos sintetizados embutidos (sfx_data.gd) e música ambiente
## gerada proceduralmente em uma thread de segundo plano.

const SfxData = preload("res://scripts/audio/sfx_data.gd")
const POOL := 14

var _streams: Dictionary = {}
var _players: Array = []
var _next: int = 0
var _music_thread: Thread = null
var _music_player: AudioStreamPlayer = null


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _setup_buses()
    _load_clips()
    _streams["thunder"] = _make_thunder()
    for i in range(POOL):
        var p := AudioStreamPlayer.new()
        p.bus = "SFX"
        add_child(p)
        _players.append(p)
    Settings.changed.connect(apply_volumes)
    apply_volumes()
    _music_thread = Thread.new()
    _music_thread.start(_generate_music)


func _exit_tree() -> void:
    if _music_thread != null and _music_thread.is_started():
        _music_thread.wait_to_finish()


func _setup_buses() -> void:
    for bus_name in ["Music", "SFX"]:
        if AudioServer.get_bus_index(bus_name) == -1:
            AudioServer.add_bus()
            var idx: int = AudioServer.bus_count - 1
            AudioServer.set_bus_name(idx, bus_name)
            AudioServer.set_bus_send(idx, "Master")


func _load_clips() -> void:
    for clip_name in SfxData.CLIPS:
        var s := AudioStreamWAV.new()
        s.format = AudioStreamWAV.FORMAT_8_BITS
        s.mix_rate = SfxData.MIX_RATE
        s.stereo = false
        s.data = Marshalls.base64_to_raw(SfxData.CLIPS[clip_name])
        _streams[clip_name] = s


func _make_thunder() -> AudioStreamWAV:
    var rate: int = 8000
    var data := PackedByteArray()
    data.resize(rate * 2 * 3)
    var rng := RandomNumberGenerator.new()
    rng.seed = 8007
    var rumble: float = 0.0
    for i in range(data.size() / 2):
        var time: float = float(i) / float(rate)
        var noise: float = rng.randf_range(-1.0, 1.0)
        rumble = lerpf(rumble, noise, 0.115)
        var envelope: float = smoothstep(0.0, 0.055, time) * exp(-time * 1.36)
        var crack: float = noise * exp(-time * 20.0) * smoothstep(0.0, 0.004, time)
        var sample: float = clampf((rumble * 2.6 + 0.22 * sin(TAU * 43.0 * time)) * envelope + crack * 0.32, -1.0, 1.0)
        data.encode_s16(i * 2, roundi(sample * 32767.0))
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = rate
    stream.data = data
    return stream


func _set_bus(bus_name: String, linear: float) -> void:
    var idx: int = AudioServer.get_bus_index(bus_name)
    if idx < 0:
        return
    AudioServer.set_bus_mute(idx, linear <= 0.001)
    AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


func apply_volumes() -> void:
    _set_bus("Master", Settings.master_volume)
    _set_bus("Music", Settings.music_volume)
    _set_bus("SFX", Settings.sfx_volume)


func play(clip: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
    if not _streams.has(clip) or _players.is_empty():
        return
    var p: AudioStreamPlayer = _players[_next]
    _next = (_next + 1) % _players.size()
    p.stream = _streams[clip]
    p.volume_db = volume_db
    p.pitch_scale = pitch
    p.play()


## action: "dig" | "break" | "place"; snd: stone, dirt, wood, sand, grass, glass
func play_block(action: String, snd: String, volume_db: float = 0.0) -> void:
    play("%s_%s" % [action, snd], volume_db, randf_range(0.92, 1.08))


func play_step(snd: String) -> void:
    play("dig_%s" % snd, -15.0, randf_range(0.8, 1.2))


func _generate_music() -> void:
    var rate: int = 8000
    var chord_len: float = 6.0
    var chords: Array = [
        [110.0, 130.81, 164.81, 196.0],
        [87.31, 110.0, 130.81, 164.81],
        [130.81, 164.81, 196.0, 246.94],
        [98.0, 123.47, 146.83, 174.61],
    ]
    var total: float = chord_len * float(chords.size())
    var n: int = int(total * float(rate))
    var buf := PackedFloat32Array()
    buf.resize(n)
    for ci in range(chords.size()):
        var center: float = chord_len * (float(ci) + 0.5)
        var freqs: Array = chords[ci]
        for i in range(n):
            var t: float = float(i) / float(rate)
            var d: float = fposmod(t - center + total * 0.5, total) - total * 0.5
            if absf(d) >= chord_len:
                continue
            var w: float = cos(PI * d / (2.0 * chord_len))
            w *= w
            var s: float = 0.0
            for f in freqs:
                var ff: float = f
                s += sin(TAU * ff * t) + 0.35 * sin(TAU * ff * 2.0 * t + 0.7)
            buf[i] += s * w * 0.06
    var r := RandomNumberGenerator.new()
    r.seed = 1234
    var notes: Array = [220.0, 261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 587.33]
    for bell in range(14):
        var onset: int = int((float(bell) * 1.7 + r.randf() * 0.6) * float(rate)) % n
        var bf: float = notes[r.randi_range(0, notes.size() - 1)]
        for j in range(int(2.2 * float(rate))):
            var tt: float = float(j) / float(rate)
            buf[(onset + j) % n] += sin(TAU * bf * tt) * exp(-tt * 2.6) * 0.045
    var peak: float = 0.0001
    for i2 in range(n):
        peak = maxf(peak, absf(buf[i2]))
    var data := PackedByteArray()
    data.resize(n * 2)
    for i3 in range(n):
        data.encode_s16(i3 * 2, int(clampf(buf[i3] / peak * 0.6, -1.0, 1.0) * 32767.0))
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = rate
    stream.stereo = false
    stream.data = data
    stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
    stream.loop_begin = 0
    stream.loop_end = n
    call_deferred("_on_music_ready", stream)


func _on_music_ready(stream: AudioStreamWAV) -> void:
    if _music_thread != null:
        _music_thread.wait_to_finish()
        _music_thread = null
    _music_player = AudioStreamPlayer.new()
    _music_player.stream = stream
    _music_player.bus = "Music"
    _music_player.volume_db = -4.0
    add_child(_music_player)
    _music_player.play()
