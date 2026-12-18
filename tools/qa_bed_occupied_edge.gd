extends SceneTree
## Cuboterra: medidas das malhas reais e clique direito no Viewport (perfil descartável).
const Ids = preload("res://scripts/core/ids.gd")
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Mesher = preload("res://scripts/voxel/chunk_mesher.gd")
const Resident = preload("res://scripts/systems/resident.gd")
const Residents = preload("res://scripts/systems/residents.gd")
const BED_HEAD := Vector3i(3, 104, -4)
var game: Node3D
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failed += int(not ok)
    return ok


func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started"))


func _wait(test: Callable, timeout_ms: int) -> bool:
    var limit := Time.get_ticks_msec() + timeout_ms
    while not test.call() and Time.get_ticks_msec() < limit:
        await process_frame
    return test.call()


func _click() -> void:
    var press := InputEventMouseButton.new()
    press.button_index = MOUSE_BUTTON_RIGHT
    press.pressed = true
    root.push_input(press, true)
    var release := press.duplicate() as InputEventMouseButton
    release.pressed = false
    root.push_input(release, true)
    await physics_frame
    await physics_frame


func _voxel(cell: Vector3i, id: int) -> void:
    game.world.set_block(cell.x, cell.y, cell.z, id)


func _place_bed(index: int) -> Vector3i:
    for offset: Vector3i in Ids.BED_DIR:
        _voxel(BED_HEAD + offset, Ids.AIR)
    var foot: Vector3i = BED_HEAD + Ids.BED_DIR[index]
    _voxel(BED_HEAD, Ids.BED)
    _voxel(foot, Ids.BED_END + index)
    return foot


func _pillow(index: int) -> Vector3:
    var mesher := Mesher.new()
    var padded := PackedByteArray()
    padded.resize(801)
    padded[400 + Geo.FACE_OFF[[0, 1, 4, 5][index]]] = Ids.BED_END + index
    mesher._detail(Ids.BED, Vector3(BED_HEAD), 1.0, 0.0, Rect2(), padded, 400)
    var vertices: PackedVector3Array = mesher._ov.slice(mesher._ov.size() - 24)
    var area := AABB(vertices[0], Vector3.ZERO)
    for vertex in vertices:
        area = area.expand(vertex)
    return area.get_center() + Vector3.UP * area.size.y * .5


func _bottom(mesh: MeshInstance3D) -> float:
    return (mesh.global_transform * mesh.get_aabb()).position.y


func _npc(index: int, foot: Vector3i, pillow: Vector3, npc: Node3D) -> void:
    var town = game.residents
    var dir := Vector3(foot - BED_HEAD)
    var aisle := foot + Vector3i(dir)
    npc.room = {"head": BED_HEAD, "dir": Vector3i(dir), "aisle": aisle, "entry": aisle}
    npc._sleep()
    var face: MeshInstance3D = npc._model.get_node("Rosto")
    var torso: MeshInstance3D = npc._model.get_node("Tronco")
    var head_center := face.to_global(Vector3.UP * .27)
    var leg: Node3D = npc._model.get_child(2)
    _check(npc.sleeping and Vector2(head_center.x, head_center.z).distance_to(Vector2(pillow.x, pillow.z)) < .045
        and (leg.global_position - head_center).dot(dir) > .4 and face.global_basis.z.dot(Vector3.DOWN) > .5,
        "morador, rumo %d: cabeça no travesseiro, pernas para o pé, rosto para cima" % index)
    var torso_bottom := _bottom(torso) - BED_HEAD.y
    var face_bottom := _bottom(face) - pillow.y
    _check(torso_bottom >= .407 and torso_bottom <= .45 and face_bottom >= -.005 and face_bottom < .045,
        "morador, rumo %d: costas %.3f sobre colchão .410; cabeça %.3f acima do travesseiro" % [index, torso_bottom, face_bottom])
    npc.choose(1)
    _check(not npc.sleeping and not npc.body.overlaps(game.world, npc.global_position),
        "morador, rumo %d: acorda fora de bloco sólido" % index)
    town.untrack(npc)


