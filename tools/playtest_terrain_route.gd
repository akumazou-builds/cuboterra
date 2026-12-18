extends SceneTree
## Rota curta automatizada em tempo real, sem alterar física/terreno/tempo.
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 121126
var game: Node3D
var passing := 0
var failed := 0
var wet_frames := 0
var dry_frames := 0

func _initialize() -> void:
    _run.call_deferred()

func _mark(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ",label)
    passing += int(ok)
    failed += int(not ok)

func _key(code: Key, on: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = on
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func _aim_at(point: Vector2) -> void:
    var at: Vector3 = game.player.global_position
    var delta: Vector2 = point - Vector2(at.x, at.z)
    game.player.rotation.y = atan2(-delta.x, -delta.y)

func _walk(point: Vector2, max_seconds: float, swim: bool = false, nudge: bool = true) -> bool:
    var started := Time.get_ticks_msec()
    var stuck := 0
    var wet_before := wet_frames
    var origin: Vector3 = game.player.global_position
    var old_pos: Vector3 = origin
    var jumped := false
    var tick := 0
    var distance := INF
    _key(KEY_W, true)
    if swim:
        _key(KEY_SPACE, true)
    while Time.get_ticks_msec() - started < int(max_seconds * 1000) and not game.stats.dead:
        var pos: Vector3 = game.player.global_position
        if game.player.in_water:
            wet_frames += 1
        else:
            dry_frames += 1
        distance = Vector2(pos.x,pos.z).distance_to(point)
        if distance < 0.65:
            break
        if tick % 12 == 0:
            _aim_at(point)
            stuck = (stuck + 1) if Vector2(pos.x,pos.z).distance_to(Vector2(old_pos.x,old_pos.z)) < 0.04 else 0
            if not swim:
                if jumped:
                    _key(KEY_SPACE, false)
                    jumped = false
                elif nudge and (stuck >= 2 or game.player.in_water):
                    _key(KEY_SPACE, true)
                    jumped = true
            old_pos = pos
        tick += 1
        if tick % 240 == 0:
            print("SEGMENT SAMPLE pos=%s foot=%s hp=%.2f water=%s velocity=%s" % [pos, game.player.body.on_floor, game.stats.health,game.player.in_water,game.player.velocity])
        await physics_frame
    _key(KEY_W, false)
    _key(KEY_SPACE, false)
    print("SEGMENT start=%s target=%s end=%s wet_ticks=%d hp=%.2f elapsed_ms=%d blocked=%s/%s" %
          [origin,point,game.player.global_position,wet_frames-wet_before,game.stats.health,Time.get_ticks_msec()-started,game.player.body.blocked_x,game.player.body.blocked_z])
    return distance < .65

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("SaveManager")
    var id: String = manager.create_world("QA rota terrain", SEED, Ids.MODE_SURVIVAL, 2, 4)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var deadline := Time.get_ticks_msec() + 30000
    while (not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://scenes/game_world.tscn" or not current_scene.get("started")) and Time.get_ticks_msec() < deadline:
        await process_frame
    game = current_scene
    if game == null or not game.get("started"):
        quit(2)
        return
    print("ROTA seed=%d modo=%s dificuldade=%s spawn=%s auto_jump=%s" %
        [SEED,game.meta.mode,game.difficulty,game.player.global_position,root.get_node("Settings").auto_jump])
    _mark(game.difficulty == 2 and not game.creative, "mundo Sobrevivência/Normal")
    _mark(await _walk(Vector2(20.5,16.5),24.0), "alcança margem ocidental desde o spawn")
    var wet_at_entry := wet_frames
    _mark(await _walk(Vector2(35.5,16.5),12.0,false,false), "entra a nado sem salto até o meio do lago")
    _mark(wet_frames - wet_at_entry > 30,"realmente nadou na entrada")
    _mark(await _walk(Vector2(59.5,17.5),14.0,true), "atravessa o lago e alcança a margem leste")
    _mark(not game.player.in_water and not game.stats.dead, "dois pés secos e jogador vivo")
    print("TERRAIN ROUTE %d/%d wet_frames=%d dry_frames=%d" % [passing,passing+failed,wet_frames,dry_frames])
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    quit(int(failed>0))
