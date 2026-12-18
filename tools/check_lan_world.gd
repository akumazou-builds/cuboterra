extends SceneTree
## Uma das duas instâncias REAIS do check_lan_loopback.sh em 127.0.0.1.
## Não testa servidores públicos, alterações compartilhadas ou desempenho gráfico.

const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const MAX_WAIT_MSEC := 38_000

var control := ""
var role := ""
var port := 0
var game_manager: Node
var saves: Node
var transport: Node
var pose_by_peer: Dictionary = {}
var left_ids: Array[int] = []
var status_messages: Array[String] = []
var fail_messages: Array[String] = []
var failed := 0
var first_peer_id := 0
var first_peer_instance := 0


func _initialize() -> void:
    run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", role, " · ", label)
    failed += int(not ok)
    if not ok and not control.is_empty():
        _mark("%s.failure" % role, {"reason": label, "statuses": status_messages, "falhas": fail_messages})
    return ok


func _mark(name: String, payload := {}) -> void:
    var out := control.path_join(name)
    if not Storage.atomic_write_bytes(out, JSON.stringify(payload).to_utf8_buffer()):
        printerr("Falha ao escrever marcador de QA ", out)


func _marked(name: String) -> bool:
    return FileAccess.file_exists(control.path_join(name))


func _read(name: String) -> Dictionary:
    var value = JSON.parse_string(FileAccess.get_file_as_string(control.path_join(name)))
    return value if value is Dictionary else {}


func _vec(value: Variant) -> Vector3:
    if value is Array and value.size() == 3:
        return Vector3(float(value[0]), float(value[1]), float(value[2]))
    return Vector3.INF


func _xyz(at: Vector3) -> Array:
    return [at.x, at.y, at.z]


func _other_role() -> String:
    return "guest" if role == "host" else "host"


func _wait_until(condition: Callable, timeout_msec := MAX_WAIT_MSEC) -> bool:
    var until := Time.get_ticks_msec() + timeout_msec
    while Time.get_ticks_msec() < until:
        if condition.call():
            return true
        if _marked("%s.failure" % _other_role()):
            return false
        await physics_frame
    return condition.call()


func _remember_pose(peer_id: int, position: Vector3, yaw: float) -> void:
    var trace: Dictionary = pose_by_peer.get(peer_id, {"count": 0})
    trace["count"] += 1
    trace["pos"] = position
    trace["yaw"] = yaw
    pose_by_peer[peer_id] = trace


func _closed_peer(peer_id: int) -> void:
    left_ids.append(peer_id)
    pose_by_peer.erase(peer_id)
    print("LAN PEER LEFT ", role, " peer=", peer_id)


func _make_normal_witness() -> String:
    var world_id: String = saves.create_world("Testemunha normal LAN " + role, 121126, Ids.MODE_SURVIVAL, 2, 2)
    if world_id.is_empty():
        return ""
    var raw_dir: String = saves.world_path(world_id)
    var meta: Dictionary = saves.load_meta(world_id)
    # Salva de novo para materializar também um backup v3 de referência.
    meta["qa_sentinel"] = role
    if not saves.save_meta(world_id, meta) or not saves.save_entities(world_id, {"qa_sentinel": role}):
        return ""
    var gen := Terrain.new(121126, 1.0, false, 2, 1)
    var chunk := Chunk.new(0, 0)
    gen.generate_chunk(chunk)
    if not Storage.write_chunk(raw_dir, 0, 0, chunk.blocks):
        return ""
    var read := Storage.read_checked(raw_dir, 0, 0)
    if int(read.error) != OK or int(read.format) != Storage.FORMAT_CBT1 or read.blocks != chunk.blocks:
        return ""
    return ProjectSettings.globalize_path(raw_dir)


func _world_live() -> bool:
    var scene := current_scene
    return (is_instance_valid(scene) and scene.scene_file_path == "res://scenes/game_world.tscn"
        and bool(scene.get("started")))


func _menu_idle() -> bool:
    return (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main_menu.tscn"
        and not game_manager.lan_active())


func _find_proxy(world: Node, peer_id: int) -> Node3D:
    # A cena mantém os avatares por peer; o teste não cria um proxy próprio.
    return world.get_node_or_null("LanAvatars/Peer_%d" % peer_id) as Node3D


func _verify_single_remote(peer_id: int, world: Node) -> bool:
    if pose_by_peer.size() != 1:
        return false
    var avatar := _find_proxy(world, peer_id)
    var container := world.get_node_or_null("LanAvatars")
    return is_instance_valid(avatar) and not avatar.is_queued_for_deletion() and is_instance_valid(container) \
        and container.get_child_count() == 1 and int(avatar.get_meta("lan_peer_id", 0)) == peer_id


