extends SceneTree
## Exercita mira, colocação e sinal do mundo real, além de cache e AABB das malhas.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Look = preload("res://scripts/systems/industrial_look.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const SWITCH := Vector3i(-2, 100, -7)
const WIRE := Vector3i(-1, 100, -7)
const CORNER := Vector3i(0, 100, -7)
const TIP := Vector3i(0, 100, -6)
const HIGH := Vector3i(0, 101, -5)
const CONDUCTOR := Vector3i(3, 100, -7)
const BATTERY := Vector3i(4, 100, -7)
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


func _wait(pred: Callable, timeout_ms := 3500) -> bool:
    var until := Time.get_ticks_msec() + timeout_ms
    while not pred.call() and Time.get_ticks_msec() < until:
        await physics_frame
    return pred.call()


func _aim(at: Vector3, point: Vector3) -> void:
    game.player.teleport(at)
    var d: Vector3 = point - game.player.eye_position()
    game.player.rotation.y = atan2(-d.x, -d.z)
    game.player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _click() -> void:
    var e := InputEventMouseButton.new()
    e.button_index = MOUSE_BUTTON_RIGHT
    e.pressed = true
    root.push_input(e, true)
    await physics_frame
    await physics_frame
    e = e.duplicate()
    e.pressed = false
    root.push_input(e, true)
    await physics_frame
    await physics_frame


func _place(item: int, point: Vector3i) -> bool:
    await create_timer(.23).timeout
    game.inventory.slots[0] = Stack.new(item, 1)
    game.inventory.changed.emit()
    game.interaction.select(0)
    var side := Vector3(.5, .001, -1.45)
    if point == SWITCH:
        side = Vector3(-1.25, .001, .5)
    elif point == TIP:
        side = Vector3(.5, .001, 2.0)
    elif point == HIGH:
        side = Vector3(2.4, .001, .5)
    _aim(Vector3(point) + side, Vector3(point) + Vector3(.5, -.05, .5))
    if not await _wait(func() -> bool: return game.interaction.target.get("pos") == point + Vector3i.DOWN):
        print("DIAG mira de ", point, " encontrou ", game.interaction.target)
        return false
    await _click()
    if game.industry.kit_at(point) != item:
        print("DIAG clique ", point, " ", game.interaction.target, " bloco ", game.world.get_block(point.x, point.y, point.z))
    return game.industry.kit_at(point) == item


func _toggle() -> void:
    game.inventory.slots[0] = null
    game.inventory.changed.emit()
    _aim(Vector3(SWITCH) + Vector3(.5, .001, -1.4), Vector3(SWITCH) + Vector3(.5, .62, .5))
    if await _wait(func() -> bool: return game.interaction.target.get("pos") == SWITCH):
        await _click()


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("VISUAL DO CIRCUITO %d/%d" % [passed, passed + failed])
    quit(int(failed > 0))


func _export_preview() -> void:
    var gallery := Node3D.new()
    root.add_child(gallery)
    var atlas := StandardMaterial3D.new()
    atlas.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    atlas.albedo_texture = Atlas.get_texture()
    atlas.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    var slate := StandardMaterial3D.new()
    slate.albedo_color = Color("#52565c")
    var floor_mat := StandardMaterial3D.new()
    floor_mat.albedo_color = Color("#343841")
    for row in 2:
        var active := row == 1
        for i in 4:
            var sign_place := Vector3(float(i)-4.5,0.5, float(row)*2.45)
            var power_place := Vector3(float(i)+1.5,0.5, float(row)*2.45)
            var f := MeshInstance3D.new()
            var box := BoxMesh.new()
            box.size = Vector3(.98,1.5 if i == 3 else .5,.96)
            f.mesh = box
            f.material_override = floor_mat
            gallery.add_child(f)
            f.position = sign_place + Vector3.UP*(.25 if i == 3 else -.25)
            var mask: int = [2, 10, 8 | (1 << 7), 1 << 13][i]
            _preview_mesh(gallery, Look.signal_cable_mesh(mask, active, true), atlas,
                sign_place + (Vector3.UP if i == 3 else Vector3.ZERO))
            var base := MeshInstance3D.new()
            base.mesh = BoxMesh.new()
            base.material_override = slate
            gallery.add_child(base)
            base.position = power_place + Vector3.UP*.5
            _preview_mesh(gallery, Look.conductor_mesh(2 if i == 0 else (8 if i == 3 else 10), active, true), atlas, power_place)
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    var ok := document.append_from_scene(gallery, state)
    if ok == OK:
        ok = document.write_to_filesystem(state, "user://circuit-preview.glb")
    _check(ok == OK, "malhas reais exportadas para visualização externa")
    gallery.queue_free()


