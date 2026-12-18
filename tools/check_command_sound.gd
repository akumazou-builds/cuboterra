extends SceneTree
## Exercita instâncias reais de áudio e filtros, sem precisar de hardware de áudio.
const SoundCommands = preload("res://scripts/systems/command_sound.gd")
const Ids = preload("res://scripts/core/ids.gd")
var count := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    count += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var id: String = root.get_node("SaveManager").create_world("QA sound commands", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            break
        await process_frame
    if not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://scenes/game_world.tscn" or not current_scene.get("started"):
        quit(2)
        return
    var game := current_scene
    var player_pos: Vector3 = game.player.global_position
    var invalid := [
        "playsound minecraft:entity.warden.roar master @s",
        "playsound https://example.com/audio.ogg ambient @s",
        "playsound cuboterra:craft master @a",
        "playsound cuboterra:craft video @s",
        "playsound craft ambient ~ ~ ~",
        "playsound craft ambient @s ~ ~",
        "playsound craft ambient @s ~99 ~ ~",
        "playsound craft ambient @s ~-nan ~ ~",
        "playsound craft ambient @s ~ ~ ~ 10",
        "playsound craft ambient @s ~ ~ ~ .9 3",
    ]
    for text: String in invalid:
        _play(game, text)
    _check(game.get_node_or_null(SoundCommands.POOL_NAME) == null, "entradas inválidas não iniciam voz nem criam nó")
    var answer := _play(game, "playsound cuboterra:craft master @s")
    var pool: Node = game.get_node_or_null(SoundCommands.POOL_NAME)
    _check(pool != null and pool.get_child_count() == 1 and answer == "Playing cuboterra:craft.", "som original por namespace e resposta inglesa")
    if pool == null or pool.get_child_count() == 0:
        quit(2)
        return
    var ui_voice: AudioStreamPlayer = pool.get_child(0)
    var legacy_audio := root.get_node("Sfx")
    legacy_audio.play("death")
    var non_command_voice = legacy_audio._players[(legacy_audio._next - 1 + legacy_audio.POOL) % legacy_audio.POOL]
    _check(ui_voice.playing and ui_voice.bus == &"SFX" and ui_voice.stream.data.size() > 0 and AudioServer.get_bus_index("SFX") >= 0,
        "voz real toca PCM no barramento SFX")
    _play(game, "playsound break_stone block @s ~2 ~ ~ 0.25 1.5")
    var spatial: AudioStreamPlayer3D = pool.get_child(1)
    _check(spatial.playing and spatial.global_position.is_equal_approx(player_pos + Vector3(2, 0, 0))
        and is_equal_approx(spatial.volume_db, linear_to_db(.25)) and is_equal_approx(spatial.pitch_scale, 1.5)
        and spatial.max_distance == 32.0, "voz 3D usa posição relativa, volume, tom e distância")
    _play(game, "playsound craft neutral @s")
    _play(game, "playsound click block @s")
    _play(game, "playsound eat block @s")
    _check(pool.get_child_count() == 4, "capacidade simultânea de quatro vozes")
    _stop(game, "stopsound @p *")
    _check(ui_voice.playing and spatial.playing, "parada com alvo não suportado não interfere")
    _stop(game, "stopsound @s block cuboterra:break_stone")
    _check(not spatial.playing and ui_voice.playing and pool.get_child(2).playing and pool.get_child(3).playing,
        "parada combina filtros sem interromper outros sons")
    _stop(game, "stopsound @s * craft")
    _check(not ui_voice.playing and not pool.get_child(2).playing and pool.get_child(3).playing,
        "parada por som aceita fonte coringa")
    _stop(game, "stopsound @s")
    _check(not pool.get_child(3).playing and non_command_voice.playing, "parada geral não toca efeitos normais")
    await process_frame
    await process_frame
    _check(pool.get_child_count() == 0, "vozes paradas liberam todos os nós")
    _play(game, "playsound click player @s")
    await create_timer(1.0).timeout
    _check(pool.get_child_count() == 0, "fim natural libera a voz")
    game._lan_mode = true
    _play(game, "playsound click player @s")
    game._lan_mode = false
    _check(pool.get_child_count() == 0, "LAN permanece sem acesso")
    legacy_audio.stop_playback()
    await create_timer(.2).timeout
    print("COMANDO DE SOM: ", count - failures, "/", count)
    quit(int(failures > 0))


func _play(game, text: String) -> String:
    return game.chat._command(text)


func _stop(game, text: String) -> String:
    return game.chat._command(text)