func _check_session(seed_expected: int) -> bool:
    if not _check(await _wait_until(func() -> bool: return _world_live() or not fail_messages.is_empty())
            and _world_live(), "cena GameWorld pronta pela estrada real do Game"):
        return false
    var active_id := String(game_manager.current_id)
    var save: Dictionary = saves.load_meta(active_id)
    var path: String = saves.world_path(active_id)
    var normal_before: Array = saves.list_worlds()
    if not _check(game_manager.lan_active() and saves.is_lan_id(active_id)
            and path.begins_with("user://lan_sandboxes/") and int(current_scene.get("world").seed_value) == seed_expected
            and bool(save.get("lan_sandbox", false)) and int(save.get("seed", 0)) == seed_expected
            and saves.chunk_format(save) == Storage.FORMAT_CBT1 and normal_before.size() == 1
            and not String(normal_before.front().id).begins_with(":lan:"),
        "semente negociada no sandbox CBT1, fora da lista doméstica"):
        return false
    var menu: Control = current_scene.get("pause_menu")
    if not _check(is_instance_valid(menu) and bool(menu.get("lan_explore")), "menu de pausa configurado para exploração LAN"):
        return false
    var expected := "127.0.0.1:%d" % port
    return _check(expected in String(menu.get("lan_session_hint")),
        "menu de pausa conserva o endereço e a porta da sessão")


func _walk_input(world: Node) -> bool:
    var player = world.get("player")
    await _wait_until(func() -> bool: return player.body.on_floor, 2500)
    var here: Vector3 = player.global_position
    var cell := Vector3i(here.floor())
    var voxel = world.get("world")
    var directions: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.BACK, Vector3i.LEFT, Vector3i.FORWARD]
    if role == "guest":
        directions = [Vector3i.LEFT, Vector3i.FORWARD, Vector3i.RIGHT, Vector3i.BACK]
    var goal := Vector3.INF
    for direction: Vector3i in directions:
        var first := cell + direction
        if (voxel.is_solid(first.x, first.y - 1, first.z) and not voxel.is_solid(first.x, first.y, first.z)
                and not voxel.is_solid(first.x, first.y + 1, first.z) and voxel.is_simulation_active(first.x, first.z)):
            goal = Vector3(first) + Vector3(0.5, 0.0, 0.5)
            break
    if not goal.is_finite():
        return false
    var elapsed := Time.get_ticks_msec() + 3700
    while Time.get_ticks_msec() < elapsed:
        var at: Vector3 = player.global_position
        var delta := Vector2(goal.x - at.x, goal.z - at.z)
        if delta.length() <= 0.25:
            break
        player.rotation.y = atan2(-delta.x, -delta.y)
        player.head.rotation.x = 0.0
        Input.action_press("move_forward")
        await physics_frame
    Input.action_release("move_forward")
    for i in range(12):
        await physics_frame
    var end: Vector3 = player.global_position
    return Vector2(end.x - here.x, end.z - here.z).length() > 0.58 and player.body.on_floor and not player.flying


func _exercise_poses(world: Node) -> bool:
    if not _check(await _wait_until(func() -> bool: return pose_by_peer.size() == 1),
            "recebe pose UDP do outro processo"):
        return false
    var peer_id := int(pose_by_peer.keys().front())
    if not _check(await _wait_until(func() -> bool: return _verify_single_remote(peer_id, world), 4000),
            "um avatar remoto real aparece na cena"):
        return false
    var spawn: Vector3 = world.get("player").global_position
    _mark("%s.pose_ready" % role, {"peer": peer_id, "initial": _xyz(spawn)})
    if not _check(await _wait_until(func() -> bool: return _marked("%s.pose_ready" % _other_role())),
            "duas instâncias estão no mesmo ponto de controle antes dos movimentos"):
        return false
    if not _check(await _walk_input(world), "andou pelo Input.move_forward em chão carregado, sem alterar posição por API"):
        return false
    var at: Vector3 = world.get("player").global_position
    _mark("%s.moved" % role, {"pos": _xyz(at), "yaw": world.get("player").rotation.y, "peer": peer_id})
    if not _check(await _wait_until(func() -> bool: return _marked("%s.moved" % _other_role())),
            "o outro processo percorreu sua própria rota de Input"):
        return false
    var their := _read("%s.moved" % _other_role())
    var initial := _vec(_read("%s.pose_ready" % _other_role()).get("initial"))
    var wanted := _vec(their.get("pos"))
    if not _check(wanted.is_finite() and initial.is_finite() and initial.distance_to(wanted) > 0.58,
            "marcador do outro jogador confirma deslocamento real"):
        return false
    var received := func() -> bool:
        if not _verify_single_remote(peer_id, world):
            return false
        var trace: Dictionary = pose_by_peer[peer_id]
        var avatar := _find_proxy(world, peer_id)
        return (int(trace.count) >= 2 and Vector3(trace.pos).distance_to(wanted) < 0.48
            and avatar.global_position.distance_to(wanted) < 0.52
            and absf(angle_difference(float(trace.yaw), float(their.get("yaw", PI)))) < 0.35)
    if not _check(await _wait_until(received, 7500), "avatar percorre posição e rotação recebidas por rede"):
        print("LAN POSE wanted ", wanted, " received ", pose_by_peer, " proxy ", _find_proxy(world, peer_id))
        return false
    first_peer_id = peer_id
    first_peer_instance = _find_proxy(world, peer_id).get_instance_id()
    _mark("%s.verified_pose" % role, {"peer": peer_id, "poses": pose_by_peer[peer_id].count})
    return _check(await _wait_until(func() -> bool: return _marked("%s.verified_pose" % _other_role())),
        "duas validações de pose concluídas antes de desconectar")


