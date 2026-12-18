extends SceneTree
## Sete processos Godot reais e perfis descartáveis; UDP ou WSS no loopback.
## O teste não injeta posições, pacotes ou avatares no código do jogo.

const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const PREP_MS := 80_000
const SYNC_MS := 38_000
const DEPARTING := "guest-6"
const ROLES: Array[String] = ["host", "guest-1", "guest-2", "guest-3", "guest-4", "guest-5", "guest-6"]
const MENU_SCENE := "res://scenes/main_menu.tscn"
const GAME_SCENE := "res://scenes/game_world.tscn"
const ADDRESS := "127.0.0.1"

var out_dir := ""
var role_name := ""
var slot := 0
var port := 0
var secure := false
var invite := ""
var manager: Node
var saves: Node
var transport: Node
var poses: Dictionary = {}
var exits: Dictionary = {}
var initial: Dictionary = {}
var initial_counts: Dictionary = {}
var initial_nodes: Dictionary = {}
var last_status := ""
var last_problem := ""
var checked := 0
var began := 0
var failing := false


func _initialize() -> void:
    run.call_deferred()


func _mark(stage: String, details: Dictionary = {}) -> void:
    var payload := details.duplicate()
    payload["role"] = role_name
    payload["elapsed_ms"] = Time.get_ticks_msec() - began
    if not Storage.atomic_write_bytes(out_dir.path_join("%s.%s" % [role_name, stage]),
            JSON.stringify(payload).to_utf8_buffer()):
        printerr("LAN_SEVEN_FAIL [", role_name, "] arquivo de controle não gravado: ", stage)


func _seen(who: String, stage: String) -> bool:
    return FileAccess.file_exists(out_dir.path_join("%s.%s" % [who, stage]))


func _read(who: String, stage: String) -> Dictionary:
    var raw = JSON.parse_string(FileAccess.get_file_as_string(out_dir.path_join("%s.%s" % [who, stage])))
    return raw if raw is Dictionary else {}


func _all(stage: String, ignore := "") -> bool:
    for who in ROLES:
        if who != ignore and not _seen(who, stage):
            return false
    return true


func _wait(test: Callable, duration := SYNC_MS, stop_on_error := true) -> bool:
    var deadline := Time.get_ticks_msec() + duration
    while Time.get_ticks_msec() < deadline:
        if test.call():
            return true
        if stop_on_error:
            for who in ROLES:
                if _seen(who, "failed"):
                    return false
        await create_timer(0.07, true, false, true).timeout
    return test.call()


func _ok(valid: bool, label: String) -> bool:
    var elapsed := Time.get_ticks_msec() - began
    print("LAN_SEVEN_PASS [" if valid else "LAN_SEVEN_FAIL [", role_name, "] +", elapsed, "ms ", label)
    if valid:
        checked += 1
    elif not failing:
        failing = true
        _mark("failed", {"reason": label, "last_status": last_status, "last_problem": last_problem,
            "pose_ids": poses.keys(), "left_ids": exits.keys()})
    return valid


func _remember_pose(peer: int, at: Vector3, yaw: float) -> void:
    var before: Dictionary = poses.get(peer, {})
    poses[peer] = {"pos": at, "yaw": yaw, "count": int(before.get("count", 0)) + 1}


func _remember_left(peer: int) -> void:
    exits[peer] = int(exits.get(peer, 0)) + 1
    poses.erase(peer)
    print("LAN_SEVEN_LEFT [", role_name, "] +", Time.get_ticks_msec() - began, "ms id=", peer)


func _normal_witness() -> String:
    var id: String = saves.create_world("Testemunha normal " + role_name, 121126, Ids.MODE_SURVIVAL, 2, 2)
    if id.is_empty():
        return ""
    var path: String = saves.world_path(id)
    var meta: Dictionary = saves.load_meta(id)
    meta["qa_sentinel"] = role_name
    if not saves.save_meta(id, meta) or not saves.save_entities(id, {"qa_sentinel": role_name}):
        return ""
    var generation := Terrain.new(121126, 1.0, false, 2, 1)
    var chunk := Chunk.new(0, 0)
    generation.generate_chunk(chunk)
    if not Storage.write_chunk(path, 0, 0, chunk.blocks):
        return ""
    var read := Storage.read_checked(path, 0, 0)
    if int(read.error) != OK or int(read.format) != Storage.FORMAT_CBT1 or read.blocks != chunk.blocks:
        return ""
    return ProjectSettings.globalize_path(path)