func _preview_mesh(gallery: Node3D, mesh: ArrayMesh, material: Material, at: Vector3) -> void:
    var copy := ArrayMesh.new()
    var arrays := mesh.surface_get_arrays(0)
    # O canal COLOR contém iluminação do shader do jogo, não cor artística.
    arrays[Mesh.ARRAY_COLOR] = null
    copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var node := MeshInstance3D.new()
    gallery.add_child(node)
    node.mesh = copy
    node.material_override = material
    node.position = at


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not (dir.begins_with("/tmp/") or "/qa/perf/data-test015-" in dir) or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(dir + "/"):
        quit(2)
        return
    var straight := Look.signal_cable_mesh(10, false, true)
    var corner := Look.signal_cable_mesh(9, false, true)
    var rise := Look.signal_cable_mesh(1 << 7, true, true)
    _check(straight == Look.signal_cable_mesh(10, false, true), "variante não gera nova malha")
    _check(straight != corner and straight != Look.signal_cable_mesh(10, true, true), "máscara e estado mudam trilha")
    _check(straight.get_aabb().end.y <= .57 and rise.get_aabb().end.y >= 1.525,
        "trilha fina no plano e montante contínuo na rampa: %s %s" % [straight.get_aabb(), rise.get_aabb()])
    var base_aabb := Look.conductor_mesh(10, true, true).get_aabb()
    _check(base_aabb.position.y >= 1.0 and base_aabb.end.y <= 1.07, "condutor tem barramentos finos sobre o bloco original: %s" % base_aabb)
    if OS.get_cmdline_user_args().has("gallery"):
        _export_preview()
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("QA Fiação", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(session.start_world(id) and await _wait(func() -> bool:
            return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.started), 30000), "cena real carregou"):
        await _finish()
        return
    game = current_scene
    for x in range(-5, 7):
        for z in range(-10, -4):
            game.world.set_block(x, 99, z, Ids.STONE)
    var placed := await _place(Ids.INDUSTRIAL_SWITCH, SWITCH)
    for cell in [WIRE, CORNER, TIP]:
        placed = (await _place(Ids.INDUSTRIAL_CABLE, cell)) and placed
    var industry: Node = game.industry
    if not _check(placed, "instala alavanca e três cabos no piso com o botão direito"):
        await _finish()
        return
    await _wait(func() -> bool: return industry._visible_wire_connections(CORNER) == 9)
    _check(industry._visible_wire_connections(WIRE) == 10 and industry._visible_wire_connections(CORNER) == 9
        and industry._visible_wire_connections(TIP) == 4, "reto, curva e ponta ficam conectados somente a peças reais")
    var lever_before: Mesh = industry._views[SWITCH].mesh
    _check(lever_before.get_aabb().end.y > 1.22, "braço da alavanca aparece sobre o chassi")
    var before: Mesh = industry._views[CORNER].mesh
    await _toggle()
    _check(await _wait(func() -> bool: return industry.get_row(TIP).level), "clique na alavanca liga o cabo pela curva")
    var lever_after: Mesh = industry._views[SWITCH].mesh
    _check(lever_after != lever_before and lever_after.get_aabb().end.y > lever_before.get_aabb().end.y + .035,
        "clique muda altura/inclinação da manopla no topo, não só cor")
    var sky: bool = game.world.sky_exposed(CORNER.x, CORNER.y + 1, CORNER.z)
    _check(industry._views[CORNER].mesh != before and industry._views[CORNER].mesh == Look.signal_cable_mesh(9, true, sky),
        "nível alto altera a malha de toda a volta")
    game.world.set_block(HIGH.x, HIGH.y - 1, HIGH.z, Ids.STONE)
    _check(await _place(Ids.INDUSTRIAL_CABLE, HIGH), "instala cabo um nível acima")
    _check(await _wait(func() -> bool: return (industry.get_row(HIGH).get("level", false)
        and (industry._visible_wire_connections(TIP) & (1 << 6)) != 0
        and (industry._visible_wire_connections(HIGH) & (1 << 12)) != 0)),
        "sinal sobe o degrau e os dois meshes representam a mesma ligação")
    _check(industry._views[TIP].mesh.get_aabb().end.y >= 1.525, "cabo inferior tem trilha vertical até o topo do degrau")
    game.world.set_block(TIP.x, TIP.y + 1, TIP.z, Ids.STONE)
    _check(await _wait(func() -> bool: return (not industry.get_row(HIGH).level
        and (industry._visible_wire_connections(TIP) & (1 << 6)) == 0)),
        "teto desfaz contato elétrico e visual juntos")
    game.world.set_block(WIRE.x, WIRE.y, WIRE.z, Ids.AIR)
    _check(await _wait(func() -> bool: return not industry.get_row(TIP).level and industry._visible_wire_connections(CORNER) == 1),
        "quebrar cabo apaga extremidade e retira perna gráfica")
    for point: Vector3i in [CONDUCTOR, BATTERY]:
        game.world.set_block(point.x, point.y, point.z, Ids.ENERGY_MODULE)
    var energy: Node = game.energy
    energy.cycle(BATTERY)
    energy.cycle(BATTERY)
    if not _check(await _wait(func() -> bool: return energy._wire_views.has(CONDUCTOR) and energy.role_at(BATTERY) == Grid.BATTERY),
            "condutor tem visual próprio, bateria mantém seu bloco"):
        await _finish()
        return
    _check(not energy._wire_views.has(SWITCH) and not energy._wire_views.has(BATTERY), "condutor não sobrepõe bateria nem máquina de sinal")
    var discharged: Mesh = energy._wire_views[CONDUCTOR].mesh
    _check(energy.add_alchemical_charge(BATTERY, 4) == 4 and await _wait(func() -> bool: return energy._wire_views[CONDUCTOR].mesh != discharged),
        "carregar bateria muda cor dos barramentos, sem novo timer")
    _check(energy.spend_at(CONDUCTOR, 4) and await _wait(func() -> bool: return energy._wire_views[CONDUCTOR].mesh == discharged),
        "débito final restaura acabamento descarregado")
    await _finish()