func _host() -> bool:
    if not _check(game_manager.host_lan(SEED, port, "127.0.0.1") == OK,
            "Game.host_lan abriu o socket de loopback explícito"):
        return false
    _mark("host.bound")
    if not await _check_session(SEED):
        return false
    var world := current_scene
    if not await _exercise_poses(world):
        return false
    var guest_id := first_peer_id
    var peer_instance := first_peer_instance
    if not _check(await _wait_until(func() -> bool:
        return left_ids.has(guest_id) and not is_instance_valid(_find_proxy(world, guest_id)) and _marked("guest.left")),
        "evento de saída recebido; avatar anterior removido e anfitrião permanece"):
        return false
    _mark("host.cleaned")
    if not _check(await _wait_until(func() -> bool: return _marked("guest.rejoined") and pose_by_peer.size() == 1),
            "mesmo visitante reentra depois da limpeza do slot"):
        return false
    var next_id := int(pose_by_peer.keys().front())
    if not _check(await _wait_until(func() -> bool: return _verify_single_remote(next_id, world))
            and _find_proxy(world, next_id).get_instance_id() != peer_instance,
            "reentrada só cria um novo avatar, sem reaproveitar o anterior"):
        return false
    _mark("host.closing")
    game_manager.cancel_lan()
    if not _check(await _wait_until(_menu_idle), "anfitrião volta ao menu ao fechar sessão"):
        return false
    return _check(await _wait_until(func() -> bool: return _marked("guest.closed")),
        "visitante remoto observou o fim da sessão e voltou ao menu")


func _guest() -> bool:
    if not _check(await _wait_until(func() -> bool: return _marked("host.bound"))
            and game_manager.join_lan("127.0.0.1", port) == OK,
            "Game.join_lan inicia conexão ao processo anfitrião"):
        return false
    if not await _check_session(SEED):
        return false
    var before := String(game_manager.current_id)
    if not await _exercise_poses(current_scene):
        return false
    game_manager.cancel_lan()
    if not _check(await _wait_until(_menu_idle), "saída voluntária do visitante retorna ao menu"):
        return false
    _mark("guest.left")
    if not _check(await _wait_until(func() -> bool: return _marked("host.cleaned"))
            and game_manager.join_lan("127.0.0.1", port) == OK, "voltou à mesma sessão pela conexão real"):
        return false
    if not await _check_session(SEED):
        return false
    if not _check(String(game_manager.current_id) != before, "a reentrada criou outro sandbox, não abriu o arquivo anterior"):
        return false
    _mark("guest.rejoined")
    if not _check(await _wait_until(func() -> bool: return _marked("host.closing") and _menu_idle() and not fail_messages.is_empty())
            and "desconectou" in fail_messages.back().to_lower(),
            "fechamento do host sinaliza desconexão no cliente e o devolve ao menu"):
        return false
    _mark("guest.closed")
    return true


func run() -> void:
    var args := OS.get_cmdline_user_args()
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var real_user := ProjectSettings.globalize_path("user://").simplify_path()
    if (args.size() != 3 or args[0] not in ["host", "guest"] or not args[1].is_valid_int()
            or not args[2].simplify_path().begins_with("/tmp/") or not disposable.begins_with("/tmp/")
            or not real_user.begins_with(disposable.trim_suffix("/") + "/")):
        printerr("Execute check_lan_loopback.sh com dois perfis locais descartáveis.")
        quit(2)
        return
    role = args[0]
    port = int(args[1])
    control = args[2].simplify_path()
    if not control.get_file().begins_with("cuboterra-lan-qa.") or not DirAccess.dir_exists_absolute(control):
        quit(2)
        return
    transport = root.get_node("Lan")
    game_manager = root.get_node("Game")
    saves = root.get_node("SaveManager")
    transport.remote_pose.connect(_remember_pose)
    transport.remote_left.connect(_closed_peer)
    game_manager.lan_status.connect(func(m: String) -> void:
        status_messages.append(m)
        print("LAN STATUS ", role, " ", m))
    game_manager.lan_failed.connect(func(m: String) -> void:
        fail_messages.append(m)
        print("LAN EVENT ", role, " ", m))
    var normal_path := _make_normal_witness()
    var ok := _check(not normal_path.is_empty(), "testemunha normal v3/CBT1 com manifesto, backup, entidade e chunk")
    if ok:
        _mark("%s.fixture" % role, {"normal_path": normal_path})
        ok = _check(await _wait_until(func() -> bool: return _marked("launch")), "snapshots dos saves normais prontos")
    if ok:
        if role == "host":
            ok = await _host()
        else:
            ok = await _guest()
    game_manager.cancel_lan()
    root.get_node("Sfx").stop_playback()
    print("LAN RESULT ", role, " passou=", ok and failed == 0, " falhas=", failed, " saídas=", left_ids.size())
    await create_timer(0.2).timeout
    quit(0 if ok and failed == 0 else 1)