func _world_ready() -> bool:
    var scene := current_scene
    return (is_instance_valid(scene) and scene.scene_file_path == GAME_SCENE and bool(scene.get("started")))


func _menu_ready() -> bool:
    return (is_instance_valid(current_scene) and current_scene.scene_file_path == MENU_SCENE
        and not manager.lan_active())


func _sandbox_ok() -> bool:
    var id := String(manager.current_id)
    var runtime_guest := secure and role_name != "host"
    var meta: Dictionary = manager.current_meta if runtime_guest else saves.load_meta(id)
    var world = current_scene.get("world")
    var menu: Control = current_scene.get("pause_menu")
    var listed: Array = saves.list_worlds()
    var isolated_path := String(saves.world_path(id))
    var correct_path := isolated_path.begins_with("user://lan_sandboxes/")
    if runtime_guest:
        correct_path = id == saves.LAN_GUEST_RUNTIME_ID and isolated_path.is_empty() and world.world_dir.is_empty()
    var correct_transport: bool = not secure or (transport.multiplayer.multiplayer_peer is WebSocketMultiplayerPeer
        and transport.lan_build_enabled() and (runtime_guest or bool(meta.get("lan_persistent", false))))
    return (manager.lan_active() and saves.is_lan_id(id) and int(world.seed_value) == SEED
        and correct_path and correct_transport
        and int(meta.get("seed", 0)) == SEED and saves.chunk_format(meta) == Storage.FORMAT_CBT1
        and listed.size() == 1 and not saves.is_lan_id(String(listed.front().id))
        and is_instance_valid(menu) and bool(menu.get("lan_explore"))
        and (String(menu.get("lan_session_hint")) == "Sessão LAN segura" if runtime_guest
            else ("%s:%d" % [ADDRESS, port]) in String(menu.get("lan_session_hint"))))


func _xyz(at: Vector3) -> Array:
    return [at.x, at.y, at.z]


func _vector(raw: Variant) -> Vector3:
    if raw is Array and raw.size() == 3:
        return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
    return Vector3.INF


func _orient(player: Node3D, yaw: float) -> void:
    # Apenas a mira é feita pelo script. A física responde ao Input do jogo.
    player.rotation.y = yaw
    player.head.rotation.x = 0.0


func _walk(world: Node, walking_slot: int) -> bool:
    var player = world.get("player")
    if not await _wait(func() -> bool: return player.body.on_floor, 7000):
        return false
    var begin: Vector3 = player.global_position
    var cell := Vector3i(begin.floor())
    var vox = world.get("world")
    var directions: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.BACK, Vector3i.LEFT, Vector3i.FORWARD]
    var target := Vector3.INF
    for index in range(4):
        var step := cell + directions[(index + walking_slot) % directions.size()]
        var loaded: bool = vox.is_lan_cell_loaded(step) if secure else vox.is_simulation_active(step.x, step.z)
        if (vox.is_solid(step.x, step.y - 1, step.z) and not vox.is_solid(step.x, step.y, step.z)
                and not vox.is_solid(step.x, step.y + 1, step.z) and loaded):
            target = Vector3(step) + Vector3(0.5, 0.0, 0.5)
            break
    if not target.is_finite():
        return false
    var until := Time.get_ticks_msec() + 5500
    while Time.get_ticks_msec() < until:
        var at: Vector3 = player.global_position
        var towards := Vector2(target.x - at.x, target.z - at.z)
        if towards.length() <= 0.21:
            break
        _orient(player, atan2(-towards.x, -towards.y))
        Input.action_press("move_forward")
        await physics_frame
    Input.action_release("move_forward")
    for i in range(15):
        await physics_frame
    _orient(player, wrapf(-2.5 + float(walking_slot) * 0.71, -PI, PI))
    var end: Vector3 = player.global_position
    return Vector2(end.x - begin.x, end.z - begin.z).length() > 0.58 and player.body.on_floor and not player.flying


func _payload() -> Dictionary:
    var player = current_scene.get("player")
    return {"id": transport.multiplayer.get_unique_id(), "pos": _xyz(player.global_position), "yaw": player.rotation.y}


