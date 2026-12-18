extends SceneTree
## Ensaio LAN local em cinco processos (duas rodadas), sem usar perfis reais.
## Chama a operação pública de construção que os cliques usam; não simula cliques.
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")

const SEED := 1557406479
const WAIT_MS := 20_000
const ADDRESS := "127.0.0.1"
const WORLD := "res://scenes/game_world.tscn"
const MENU := "res://scenes/main_menu.tscn"
const MISS := Vector3i(0, -999, 0)
const NORMAL_FILES := ["world.json", "world.json.bak", "entities.json", "chunks/c.0.0.chk"]

var root_dir := ""
var role := ""
var stage := ""
var port := 0
var game: Node
var saves: Node
var lan: Node
var problems: Array[String] = []
var normal_dir := ""
var witness: Dictionary = {}
var events := 0
var checks := 0
var host_id := ""
var first := MISS
var second := MISS
var out_of_reach := MISS
var identity_sha := ""
var invite := ""

func _initialize() -> void:
    _run.call_deferred()


func _mark(key: String, payload: Dictionary = {}) -> void:
    if not Storage.atomic_write_bytes(root_dir.path_join(key), JSON.stringify(payload).to_utf8_buffer()):
        printerr("FAIL QA não escreveu marcador ", key)


func _has(key: String) -> bool:
    return FileAccess.file_exists(root_dir.path_join(key))


func _read(key: String) -> Dictionary:
    var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(root_dir.path_join(key)))
    return value if value is Dictionary else {}


func _expect(ok: bool, message: String) -> bool:
    print("PASS " if ok else "FAIL ", stage, "/", role, " · ", message)
    if ok:
        checks += 1
    else:
        _mark(stage + ".failure", {"reason": message, "role": role, "session_errors": problems})
    return ok


func _wait(condition: Callable, timeout_ms: int = WAIT_MS) -> bool:
    var end := Time.get_ticks_msec() + timeout_ms
    while Time.get_ticks_msec() < end:
        if condition.call():
            return true
        if _has(stage + ".failure"):
            return false
        await process_frame
    return condition.call()


func _position(v: Vector3) -> Array:
    return [v.x, v.y, v.z]


func _vec(data: Variant) -> Vector3:
    if data is Array and data.size() == 3:
        return Vector3(float(data[0]), float(data[1]), float(data[2]))
    return Vector3.INF


func _cell(data: Variant) -> Vector3i:
    var at := _vec(data)
    return Vector3i(at) if at.is_finite() else MISS


func _world_ready() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == WORLD and bool(current_scene.get("started"))


func _menu_ready() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == MENU and not game.lan_active()


func _hash_witness(path: String) -> Dictionary:
    var result := {}
    for name: String in NORMAL_FILES:
        var sha := FileAccess.get_sha256(path.path_join(name))
        if sha.length() != 64:
            return {}
        result[name] = sha
    return result


func _make_witness() -> bool:
    # O segundo anfitrião usa o mesmo disco e a mesma testemunha, mas não
    # o mesmo processo ou estado em memória.
    if stage == "restart" and role != "fresh":
        var prior := _read(role + ".witness")
        normal_dir = String(prior.get("path", ""))
        witness = prior.get("hashes", {})
        return not witness.is_empty() and witness == _hash_witness(normal_dir)
    var id: String = saves.create_world("Teste isolado " + role, 121126, Ids.MODE_SURVIVAL, 2, 2)
    if id.is_empty():
        return false
    var save_path: String = saves.world_path(id)
    var meta: Dictionary = saves.load_meta(id)
    meta["qa_lan_persistence"] = stage + "/" + role
    if not saves.save_meta(id, meta) or not saves.save_entities(id, {"qa_lan_persistence": role}):
        return false
    var generator := Terrain.new(121126, 1.0, false, 2, 1)
    var chunk := Chunk.new(0, 0)
    generator.generate_chunk(chunk)
    if not Storage.write_chunk(save_path, 0, 0, chunk.blocks):
        return false
    normal_dir = ProjectSettings.globalize_path(save_path)
    witness = _hash_witness(normal_dir)
    _mark(role + ".witness", {"path": normal_dir, "hashes": witness})
    return not witness.is_empty()