func _player(index: int, target: Vector3i, foot: Vector3i, pillow: Vector3, view: int) -> void:
    var player = game.player
    var dir := Vector3(foot - BED_HEAD)
    var side := dir.cross(Vector3.UP)
    var start := Vector3(target) + Vector3(.5, .001, .5) + side * 1.7
    player.teleport(start)
    while player.camera_view != view:
        player.cycle_camera()
    var aim_at := Vector3(target) + Vector3(.5, .33, .5)
    var offset: Vector3 = aim_at - player.eye_position()
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
    await physics_frame
    await physics_frame
    game.sky.time_of_day = .92
    await _click()
    if not _check(player.frozen and game.interaction.resting_head == BED_HEAD,
        "jogador, rumo %d: clique em %s entra no repouso no modo de câmera %d" % [index, "cabeceira" if target == BED_HEAD else "pé", view]):
        return
    var head: Vector3 = player._avatar_head.global_position
    var feet: Vector3 = player._avatar_legs[0].to_global(Vector3(0, -.55, 0))
    var torso: MeshInstance3D = player._avatar.get_child(0)
    var face: MeshInstance3D = player._face_box
    _check(Vector2(head.x, head.z).distance_to(Vector2(pillow.x, pillow.z)) < .045
        and (feet - head).dot(dir) > 1.2 and face.global_basis.z.dot(Vector3.DOWN) > .3,
        "jogador, rumo %d: cabeça no travesseiro e pose deitada" % index)
    var torso_bottom := _bottom(torso) - BED_HEAD.y
    var face_bottom := _bottom(face) - pillow.y
    _check(torso_bottom >= .407 and torso_bottom <= .445 and face_bottom >= -.01 and face_bottom < .045,
        "jogador, rumo %d: costas %.3f sobre colchão .410; cabeça %.3f acima do travesseiro" % [index, torso_bottom, face_bottom])
    _check(player.camera.is_current() and not game.world.is_solid(floori(player.camera.global_position.x),
        floori(player.camera.global_position.y), floori(player.camera.global_position.z)),
        "jogador, rumo %d: câmera ativa no quarto abaixo do teto" % index)
    _check(await _wait(func() -> bool: return not player.frozen, 2500)
        and player.camera_view == view and player._avatar.visible == (view != 0)
        and player.input_enabled and player.global_position.distance_to(start) < .03
        and not player.body.overlaps(game.world, player.global_position),
        "jogador, rumo %d: acorda seguro, com câmera e movimento restaurados" % index)


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("CAMAS %d/%d" % [passed, passed + failed])
    quit(int(failed > 0))


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    var saves := root.get_node("SaveManager")
    var key: String = saves.create_world("QA cama", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(root.get_node("Game").start_world(key) and await _wait(_ready_world, 25000), "cena real carregada em mundo descartável"):
        await _finish()
        return
    game = current_scene
    game.world.set_process(false)
    game.player.set_physics_process(false)
    game.residents.set_process(false)
    for x in range(-1, 9):
        for z in range(-9, 2):
            _voxel(Vector3i(x, 103, z), Ids.STONE)
            _voxel(Vector3i(x, 104, z), Ids.AIR)
            _voxel(Vector3i(x, 105, z), Ids.AIR)
            _voxel(Vector3i(x, 106, z), Ids.STONE)
    var npc := Resident.new()
    game.residents.add_child(npc)
    var citizen := Residents.profile(112338, Vector2i.ZERO, 9)
    npc.setup(game.residents, citizen, BED_HEAD, BED_HEAD, BED_HEAD, BED_HEAD)
    npc.set_physics_process(false)
    Engine.time_scale = 3.0
    for index in 4:
        var foot := _place_bed(index)
        var pillow := _pillow(index)
        _npc(index, foot, pillow, npc)
        npc.set_physics_process(false)
        await _player(index, BED_HEAD if index % 2 == 0 else foot, foot, pillow, [0, 1, 2, 0][index])
    var foot := _place_bed(0)
    var aisle := foot + Vector3i.RIGHT
    npc.room = {"head": BED_HEAD, "dir": Vector3i.RIGHT, "aisle": aisle, "entry": aisle}
    game.residents.people[100000] = npc
    npc._sleep()
    var pos := Vector3(BED_HEAD) + Vector3(.5, .001, 2.2)
    game.player.teleport(pos)
    var offset: Vector3 = Vector3(BED_HEAD) + Vector3(.5,.33,.5) - game.player.eye_position()
    game.player.rotation.y = atan2(-offset.x, -offset.z)
    game.player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
    game.sky.time_of_day = .92
    var notices: Array[String] = []
    game.interaction.message.connect(func(line: String): notices.append(line))
    await physics_frame
    await physics_frame
    await _click()
    _check(npc.sleeping and game.interaction.resting_head.y == -1 and not game.player.frozen and "Esta cama está ocupada." in notices,
        "clique de jogo recusa cama ocupada, mantém controles do jogador")
    _voxel(aisle, Ids.STONE)
    _voxel(aisle + Vector3i.UP, Ids.STONE)
    npc.choose(1)
    _check(not npc.sleeping and not npc.body.overlaps(game.world, npc.global_position),
        "morador acorda fora do corredor bloqueado; posição %s" % npc.global_position)
    npc._sleep()
    var side := Vector3i(0, 0, 1)
    var exits: Array[Vector3i] = [aisle, foot + side, foot - side,
        BED_HEAD + side, BED_HEAD - side, BED_HEAD + Vector3i.LEFT]
    for exit in exits:
        _voxel(exit, Ids.STONE)
        _voxel(exit + Vector3i.UP, Ids.STONE)
    var bed_pos: Vector3 = npc.global_position
    npc.choose(1)
    _check(npc.sleeping and npc.global_position == bed_pos,
        "sem saída disponível: continua deitado sem mover a colisão para dentro da parede")
    _voxel(aisle, Ids.AIR)
    _voxel(aisle + Vector3i.UP, Ids.AIR)
    await physics_frame
    await physics_frame
    _check(not npc.sleeping and not npc.body.overlaps(game.world, npc.global_position)
        and Vector3i(npc.global_position.floor()) == aisle,
        "reabrir passagem acorda por sinal de alteração, sem varrer o mundo")
    game.residents.people.erase(100000)
    npc.queue_free()
    game.inventory.add_item(Ids.COBBLE, 3)
    var key_now: String = game.world_id
    game._leave_to_menu()
    _check(await _wait(func() -> bool: return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main_menu.tscn", 10000),
        "saída salva após recusar cama ocupada/acordar")
    if root.get_node("Game").start_world(key_now) and await _wait(_ready_world, 25000):
        game = current_scene
        _check(game.inventory.count_of(Ids.COBBLE) == 3 and game.player.input_enabled and not game.player.frozen,
            "reabre mesmo mundo com mochila e controles intactos")
    else:
        _check(false, "reabre mesmo mundo")
    await _finish()
