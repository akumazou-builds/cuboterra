extends RefCounted
## Sons locais sintetizados pelo projeto; não aceita arquivos, URLs ou recursos externos.
const SfxData = preload("res://scripts/audio/sfx_data.gd")
const POOL_NAME := "CommandSoundPlayers"
const MAX_VOICES := 4
const MAX_RADIUS := 32.0
const SOURCES := ["master", "block", "player", "neutral", "ambient"]


static func play(game, args: PackedStringArray) -> String:
    if not _allowed(game):
        return _tr("Os comandos de som são exclusivos do mundo solo.")
    if args.size() not in [4, 7, 8, 9] or args[3] != "@s" or args[2] not in SOURCES:
        return _tr("Uso: /playsound <som> <fonte> @s [<x> <y> <z> [volume [tom]]]")
    var clip := _clip(args[1])
    if clip.is_empty():
        return _tr("Som desconhecido. Experimente cuboterra:craft ou cuboterra:break_stone.")
    var spot: Vector3 = game.player.global_position
    if args.size() >= 7:
        spot = Vector3(_coordinate(args[4], spot.x), _coordinate(args[5], spot.y), _coordinate(args[6], spot.z))
        if not spot.is_finite() or spot.distance_squared_to(game.player.global_position) > MAX_RADIUS * MAX_RADIUS:
            return _tr("O som deve estar a até 32 blocos do jogador.")
    var volume: float = _number(args[7]) if args.size() >= 8 else 1.0
    var pitch: float = _number(args[8]) if args.size() >= 9 else 1.0
    if not is_finite(volume) or not is_finite(pitch) or volume < 0.0 or volume > 1.0 or pitch < 0.5 or pitch > 2.0:
        return _tr("Use volume de 0 a 1 e tom de 0,5 a 2.")
    var pool := _pool(game)
    if pool.get_child_count() >= MAX_VOICES:
        return _tr("O limite de sons de comando simultâneos foi atingido.")
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_8_BITS
    stream.mix_rate = SfxData.MIX_RATE
    stream.stereo = false
    stream.data = Marshalls.base64_to_raw(SfxData.CLIPS[clip])
    var voice: Node = AudioStreamPlayer3D.new() if args.size() >= 7 else AudioStreamPlayer.new()
    voice.set("stream", stream)
    voice.set("bus", &"SFX")
    voice.set("volume_db", linear_to_db(volume) if volume > 0.0 else -80.0)
    voice.set("pitch_scale", pitch)
    voice.set_meta(&"command_source", args[2])
    voice.set_meta(&"command_clip", clip)
    pool.add_child(voice)
    if voice is AudioStreamPlayer3D:
        voice.global_position = spot
        voice.max_distance = MAX_RADIUS
        voice.unit_size = 8.0
    voice.connect(&"finished", voice.queue_free, CONNECT_ONE_SHOT)
    voice.call("play")
    return _tr("Som iniciado: %s.") % ("cuboterra:" + clip)


static func stop(game, args: PackedStringArray) -> String:
    if not _allowed(game):
        return _tr("Os comandos de som são exclusivos do mundo solo.")
    if args.size() < 2 or args.size() > 4 or args[1] != "@s"             or (args.size() >= 3 and args[2] != "*" and args[2] not in SOURCES):
        return _tr("Uso: /stopsound @s [<fonte|*> [som]]")
    var clip := _clip(args[3]) if args.size() == 4 else ""
    if args.size() == 4 and clip.is_empty():
        return _tr("Som desconhecido. Experimente cuboterra:craft ou cuboterra:break_stone.")
    var source := args[2] if args.size() >= 3 else "*"
    var stopped := 0
    var pool: Node = game.get_node_or_null(POOL_NAME)
    if pool != null:
        for voice in pool.get_children():
            if voice.is_queued_for_deletion() or (source != "*" and voice.get_meta(&"command_source") != source)                     or (not clip.is_empty() and voice.get_meta(&"command_clip") != clip):
                continue
            voice.call("stop")
            voice.queue_free()
            stopped += 1
    return _tr("Sons de comando interrompidos: %d.") % stopped


static func _pool(game) -> Node:
    var pool: Node = game.get_node_or_null(POOL_NAME)
    if pool == null:
        pool = Node.new()
        pool.name = POOL_NAME
        game.add_child(pool)
    return pool


static func _allowed(game) -> bool:
    return game.started and not game._lan_mode and (not game.hunger_games or game.spectator)


static func _clip(raw: String) -> String:
    var key := raw.to_lower().trim_prefix("cuboterra:")
    return key if SfxData.CLIPS.has(key) else ""


static func _coordinate(token: String, base: float) -> float:
    if token == "~":
        return base
    if token.begins_with("~"):
        return base + _number(token.substr(1))
    return _number(token)


static func _number(token: String) -> float:
    return float(token) if token.is_valid_float() else NAN


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