func _block(cell: Vector3i) -> int:
    if not _world_ready():
        return -1
    return current_scene.get("world").get_block(cell.x, cell.y, cell.z)


func _journal_value(edits: Variant, cell: Vector3i) -> int:
    if not edits is PackedInt32Array:
        return -1
    for i in range(0, edits.size(), 4):
        if Vector3i(edits[i], edits[i + 1], edits[i + 2]) == cell:
            return edits[i + 3]
    return -1


func _surface_cells(own: Vector3, guest: Vector3) -> Array[Vector3i]:
    var voxel: Node = current_scene.get("world")
    var center := Vector3i(own.floor())
    var result: Array[Vector3i] = []
    for dx in range(-4, 5):
        for dz in range(-4, 5):
            if not voxel.is_simulation_active(center.x + dx, center.z + dz):
                continue
            for y in range(center.y - 2, center.y + 3):
                var p := Vector3i(center.x + dx, y, center.z + dz)
                var mid := Vector3(p) + Vector3(0.5, 0.5, 0.5)
                if _block(p) != Ids.AIR or Vector2(mid.x - own.x, mid.z - own.z).length() < 1.2 \
                        or Vector2(mid.x - guest.x, mid.z - guest.z).length() < 1.2:
                    continue
                var ground := _block(p + Vector3i.DOWN)
                if ground <= Ids.AIR or not voxel.is_solid(p.x, p.y - 1, p.z) \
                        or BlockDB.shape_of(ground) != BlockDB.SHAPE_CUBE:
                    continue
                if not _clear_place_ray(voxel, own, p) or not _clear_place_ray(voxel, guest, p):
                    continue
                result.append(p)
    return result


func _clear_place_ray(voxel: Node, feet: Vector3, cell: Vector3i) -> bool:
    var eye := feet + Vector3.UP * 1.62
    var target := Vector3(cell) + Vector3(0.5, -0.03, 0.5)
    if eye.distance_to(target) > 3.85:
        return false
    var h: Dictionary = voxel.raycast(eye, target - eye, 4.5)
    return not h.is_empty() and h.get("pos") == cell + Vector3i.DOWN and h.get("normal") == Vector3i.UP


func _choose_far(guest: Vector3) -> Vector3i:
    var voxel: Node = current_scene.get("world")
    var center := Vector3i(guest.floor())
    for dx in range(9, 15):
        for dz in range(-8, 9):
            var x := center.x + dx
            var z := center.z + dz
            if not voxel.is_simulation_active(x, z):
                continue
            for y in range(center.y - 8, center.y + 9):
                if voxel.get_block(x, y, z) == Ids.AIR and voxel.is_solid(x, y - 1, z):
                    return Vector3i(x, y, z)
    return MISS


func _load_selection() -> bool:
    var data := _read("cells")
    first = _cell(data.get("first"))
    second = _cell(data.get("second"))
    out_of_reach = _cell(data.get("far"))
    return first != MISS and second != MISS and out_of_reach != MISS and first != second


func _ready_world() -> bool:
    if not _expect(await _wait(_world_ready) and bool(lan.lan_build_enabled()),
            "GameWorld real e construção LAN ativa"):
        return false
    var player: Node3D = current_scene.get("player")
    return _expect(await _wait(func() -> bool: return bool(player.get("body").on_floor)),
        "jogador apoiado em chunk gerado")


func _stock() -> int:
    return int(current_scene.call("lan_stock")) if _world_ready() else -1


func _report_pose(key: String) -> void:
    var actor: Node3D = current_scene.get("player")
    _mark(key, {"pos": _position(actor.global_position), "yaw": actor.rotation.y, "planks": _stock()})


func _restored(key: String) -> bool:
    var info := _read(key)
    var actor: Node3D = current_scene.get("player")
    return actor.global_position.distance_to(_vec(info.get("pos"))) < 0.45 \
        and absf(angle_difference(actor.rotation.y, float(info.get("yaw", -99.0)))) < 0.18 \
        and _stock() == int(info.get("planks", -1))