func _standing(stage: String) -> bool:
    if not _ok(await _wait(func() -> bool: return _world_ready() or not last_problem.is_empty(), PREP_MS)
            and _world_ready() and _sandbox_ok(), "GameWorld ativo; semente, CBT1, isolamento e menu LAN válidos"):
        return false
    var player = current_scene.get("player")
    if not _ok(await _wait(func() -> bool: return player.body.on_floor, 8500), "jogador apoiado no terreno"):
        return false
    _mark(stage, _payload())
    return true


func _collect(stage: String, ignore := "") -> Dictionary:
    var result := {}
    for who in ROLES:
        if who == ignore:
            continue
        var msg := _read(who, stage)
        var id := int(msg.get("id", 0))
        if id <= 0 or result.has(id) or not _vector(msg.get("pos")).is_finite():
            return {}
        msg["role"] = who
        result[id] = msg
    return result


func _proxies() -> Dictionary:
    var result := {}
    var container := current_scene.get_node_or_null("LanAvatars")
    if not is_instance_valid(container):
        return {}
    var tags := {}
    for child in container.get_children():
        if child.is_queued_for_deletion():
            continue
        var id := int(child.get_meta("lan_peer_id", 0))
        if id <= 0 or result.has(id) or not child is Node3D:
            return {}
        var tag = child.get_node_or_null("Identificador")
        if tag == null or not tag is Label3D or tag.text.is_empty() or tags.has(tag.text):
            return {}
        tags[tag.text] = true
        result[id] = child
    return result


func _matches(expected: Dictionary, confirm_motion := false) -> bool:
    var own: int = transport.multiplayer.get_unique_id()
    var proxy_map := _proxies()
    if not expected.has(own) or poses.size() != expected.size() - 1 or proxy_map.size() != expected.size() - 1:
        return false
    if poses.has(own) or proxy_map.has(own):
        return false
    for id in expected:
        if id == own:
            continue
        if not poses.has(id) or not proxy_map.has(id):
            return false
        var at := _vector(expected[id]["pos"])
        var trace: Dictionary = poses[id]
        var avatar: Node3D = proxy_map[id]
        if (Vector3(trace["pos"]).distance_to(at) > 0.40 or avatar.global_position.distance_to(at) > 0.44
                or absf(angle_difference(float(trace["yaw"]), float(expected[id]["yaw"]))) > 0.28
                or absf(angle_difference(avatar.rotation.y, float(expected[id]["yaw"]))) > 0.32):
            return false
        if confirm_motion:
            var before := _vector(initial[id]["pos"])
            if (int(trace["count"]) <= int(initial_counts.get(id, 0))
                    or Vector2(at.x - before.x, at.z - before.z).length() <= 0.58
                    or avatar.global_position.distance_to(before) <= 0.40):
                return false
    return true


func _base_and_motion() -> bool:
    if not await _standing("ready"):
        return false
    if not _ok(await _wait(func() -> bool: return _all("ready"), PREP_MS), "sete instâncias no mundo antes do movimento"):
        return false
    initial = _collect("ready")
    if not _ok(initial.size() == 7 and int(_read("host", "ready").get("id", 0)) == 1,
            "sete IDs únicos; anfitrião=1; eu=%s" % str(transport.multiplayer.get_unique_id())):
        return false
    if not _ok(await _wait(func() -> bool: return _matches(initial)),
            "seis avatares remotos distintos conferidos na posição inicial: %s" % str(_proxies().keys())):
        return false
    var proxy_map := _proxies()
    for id in proxy_map:
        initial_counts[id] = poses[id]["count"]
        initial_nodes[id] = proxy_map[id].get_instance_id()
    _mark("baseline", {"peers": proxy_map.keys()})
    if not _ok(await _wait(func() -> bool: return _all("baseline")), "sete observadores registraram seus avatares iniciais"):
        return false
    if not _ok(await _walk(current_scene, slot), "andou >0,58 bloco via Input.move_forward em solo"):
        return false
    _mark("moved", _payload())
    if not _ok(await _wait(func() -> bool: return _all("moved")), "sete instâncias terminaram trajetos próprios"):
        return false
    var finals := _collect("moved")
    if not _ok(finals.size() == 7 and await _wait(func() -> bool: return _matches(finals, true)),
            "todos os seis avatares deslocaram de verdade, com posição/guinada recebidas: %s" % str(_proxies().keys())):
        print("LAN_SEVEN_DIAG [", role_name, "] finais=", finals, " recepção=", poses)
        return false
    var own: int = transport.multiplayer.get_unique_id()
    for id in finals:
        if id == own:
            continue
        print("LAN_SEVEN_MOTION [", role_name, "] id=", id, " ", finals[id]["role"], " início=",
            initial[id]["pos"], " fim=", finals[id]["pos"], " yaw=", finals[id]["yaw"], " pacotes=", poses[id]["count"])
    _mark("observed", {"peers": _proxies().keys()})
    return _ok(await _wait(func() -> bool: return _all("observed")), "42 observações direcionais antes da saída")


