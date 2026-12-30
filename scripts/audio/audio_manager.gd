extends Node
## Sfx combina amostras Ogg, efeitos PCM e música gerada numa thread separada.

const IndustrialAudio = preload("res://scripts/audio/industrial_audio.gd")
const ElencoCues = preload("res://scripts/audio/elenco_cues.gd")
const SfxData = preload("res://scripts/audio/sfx_data.gd")
const POOL := 14

const ANIMAL_FILES := {
    "horse":["horse_select1","horse_idle2"], "sheep":["sheep_11","sheep_10"],
    "cow":["cattle_01","cattle_06"], "ox":["cattle_06","cattle_01"],
    "bee":["bee"], "ness":["ness_call"]}
var _next_ambient := {}
var _recordings: Dictionary = {}
var _streams: Dictionary = {}
var _players: Array = []
var _animal_emitters: Array[AudioStreamPlayer3D] = []
var _voice_serial := 0
var _next: int = 0
var _music_thread: Thread = null
var _music_player: AudioStreamPlayer = null


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    if Settings.output_device in AudioServer.get_output_device_list():
        AudioServer.output_device = Settings.output_device
    _setup_buses()
    _load_clips()
    _streams["panel_open"] = _panel_sound(true)
    _streams["panel_close"] = _panel_sound(false)
    _streams["thunder"] = _make_thunder()
    for i in range(POOL):
        var p := AudioStreamPlayer.new()
        p.bus = "SFX"
        add_child(p)
        _players.append(p)
    for i in range(8):
        var emitter := AudioStreamPlayer3D.new()
        emitter.bus = "SFX"
        emitter.unit_size = 5.5
        add_child(emitter)
        _animal_emitters.append(emitter)
    Settings.changed.connect(apply_volumes)
    apply_volumes()
    _music_thread = Thread.new()
    _music_thread.start(_generate_music)


var _playback_stopped := false


func stop_playback() -> void:
    _playback_stopped = true
    if is_instance_valid(_music_player):
        _music_player.stop()
    for emitter in _animal_emitters:
        if is_instance_valid(emitter):
            emitter.stop()
    for player in _players:
        if is_instance_valid(player):
            player.stop()

func _exit_tree() -> void:
    stop_playback()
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
    for species: String in ANIMAL_FILES:
        var bank: Array[AudioStream] = []
        for file: String in ANIMAL_FILES[species]:
            bank.append(load("res://assets/audio/"+file+".ogg"))
        _recordings[species] = bank
    for species in ["horse", "sheep", "cow", "ox", "bee", "ness", "rabbit", "deer", "snow"]:
        _streams["hurt_" + species] = load("res://assets/audio/hurt_" + species + ".ogg")
    for name in ["mob_groan","mob_groan_short","mob_die","mob_hurt"]:
        _streams[name] = load("res://assets/audio/"+name+".ogg")
    for cue in ["fish","turtle","squirrel","bird","dive","bone","vigil"]:
        _streams[cue] = load("res://assets/audio/brisa/" + cue + ".wav")
    for clip_name in SfxData.CLIPS:
        var s := AudioStreamWAV.new()
        s.format = AudioStreamWAV.FORMAT_8_BITS
        s.mix_rate = SfxData.MIX_RATE
        s.stereo = false
        s.data = Marshalls.base64_to_raw(SfxData.CLIPS[clip_name])
        _streams[clip_name] = s


# Dobradiça e batente sintetizados uma vez e reutilizados no canal de efeitos.
func _panel_sound(opening: bool) -> AudioStreamWAV:
    var rate := 16000
    var samples := PackedByteArray()
    var count := 6400 if opening else 4640
    samples.resize(count * 2)
    var phase := 0.0
    for i in range(count):
        var t := float(i) / rate
        var progress := float(i) / count
        var pitch := lerpf(245, 490, progress if opening else 1.0 - progress)
        phase += TAU * (pitch + 18 * sin(t * 91)) / rate
        var creak := sin(progress * PI) * (sin(phase) + 0.35 * sin(2.03 * phase))
        var impact := t if opening else t - 0.16
        var hit := 0.0
        if impact >= 0.0:
            hit = exp(-impact * 38) * (sin(impact * 756) + 0.48 * sin(impact * 1930))
        samples.encode_s16(i * 2, roundi(5500 * creak + 14500 * hit))
    var sound := AudioStreamWAV.new()
    sound.format = AudioStreamWAV.FORMAT_16_BITS
    sound.mix_rate = rate
    sound.data = samples
    return sound


func _make_thunder() -> AudioStreamWAV:
    var rate: int = 8000
    var data := PackedByteArray()
    data.resize(rate * 2 * 3)
    var rng := RandomNumberGenerator.new()
    rng.seed = 8007
    var rumble: float = 0.0
    for i in range(data.size() >> 1):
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