func _walk(yaw_after: float) -> bool:
    var world := current_scene
    var player = world.get("player")
    var at: Vector3 = player.global_position
    var cell := Vector3i(at.floor())
    var vox = world.get("world")
    var travel_to := Vector3.INF
    for direction: Vector3i in [Vector3i.RIGHT, Vector3i.BACK, Vector3i.LEFT, Vector3i.FORWARD]:
        var step := cell + direction
        if (vox.is_solid(step.x, step.y - 1, step.z)
                and vox.get_block(step.x, step.y, step.z) == Ids.AIR
                and vox.get_block(step.x, step.y + 1, step.z) == Ids.AIR):
            travel_to = Vector3(step) + Vector3(0.5, 0.0, 0.5)
            break
    if not travel_to.is_finite():
        return false
    var until := Time.get_ticks_msec() + 4500
    while Time.get_ticks_msec() < until:
        var here: Vector3 = player.global_position
        var toward := Vector2(travel_to.x - here.x, travel_to.z - here.z)
        if toward.length() <= 0.22:
            break
        player.rotation.y = atan2(-toward.x, -toward.y)
        Input.action_press("move_forward")
        await physics_frame
    Input.action_release("move_forward")
    for i in range(15):
        await physics_frame
    player.rotation.y = yaw_after
    return player.global_position.distance_to(at) > 0.62 and player.body.on_floor


func _exit_world() -> void:
    current_scene.call("_try_save_exit", false)


func _host_session() -> bool:
    if stage == "restart":
        host_id = String(_read("room").get("id", ""))
        if not _expect(not host_id.is_empty() and _load_selection()
                and _journal_value(saves.load_lan_edits(host_id), second) == Ids.PLANKS,
                "novo processo lê a edição no armazenamento antes de hospedar"):
            return false
    if not _expect(game.host_lan_persistent(SEED, port, ADDRESS, 7, host_id) == OK,
            "anfitrião abre sala de construção TLS em 127.0.0.1"):
        return false
    invite = String(lan.lan_invite())
    if not _expect(not invite.is_empty(), "anfitrião oferece convite privado da sessão"):
        return false
    _mark(stage + ".listening", {"invite": invite})
    if stage == "restart":
        var separate_invite := String(lan.lan_invite())
        if not _expect(not separate_invite.is_empty() and separate_invite != invite,
                "perfil novo recebe convite separado da pessoa que voltou"):
            return false
        _mark("restart.fresh_listening", {"invite": separate_invite})
    if not await _ready_world():
        return false
    var active_id := String(game.current_id)
    var meta: Dictionary = saves.load_meta(active_id)
    if not _expect(saves.is_lan_id(active_id) and bool(meta.get("lan_persistent", false))
            and int(meta.get("seed", 0)) == SEED, "sala persistente mantém identidade e semente LAN"):
        return false
    if stage == "restart":
        if not _expect(active_id == host_id and _block(second) == Ids.PLANKS and _block(first) == Ids.AIR,
                "anfitrião reabre o mesmo ID: tábua volta e remoção permanece"):
            return false
        if not _expect(_restored("host.saved_pose"), "posição, orientação e tábuas do anfitrião retornam do disco"):
            return false
    else:
        host_id = active_id
        _mark("room", {"id": host_id})
        if not await _first_host():
            return false
    if not _expect(await _wait(func() -> bool: return _has(stage + ".guest_done")),
            "convidado terminou a ronda e viu a mesma construção"):
        return false
    if stage == "restart" and not _expect(await _wait(func() -> bool: return _has("restart.fresh_done")),
            "outro perfil recebeu os blocos sem herdar estado de jogador"):
        return false
    if stage == "first":
        if not _expect(await _walk(0.82), "anfitrião anda pelos controles após construir"):
            return false
        _report_pose("host.saved_pose")
    _exit_world()
    return _expect(await _wait(_menu_ready), "anfitrião fecha a sala pela saída do jogo e volta ao menu")