func _leave_reenter() -> bool:
    var departing_id := int(_read(DEPARTING, "ready").get("id", 0))
    if role_name == DEPARTING:
        var before := String(manager.current_id)
        manager.cancel_lan()
        if not _ok(await _wait(_menu_ready), "visitante 6 saiu pelo fluxo real, retornou ao menu"):
            return false
        _mark("left", {"id": departing_id})
        if not _ok(await _wait(func() -> bool: return _all("removed", DEPARTING)),
                "os seis restantes confirmaram remoção seletiva"):
            return false
        poses.clear()
        exits.clear()
        last_problem = ""
        if not _ok(manager.join_lan(ADDRESS, port, invite) == OK, "visitante 6 abriu outra conexão ao mesmo anfitrião"):
            return false
        if not await _standing("rejoined"):
            return false
        var after := String(manager.current_id)
        if secure:
            if not _ok(before == after and after == saves.LAN_GUEST_RUNTIME_ID
                    and String(saves.world_path(after)).is_empty(), "mesmo mundo virtual ao voltar, sem pasta de visitante"):
                return false
        elif not _ok(before != after, "a reentrada tem um sandbox diferente"):
            return false
    else:
        var survivors := _collect("moved", DEPARTING)
        var selective := func() -> bool:
            if not _seen(DEPARTING, "left") or int(exits.get(departing_id, 0)) != 1 or not _matches(survivors):
                return false
            var remaining := _proxies()
            for id in remaining:
                if remaining[id].get_instance_id() != int(initial_nodes.get(id, 0)) or exits.has(id):
                    return false
            return not remaining.has(departing_id)
        if not _ok(survivors.size() == 6 and await _wait(selective),
                "saída de %d removeu só seu avatar e conservou os outros cinco" % departing_id):
            return false
        _mark("removed", {"id": departing_id, "remaining": _proxies().keys()})
        if not _ok(await _wait(func() -> bool: return _seen(DEPARTING, "rejoined")), "visitante 6 reabriu GameWorld"):
            return false
    var now := _collect("moved", DEPARTING)
    var newcomer := _read(DEPARTING, "rejoined")
    var new_id := int(newcomer.get("id", 0))
    if not _ok(now.size() == 6 and new_id > 1 and not now.has(new_id)
            and _vector(newcomer.get("pos")).is_finite(), "ID da reentrada não duplica nenhum dos seis restantes"):
        return false
    now[new_id] = newcomer
    if not _ok(await _wait(func() -> bool: return _matches(now)),
            "topologia de sete restaurada: antigo=%d novo=%d remotos=%s" % [departing_id, new_id, str(_proxies().keys())]):
        return false
    if role_name != DEPARTING:
        var remaining := _proxies()
        for id in remaining:
            if id != new_id and not _ok(remaining[id].get_instance_id() == int(initial_nodes.get(id, 0)),
                    "proxy sobrevivente reutilizado sem duplicata: %d" % id):
                return false
    _mark("reentry_observed", {"new_id": new_id, "peers": _proxies().keys()})
    return _ok(await _wait(func() -> bool: return _all("reentry_observed")), "sete participantes confirmaram a reentrada")


func _close_sessions() -> bool:
    if role_name == "host":
        _mark("closing")
        manager.cancel_lan()
        if not _ok(await _wait(_menu_ready), "anfitrião encerrou a sessão pelo Game e voltou ao menu"):
            return false
        return _ok(await _wait(func() -> bool: return _all("closed", "host")), "todos os seis visitantes confirmaram o fechamento")
    var host_closed := func() -> bool:
        return _seen("host", "closing") and _menu_ready() and "desconectou" in last_problem.to_lower()
    if not _ok(await _wait(host_closed), "o encerramento do host levou o visitante ao menu"):
        return false
    _mark("closed")
    return true