## Uma voz por criatura. Reações substituem primeiro falas de repouso.
func _voice_for(source_id: int, reaction: bool) -> AudioStreamPlayer3D:
    var free_voice: AudioStreamPlayer3D
    var oldest_idle: AudioStreamPlayer3D
    var oldest_hit: AudioStreamPlayer3D
    for emitter in _animal_emitters:
        if not emitter.playing:
            if free_voice == null:
                free_voice = emitter
        elif source_id != 0 and emitter.get_meta("source_id", 0) == source_id:
            return emitter if reaction else null
        elif reaction:
            if emitter.get_meta("reaction", false):
                if oldest_hit == null or emitter.get_meta("order") < oldest_hit.get_meta("order"):
                    oldest_hit = emitter
            elif oldest_idle == null or emitter.get_meta("order") < oldest_idle.get_meta("order"):
                oldest_idle = emitter
    if free_voice != null:
        return free_voice
    return oldest_idle if oldest_idle != null else oldest_hit


# Nunca disputar o canal de uma reação a dano. Um intervalo por tipo de som.
func ambient(clip: String, at: Vector3, source_id: int, db: float, interval_ms: int, pitch := 1.0) -> void:
    var now := Time.get_ticks_msec()
    if _playback_stopped or now < _next_ambient.get(clip,0):
        return
    var camera := get_viewport().get_camera_3d()
    if not camera or camera.global_position.distance_squared_to(at) >= 225:
        return
    _next_ambient[clip] = now + interval_ms
    _play_spatial(_streams[clip],at,source_id,false,db,pitch,15.0)


func play_animal(clip: String, at: Vector3, reaction: bool = false, source_id: int = 0, scale: float = 1.0) -> void:
    var stream: AudioStream
    if reaction:
        stream = _streams.get("hurt_" + clip)
    elif _recordings.has(clip):
        stream = _recordings[clip].pick_random()
    else:
        stream = _streams.get("animal_" + clip)
    var pitch := randf_range(0.78, 0.86) if clip == "ox" and not reaction else randf_range(0.95, 1.05)
    var db := -2.0 if reaction else (-3.0 if clip == "ness" else -2.0)
    _play_spatial(stream, at, source_id, reaction, db, pitch * scale, 16.0 if clip == "bee" else 34.0)


## Golpe confirmado pelo jogador. A reação independe da distância da câmera.
func play_hit_voice(clip: String, source_id: int, pitch: float) -> void:
    for emitter in _animal_emitters:
        if emitter.playing and emitter.get_meta("source_id", 0) == source_id:
            emitter.stop()
    play("hurt_" + clip, 0.0, pitch * randf_range(0.95, 1.05))


func play_hostile(clip: String, at: Vector3, source_id: int) -> void:
    var reaction := clip == "mob_die" or clip == "mob_hurt"
    _play_spatial(_streams.get(clip), at, source_id, reaction, -4.0 if reaction else -10.0,
        randf_range(0.93, 1.07), 34.0 if reaction else 24.0)


## Efeito de jogo reutilizando o pool 3D e o barramento de efeitos.
func play_effect_at(clip: String, at: Vector3, source_id: int, db: float,
        pitch: float, radius: float) -> void:
    if _playback_stopped:
        return
    var stream: AudioStream = _streams.get(clip)
    if stream == null:
        var camera := get_viewport().get_camera_3d()
        if camera != null and camera.global_position.distance_squared_to(at) >= radius * radius:
            return
        stream = ElencoCues.render(clip)
        if stream == null:
            stream = IndustrialAudio.render(clip)
        if stream != null:
            _streams[clip] = stream
    _play_spatial(stream, at, source_id, true, db, pitch, radius)


func _play_spatial(stream: AudioStream, at: Vector3, source_id: int, reaction: bool,
        db: float, pitch: float, radius: float) -> void:
    if stream == null:
        return
    var camera := get_viewport().get_camera_3d()
    if camera != null and camera.global_position.distance_squared_to(at) >= radius * radius:
        return
    var voice := _voice_for(source_id, reaction)
    if voice == null:
        return
    voice.stop()
    _voice_serial += 1
    voice.set_meta("source_id", source_id)
    voice.set_meta("order", _voice_serial)
    voice.set_meta("reaction", reaction)
    voice.global_position = at
    voice.stream = stream
    voice.max_distance = radius
    voice.volume_db = db
    voice.pitch_scale = pitch
    voice.play()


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
    if _playback_stopped:
        return
    _music_player = AudioStreamPlayer.new()
    _music_player.stream = stream
    _music_player.bus = "Music"
    _music_player.volume_db = -4.0
    add_child(_music_player)
    _music_player.play()