func _first_host() -> bool:
    if not _expect(await _wait(func() -> bool: return _has("guest.ready")), "convidado carregou a mesma superfície"):
        return false
    var guest_ready := _read("guest.ready")
    var who := int(guest_ready.get("peer", 0))
    var guest_pos := _vec(guest_ready.get("pos"))
    if not _expect(who > 1 and guest_pos.is_finite()
            and await _wait(func() -> bool: return Vector3(lan.peer_position(who)).distance_to(guest_pos) < 0.6),
            "anfitrião recebeu uma pose atual do convidado"):
        return false
    var own: Vector3 = current_scene.get("player").global_position
    var candidates := _surface_cells(own, guest_pos)
    var picked := false
    for a in candidates:
        for b in candidates:
            if Vector3(a - b).length() >= 2.0:
                first = a
                second = b
                picked = true
                break
        if picked:
            break
    out_of_reach = _choose_far(guest_pos)
    if not _expect(picked and out_of_reach != MISS, "camada comum tem dois alvos visíveis e um fora de alcance"):
        print("CANDIDATOS ", candidates, " longe=", out_of_reach, " pos=", own, " guest=", guest_pos)
        return false
    _mark("cells", {"first": _position(Vector3(first)), "second": _position(Vector3(second)),
        "far": _position(Vector3(out_of_reach))})
    if not _expect(await _wait(func() -> bool: return _block(first) == Ids.PLANKS)
            and _journal_value(saves.load_lan_edits(host_id), first) == Ids.PLANKS,
            "pedido do convidado alterou o voxel real e gravou no disco do anfitrião"):
        return false
    if not _expect(await _wait(func() -> bool: return _stock() == 64)
            and current_scene.call("request_lan_build", second, Ids.PLANKS)
            and _block(second) == Ids.PLANKS and _stock() == 63,
            "anfitrião também monta tábua pela mesma ação, debitando seu saldo"):
        return false
    if not _expect(await _wait(func() -> bool: return _has("guest.saw_two")),
            "convidado recebeu as duas tábuas"):
        return false
    await create_timer(0.35).timeout
    if not _expect(current_scene.call("request_lan_build", first, Ids.AIR) and _block(first) == Ids.AIR
            and _stock() == 64 and _journal_value(saves.load_lan_edits(host_id), second) == Ids.PLANKS,
            "anfitrião remove uma tábua, recupera uma unidade e preserva a outra"):
        return false
    if not _expect(await _wait(func() -> bool: return _has("guest.far_attempt")) and _block(out_of_reach) == Ids.AIR,
            "tentativa fora de alcance não foi aplicada no anfitrião"):
        return false
    return _expect(_journal_value(saves.load_lan_edits(host_id), out_of_reach) == -1,
        "ação fora de alcance não entrou no arquivo do mundo")


func _guest_session() -> bool:
    var marker := "restart.fresh_listening" if role == "fresh" else stage + ".listening"
    if not _expect(await _wait(func() -> bool: return _has(marker)),
            "convidado recebe convite por canal de controle privado"):
        return false
    invite = String(_read(marker).get("invite", ""))
    if not _expect(not invite.is_empty() and game.join_lan(ADDRESS, port, invite) == OK,
            "convidado entra na sala TLS do anfitrião com o convite"):
        return false
    if not await _ready_world():
        return false
    if not _expect(not DirAccess.dir_exists_absolute("user://lan_sandboxes")
            and FileAccess.file_exists("user://lan_identity.key"),
            "convidado só guarda arquivo de identidade e não cria save de mundo LAN"):
        return false
    identity_sha = FileAccess.get_sha256("user://lan_identity.key")
    if stage == "first":
        _mark("guest.identity_hash", {"sha": identity_sha})
    elif role == "guest":
        if not _expect(identity_sha == _read("guest.identity_hash").get("sha", ""),
                "mesma identidade local foi reutilizada no novo processo"):
            return false
    elif not _expect(identity_sha != _read("guest.identity_hash").get("sha", ""),
            "perfil limpo traz identidade independente"):
        return false
    var player: Node3D = current_scene.get("player")
    if stage == "first":
        _mark("guest.ready", {"peer": lan.get_multiplayer().get_unique_id(), "pos": _position(player.global_position)})
    if not _expect(await _wait(func() -> bool: return _has("cells")) and _load_selection(),
            "células de teste conhecidas nos dois processos"):
        return false
    if stage == "first":
        if not await _first_guest():
            return false
    else:
        if not _expect(_block(second) == Ids.PLANKS and _block(first) == Ids.AIR,
                "novo processo convidado recebe a construção no primeiro carregamento após reinício"):
            return false
        if role == "guest":
            if not _expect(_restored("guest.saved_pose"), "mesma identidade recupera posição, orientação e 63 tábuas"):
                return false
        elif not _expect(_stock() == 64 and player.global_position.distance_to(
                _vec(_read("guest.saved_pose").get("pos"))) > 0.55,
                "perfil novo recebe 64 tábuas e não herda a posição do visitante anterior"):
            return false
    _mark(stage + "." + role + "_done")
    return _expect(await _wait(_menu_ready) and not problems.is_empty(),
        "fechamento do anfitrião devolve o convidado ao menu")