func _publish_private_invites() -> bool:
    var seen := {}
    for who in ROLES.slice(1):
        var token: String = transport.lan_invite()
        var digest := token.sha256_text()
        if token.is_empty() or seen.has(digest):
            return false
        seen[digest] = true
        # O shell exige OUT_DIR privado e define umask 077. Nunca logue o token.
        if not Storage.atomic_write_bytes(out_dir.path_join(who + ".invite"), token.to_utf8_buffer()):
            return false
    return true


func _take_private_invite() -> bool:
    var path := out_dir.path_join(role_name + ".invite")
    invite = FileAccess.get_file_as_string(path).strip_edges()
    return not invite.is_empty() and DirAccess.remove_absolute(path) == OK


func run() -> void:
    var args := OS.get_cmdline_user_args()
    secure = OS.get_environment("SECURE_LAN") == "1"
    began = Time.get_ticks_msec()
    out_dir = OS.get_environment("OUT_DIR").simplify_path()
    if args.size() == 2 and args[0] == "host" and args[1].is_valid_int():
        role_name = "host"
        port = args[1].to_int()
    elif args.size() == 3 and args[0] == "guest" and args[1].is_valid_int() and args[2].is_valid_int():
        slot = args[1].to_int()
        role_name = "guest-%d" % slot
        port = args[2].to_int()
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var actual := ProjectSettings.globalize_path("user://").simplify_path()
    if (not ROLES.has(role_name) or port < 1024 or port > 65535 or not out_dir.begins_with("/tmp/")
            or not DirAccess.dir_exists_absolute(out_dir) or disposable != out_dir.path_join(role_name).path_join("data")
            or not actual.begins_with(disposable.trim_suffix("/") + "/")):
        printerr("LAN_SEVEN_FAIL [args] Execute com check_lan_seven.sh e perfis descartáveis dentro de OUT_DIR.")
        quit(2)
        return
    manager = root.get_node("Game")
    saves = root.get_node("SaveManager")
    transport = root.get_node("Lan")
    transport.remote_pose.connect(_remember_pose)
    transport.remote_left.connect(_remember_left)
    manager.lan_status.connect(func(message: String) -> void:
        last_status = message
        print("LAN_SEVEN_STATUS [", role_name, "] ", message))
    manager.lan_failed.connect(func(message: String) -> void:
        last_problem = message
        print("LAN_SEVEN_EVENT [", role_name, "] ", message))
    var witness := _normal_witness()
    var ok := _ok(not witness.is_empty(), "testemunha normal criada fora do sandbox")
    if ok:
        _mark("fixture", {"normal_path": witness})
        ok = _ok(await _wait(func() -> bool: return _seen(role_name, "launch"), PREP_MS), "snapshot externo do save normal pronto")
    if ok and role_name == "host":
        var result: int = manager.host_lan_persistent(SEED, port, ADDRESS, 7) if secure else manager.host_lan(SEED, port, ADDRESS, 7)
        ok = _ok(result == OK, "host abriu WSS em loopback" if secure else "host abriu UDP na interface de loopback")
        if ok and secure:
            ok = _ok(_publish_private_invites(), "seis convites distintos em arquivos privados")
        if ok:
            print("LAN_SEVEN_HOST_LISTENING ", ADDRESS, ":", port)
    elif ok:
        if secure:
            ok = _ok(_take_private_invite(), "convite privado lido e removido")
        if ok:
            ok = _ok(manager.join_lan(ADDRESS, port, invite) == OK, "visitante iniciou conexão por Game.join_lan")
    if ok:
        ok = await _base_and_motion()
    if ok:
        ok = await _leave_reenter()
    if ok:
        ok = await _close_sessions()
    if ok and not failing:
        print("LAN_SEVEN_OK ", role_name, " assertions=", checked, " elapsed_ms=", Time.get_ticks_msec() - began)
    else:
        manager.cancel_lan()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25, true, false, true).timeout
    quit(0 if ok and not failing else 1)