func _first_guest() -> bool:
    if not _expect(_block(first) == Ids.AIR and _block(second) == Ids.AIR and _block(out_of_reach) == Ids.AIR,
            "os alvos são ar nos chunks do convidado antes das ações"):
        return false
    if not _expect(current_scene.call("request_lan_build", first, Ids.PLANKS) and _block(first) == Ids.AIR,
            "ação do convidado pede tábua sem antecipar mutação local"):
        return false
    if not _expect(await _wait(func() -> bool: return _block(first) == Ids.PLANKS and _block(second) == Ids.PLANKS)
            and events >= 2 and await _wait(func() -> bool: return _stock() == 63),
            "convidado aplica as duas confirmações e recebe saldo de 63 tábuas"):
        return false
    _mark("guest.saw_two")
    if not _expect(await _wait(func() -> bool: return _block(first) == Ids.AIR),
            "quebra autorizada no anfitrião aparece também no convidado"):
        return false
    await create_timer(0.35).timeout
    if not _expect(not current_scene.call("request_lan_build", out_of_reach, Ids.PLANKS),
            "ação de construir fora do alcance foi recusada na entrada do jogo"):
        return false
    await create_timer(0.45).timeout
    _mark("guest.far_attempt")
    if not _expect(_block(out_of_reach) == Ids.AIR, "fora do alcance, o terreno do convidado também não muda"):
        return false
    if not _expect(await _walk(-1.21), "convidado anda via Input antes de sair"):
        return false
    _report_pose("guest.saved_pose")
    await create_timer(0.45).timeout
    _exit_world()
    if not _expect(await _wait(_menu_ready) and game.join_lan(ADDRESS, port, invite) == OK and await _ready_world(),
            "convidado sai pela saída do jogo e entra de novo no mesmo anfitrião"):
        return false
    if not _expect(_block(second) == Ids.PLANKS and _block(first) == Ids.AIR and _restored("guest.saved_pose"),
        "reentrada restaura construção, posição, orientação e saldo sem ler mapa local"):
        return false
    return _expect(not DirAccess.dir_exists_absolute("user://lan_sandboxes")
            and identity_sha == FileAccess.get_sha256("user://lan_identity.key"),
        "reentrada não criou pasta LAN no convidado")


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var userdata := ProjectSettings.globalize_path("user://").simplify_path()
    if args.size() != 4 or args[0] not in ["first", "restart"] or args[1] not in ["host", "guest", "fresh"] \
            or not String(args[3]).begins_with("/tmp/cuboterra-lan-persistence.") \
            or not disposable.begins_with(String(args[3]) + "/") \
            or not userdata.begins_with(disposable + "/"):
        printerr("FAIL use tools/check_lan_persistence.sh com perfis descartáveis")
        quit(2)
        return
    stage = args[0]
    role = args[1]
    port = int(args[2])
    root_dir = args[3]
    game = root.get_node("Game")
    saves = root.get_node("SaveManager")
    lan = root.get_node("Lan")
    game.lan_failed.connect(func(reason: String) -> void: problems.append(reason))
    if lan.has_signal("terrain_edited"):
        lan.connect("terrain_edited", func(_p: Vector3i, _id: int) -> void: events += 1)
    var success := _expect(_make_witness(), "save comum de controle preparado")
    if success:
        success = await _host_session() if role == "host" else await _guest_session()
    if success:
        success = _expect(_hash_witness(normal_dir) == witness and saves.list_worlds().size() == 1,
            "quatro arquivos do save comum intactos, sem mundo LAN na lista solo")
    if success:
        print("LAN_PERSISTENCE_OK ", stage, "/", role, " checks=", checks)
    else:
        game.cancel_lan()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25, true, false, true).timeout
    quit(0 if success else 1)
