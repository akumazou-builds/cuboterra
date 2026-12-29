extends SceneTree
## Exercita os rigs reais num mundo descartável; frustum, AABB/OBB e UV são
## verificações geométricas, não capturas de tela. A interação avança manualmente
## um tick por clique para observar o dano antes de qualquer avanço do rig.
const Ids = preload("res://scripts/core/ids.gd")
const DB = preload("res://scripts/systems/item_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Bow = preload("res://scripts/voxel/bow_mesh.gd")
const Shield = preload("res://scripts/player/shield_mesh.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

const MODELS := ["_held_first_person", "_left_view_item", "_held_world", "_left_world_item"]
const BOATS := [Ids.BOAT, Ids.BOATS, Ids.BOATS + 1, Ids.BOATS + 2, Ids.BOATS + 3]
const SWORD := 322
const STEP := 1.0 / 60
const FEET := Vector3(0.5, 100.01, -0.5)

var count := 0
var failures := 0
var player: CharacterBody3D
var camera: Camera3D
var held: Array[MeshInstance3D] = []
var inventory
var interaction
var stats
var world
var mobs
var atlas: Image


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, name: String) -> bool:
    count += 1
    if not ok:
        failures += 1
        printerr("FAIL ", name)
    return ok


func _ready_world() -> bool:
    return (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
        and bool(current_scene.get("started")))


func _wait_until(test: Callable, timeout: float = 20.0) -> bool:
    var deadline := Time.get_ticks_msec() + roundi(timeout * 1000.0)
    while Time.get_ticks_msec() < deadline:
        if test.call():
            return true
        await process_frame
    return false


func _equip(right, left) -> void:
    inventory.slots[interaction.selected] = right
    inventory.slots[inventory.OFF_HAND] = left
    inventory.changed.emit()


func _pose(delta: float = STEP) -> void:
    player.call("_animate_player", delta)
    player.call("_update_camera")
    for model in held:
        model.force_update_transform()


func _set_camera(mode: int) -> void:
    for ignored in range(posmod(mode - int(player.get("camera_view")), 3)):
        player.call("cycle_camera")
    _pose(0.0)


func _mouse(pressed: bool) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_RIGHT
    event.pressed = pressed
    Input.parse_input_event(event)
    Input.flush_buffered_events()


func _switch_hand() -> void:
    var event := InputEventAction.new()
    event.action = &"switch_hand"
    event.pressed = true
    Input.parse_input_event(event)
    Input.flush_buffered_events()
    event = InputEventAction.new()
    event.action = &"switch_hand"
    Input.parse_input_event(event)
    Input.flush_buffered_events()


func _surface(mesh: Mesh) -> Array:
    return mesh.surface_get_arrays(0)


func _tiles_and_opacity(mesh: Mesh) -> Dictionary:
    var a := _surface(mesh)
    var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
    var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
    var xyz: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var tiles := {}
    var passed := 0
    var finite := uv.size() == xyz.size() and ix.size() % 3 == 0 and ix.size() > 0
    for i in range(0, ix.size(), 3):
        if mini(ix[i], mini(ix[i + 1], ix[i + 2])) < 0 or maxi(ix[i], maxi(ix[i + 1], ix[i + 2])) >= uv.size():
            finite = false
            continue
        var p1 := xyz[ix[i]]
        var p2 := xyz[ix[i + 1]]
        var p3 := xyz[ix[i + 2]]
        if not p1.is_finite() or not p2.is_finite() or not p3.is_finite() or (p2 - p1).cross(p3 - p1).length_squared() < 1e-12:
            finite = false
        var pixel := Vector2i((uv[ix[i]] + uv[ix[i + 1]] + uv[ix[i + 2]]) / 3.0 * Vector2(atlas.get_size()))
        if not Rect2i(Vector2i.ZERO, atlas.get_size()).has_point(pixel):
            finite = false
            continue
        var tile := pixel / Atlas.TILE_SIZE
        tiles[tile.x + 16 * tile.y] = true
        passed += int(atlas.get_pixelv(pixel).a >= 0.5)
    return {"finite": finite, "tiles": tiles, "opaque": float(passed) / maxf(float(ix.size()) / 3.0, 1.0)}


func _parts(model: MeshInstance3D) -> Array[AABB]:
    var parts: Array[AABB] = []
    var verts: PackedVector3Array = _surface(model.mesh)[Mesh.ARRAY_VERTEX]
    for i in range(0, verts.size(), 24):
        var bounds := AABB(verts[i], Vector3.ZERO)
        for j in range(i + 1, mini(i + 24, verts.size())):
            bounds = bounds.expand(verts[j])
        parts.append(bounds)
    return parts


func _distance(a: AABB, b: AABB) -> float:
    return Vector3(maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x)),
        maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y)),
        maxf(0.0, maxf(a.position.z - b.end.z, b.position.z - a.end.z))).length()


func _grip_gap(model: MeshInstance3D, grip: AABB = AABB()) -> float:
    for sibling in model.get_parent().get_children():
        if sibling != model and sibling is MeshInstance3D and sibling.mesh != null:
            return _distance(model.transform * (grip if grip.has_volume() else model.get_aabb()),
                sibling.transform * sibling.get_aabb())
    return INF


func _projection(model: MeshInstance3D) -> Dictionary:
    var rect := Rect2()
    var visible := 0
    var behind := 0
    var points: PackedVector3Array = _surface(model.mesh)[Mesh.ARRAY_VERTEX]
    for point in points:
        var vertex := model.to_global(point)
        if camera.is_position_behind(vertex):
            behind += 1
            continue
        var pix := camera.unproject_position(vertex)
        if visible == 0:
            rect = Rect2(pix, Vector2.ZERO)
        else:
            rect = rect.expand(pix)
        visible += 1
    return {"rect": rect, "visible": visible, "behind": behind}


func _center_ray(model: MeshInstance3D) -> bool:
    # Testa triângulos reais, não a área retangular da arma no HUD.
    var rect := root.get_visible_rect()
    var identity := rect.get_center()
    var near := model.to_local(camera.project_ray_origin(identity))
    var far := model.to_local(camera.project_ray_origin(identity) + camera.project_ray_normal(identity) * 5.0)
    var arrays := _surface(model.mesh)
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    for i in range(0, ix.size(), 3):
        if Geometry3D.segment_intersects_triangle(near, far, verts[ix[i]], verts[ix[i + 1]], verts[ix[i + 2]]) != null:
            return true
    return false


func _parts_overlap(a: MeshInstance3D, b: MeshInstance3D) -> int:
    # Escudos são caixas exatas em grupos de 24 vértices. SAT entre cada par de
    # caixas orientadas distingue falso positivo da AABB do escudo inteiro.
    var count_pairs := 0
    var aa: Array[Vector3] = [a.global_basis.x.normalized(), a.global_basis.y.normalized(), a.global_basis.z.normalized()]
    var bb: Array[Vector3] = [b.global_basis.x.normalized(), b.global_basis.y.normalized(), b.global_basis.z.normalized()]
    var axes: Array[Vector3] = aa.duplicate()
    axes.append_array(bb)
    for x in aa:
        for y in bb:
            if x.cross(y).length_squared() > 1e-8:
                axes.append(x.cross(y).normalized())
    var b_parts := _parts(b)
    for xa in _parts(a):
        for xb in b_parts:
            if not (a.global_transform * xa).intersects(b.global_transform * xb):
                continue
            var gap := a.to_global(xa.get_center()) - b.to_global(xb.get_center())
            var separated := false
            for v in axes:
                var sum := 0.0
                for c in range(3):
                    sum += absf(v.dot(aa[c])) * xa.size[c] * 0.5 + absf(v.dot(bb[c])) * xb.size[c] * 0.5
                if absf(v.dot(gap)) >= sum - 0.0001:
                    separated = true
                    break
            count_pairs += int(not separated)
    return count_pairs


func _test_boats() -> void:
    var wood_colors := {}
    for i in range(BOATS.size()):
        var id: int = BOATS[i]
        _equip(Stack.new(id), Stack.new(id))
        _pose(0.32)
        var main := held[0].mesh
        var p := _tiles_and_opacity(main)
        var wood := Atlas.PLANKS if i == 0 else 295 + i
        _check(p.finite and p.opaque > 0.99 and p.tiles.has(wood), "%d casco texturizado, sem faces vazias" % id)
        var pixel := Vector2i(wood % 16, wood / 16) * Atlas.TILE_SIZE + Vector2i(8, 8)
        var tile := atlas.get_region(Rect2i(pixel - Vector2i(8, 8), Vector2i(32, 32)))
        wood_colors[hash(tile.get_data())] = true
        var parts := _parts(held[0])
        var keel := false
        var open_at_top := true
        # Um raio no centro longitudinal não encontra tampa/travessa.
        for part in parts:
            var along := part.position.x < 0 and part.end.x > 0 and part.position.z < 0 and part.end.z > 0
            keel = keel or (along and part.end.y < 0.0)
            open_at_top = open_at_top and not (along and part.end.y >= 0.0)
        _check(parts.size() >= 12 and keel and open_at_top, "%d miniatura com quilha e convés aberto" % id)
        for mode in range(3):
            _set_camera(mode)
            for h in range(2):
                var model := held[(0 if mode == 0 else 2) + h]
                var bounds := _projection(model)
                _check(model.mesh == main and model.is_visible_in_tree(), "%d mão %d câmera %d equipou a miniatura" % [id, h, mode])
                _check(_grip_gap(model) < 0.06 and bounds.behind == 0 and root.get_visible_rect().intersects(bounds.rect),
                    "%d mão %d câmera %d miniatura junto ao pulso e enquadrada" % [id, h, mode])
                if mode == 0:
                    _check(not _center_ray(model), "%d mão %d não bloqueia a mira em repouso" % [id, h])
    _check(wood_colors.size() == 5, "cinco madeiras com pixels diferentes, não só IDs")
    print("BARCOS 5 madeiras: UV, casco aberto, mão direita/esquerda, 3 câmeras")


func _painting(tint: Color) -> String:
    var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
    image.fill(tint)
    image.fill_rect(Rect2i(8, 17, 31, 42), Color.WHITE)
    return Marshalls.raw_to_base64(image.get_data().compress(FileAccess.COMPRESSION_DEFLATE))


func _painted_view(index: int, tint: Color) -> bool:
    var mat := held[index].material_override as ShaderMaterial
    if mat.get_shader_parameter("show_shield_paint") != true:
        return false
    var tex := mat.get_shader_parameter("shield_paint") as ImageTexture
    return tex != null and tex.get_size() == Vector2(128.0, 128.0) and tex.get_image().get_pixel(64, 64).is_equal_approx(tint)


func _shield_coverage() -> void:
    var profile := _tiles_and_opacity(held[0].mesh)
    _check(profile.finite and profile.opaque > 0.99 and profile.tiles.size() >= 4,
        "escudo padrão possui madeira, bordas e rebites sólidos no atlas")
    var arrays := _surface(held[0].mesh)
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var front := 0
    var back := 0
    var corners := 0
    for i in uvs.size():
        var uv := uvs[i]
        if uv == Vector2(-1.0, -1.0):
            continue
        corners += int(uv.x in [0.0, 1.0] and uv.y in [0.0, 1.0])
        front += int(is_equal_approx(verts[i].z, Shield.FRONT_CENTER.z + 0.0015))
        back += int(is_equal_approx(verts[i].z, Shield.BACK_CENTER.z - 0.001))
    _check(corners == 8 and front == 4 and back == 4, "UV2 da pintura existe apenas nos quadros da frente e do dorso")
    for i in range(4):
        _check(_grip_gap(held[i], AABB(Vector3(-0.0275, -0.0985, 0.0975), Vector3(0.055, 0.175, 0.045))) < 0.065,
            "alça do escudo perto do punho em suporte %d" % i)


func _test_shields() -> void:
    _equip(Stack.new(Ids.SHIELD), Stack.new(Ids.SHIELD))
    _pose(0.32)
    _shield_coverage()
    var idle_pairs := []
    for mode in range(3):
        _set_camera(mode)
        var r := held[0 if mode == 0 else 2]
        var l := held[1 if mode == 0 else 3]
        var intersection := (r.global_transform * r.get_aabb()).intersection(l.global_transform * l.get_aabb())
        var idle_intersection := _parts_overlap(r, l)
        idle_pairs.append([intersection.get_volume(), idle_intersection])
        _check(idle_intersection == 0, "escudos em repouso não se cruzam por peça no POV %d" % mode)
    print("ESCUDOS repouso [AABB vol, pares peças OBB] POV 0/1/2: ", idle_pairs)
    var cases := {"plain": ["", ""], "painted": [_painting(Color.RED), _painting(Color.BLUE)]}
    for label: String in cases:
        _equip(Stack.new(Ids.SHIELD, 1, -1, 0, cases[label][0]), Stack.new(Ids.SHIELD, 1, -1, 0, cases[label][1]))
        _pose(0.32)
        var art := label == "painted"
        if art:
            _check(_painted_view(0, Color.RED) and _painted_view(1, Color.BLUE),
                "pinturas diferentes aparecem no seu próprio shader, sem compartilhar parâmetros entre mãos")
            for i in [2, 3]:
                for slot in ["Brasao", "InsigniaInterna"]:
                    var panel := held[i].get_node_or_null(slot) as MeshInstance3D
                    var c := Color.RED if i == 2 else Color.BLUE
                    var mat := panel.material_override as StandardMaterial3D if panel != null else null
                    _check(mat != null and panel.visible and mat.albedo_texture.get_image().get_pixel(64, 64).is_equal_approx(c),
                        "arte em %s do escudo do avatar %d" % [slot, i])
        else:
            for i in range(2):
                var mat := held[i].material_override as ShaderMaterial
                _check(mat.get_shader_parameter("show_shield_paint") != true, "escudo padrão usa atlas, mão %d" % i)
        for hand in range(2):
            interaction.set_active_hand(hand)
            _set_camera(0)
            _pose(0.32)
            var slot: int = interaction.active_slot()
            var idle := held[hand].global_position
            var other_idle := held[1 - hand].global_position
            Input.action_press(&"use")
            for ignored in range(3):
                await physics_frame
            interaction.call("_physics_process", STEP)
            _pose(0.17)
            _check(int(player.get("guard_slot")) == slot and is_equal_approx(player.get("_guard_raise"), 1.0),
                "%s guarda levantou pelo controle de uso na mão %d" % [label, hand])
            _check(held[hand].global_position.distance_to(idle) > 0.25 and held[1 - hand].global_position.distance_to(other_idle) < 0.03,
                "%s anima só a mão %d, sem mover o outro escudo" % [label, hand])
            var hp: float = stats.health
            var dur: int = inventory.get_stack(slot).durability
            player.call("take_damage", 4.0, player.global_position - player.global_basis.z * 3.0, 1.0)
            _check(is_equal_approx(stats.health, hp) and inventory.get_stack(slot).durability == dur - 2,
                "%s bloqueia da frente e desgasta só a mão %d" % [label, hand])
            var counts: Array = []
            for mode in range(3):
                _set_camera(mode)
                var r := held[0 if mode == 0 else 2]
                var l := held[1 if mode == 0 else 3]
                var intersection := (r.global_transform * r.get_aabb()).intersection(l.global_transform * l.get_aabb())
                var part_intersection := _parts_overlap(r, l)
                counts.append([intersection.get_volume(), part_intersection])
                _check(part_intersection == 0, "%s escudos em guarda não cruzam por peça, mão %d/POV%d" % [label, hand, mode])
                _check(r.is_visible_in_tree() and l.is_visible_in_tree() and _grip_gap(l) < 0.065 and _grip_gap(r) < 0.065,
                    "%s guarda mão %d/POV%d manteve dois escudos no grip" % [label, hand, mode])
            print("ESCUDOS ", label, " guarda mão=", hand, " [AABB vol, pares peças OBB] POV 0/1/2: ", counts)
            Input.action_release(&"use")
            interaction.call("_physics_process", STEP)
            _pose(0.17)
            _check(int(player.get("guard_slot")) == -1 and is_zero_approx(player.get("_guard_raise")),
                "%s soltar botão baixa a defesa da mão %d" % [label, hand])
    _set_camera(0)
    _equip(Stack.new(Ids.STICK), Stack.new(Ids.SHIELD))
    _check(not _painted_view(0, Color.RED) and not _painted_view(1, Color.BLUE) and player.get("right_art") == "" and player.get("left_art") == "",
        "ao desequipar a arte não mancha graveto ou escudo novo")
    for index in [2, 3]:
        for face in ["Brasao", "InsigniaInterna"]:
            var pane := held[index].get_node_or_null(face) as MeshInstance3D
            _check(pane != null and not pane.visible and pane.material_override == null,
                "painel %s de terceiro POV foi limpo na mão %d" % [face, index - 2])


func _ray_target():
    var point := Vector3(0.5, 100.01, -11.5)
    # Resolve a constante depois dos Autoloads carregados pelo SceneTree.
    var animal_kind: Dictionary = load("res://scripts/systems/animal.gd").get_script_constant_map()["Kind"]
    var cow = mobs.spawn_animal(int(animal_kind["COW"]), point)
    cow.set_process(false)
    cow.set_physics_process(false)
    cow.hp = 20.0
    var offset := point + Vector3.UP * 0.62 - Vector3(player.eye_position())
    player.get("head").rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
    _pose(0.0)
    return cow


func _shot(check_draw: bool = false) -> void:
    _mouse(true)
    _check(bool(interaction.get("_use_pending")), "clique físico enfileirou ação real de disparar")
    interaction.call("_physics_process", STEP)
    if check_draw:
        var h: int = interaction.active_hand
        var ammo: int = inventory.count_of(Ids.ARROW)
        for tick in range(30):
            interaction.call("_physics_process", STEP)
            _pose()
        _check(inventory.count_of(Ids.ARROW) == ammo and held[h].mesh == Bow.mesh(1.0, true)
            and held[h+2].mesh == Bow.mesh(1.0) and player.get("_bow_view_nocked"),
            "mão %d arma a flecha sem consumir munição" % h)
    _mouse(false)
    interaction.call("_physics_process", STEP)


func _test_bow() -> void:
    _set_camera(0)
    var cow = _ray_target()
    if not _check(is_instance_valid(cow), "alvo real de prova de alcance foi instanciado"):
        return
    var wall := Vector3i(0, 101, -4)
    var rest := Bow.mesh(0.0)
    var view_rest := Bow.mesh(0.0, true)
    var keys := {}
    for frame in range(Bow.POSE_COUNT):
        var sample := Bow.mesh(float(frame) / (Bow.POSE_COUNT - 1))
        var profile := _tiles_and_opacity(sample)
        _check(profile.finite and profile.opaque > 0.99 and profile.tiles.size() >= 3 and sample.get_aabb().size.y > 0.69,
            "quadro %d de corda e empunhadura sem faces vazias" % frame)
        keys[sample.get_rid()] = true
    _check(keys.size() == Bow.POSE_COUNT, "quadros de retorno são geometrias distintas/finito")
    interaction.set_active_hand(0)
    _equip(Stack.new(Ids.BOW),Stack.new(Ids.ARROW))
    for cancel in ["slot","troca","mochila"]:
        await physics_frame
        _mouse(true)
        interaction.call("_physics_process",0.41)
        _pose()
        _check(player.get("_bow_view_nocked"),"flecha da outra mão na corda antes de cancelar por "+cancel)
        var original: int = interaction.selected
        if cancel=="slot":
            interaction.select((original+1)%9)
            interaction.select(original)
        elif cancel=="troca":
            _switch_hand()
            _switch_hand()
        else:
            current_scene.call("_on_open_ui",0,Vector3i.ZERO)
            _check(current_scene.get("inv_ui").visible,"mochila aberta durante a mira")
            current_scene.get("inv_ui").close()
        _mouse(false)
        interaction.call("_physics_process",STEP)
        _pose()
        _check(inventory.get_stack(inventory.OFF_HAND)!=null and not player.get("_bow_view_nocked")
            and held[0].mesh==view_rest and not player.get("_bow_handoff"), "cancelou sem disparo por "+cancel)
    await physics_frame
    _equip(Stack.new(Ids.BOW),null)
    inventory.add_item(Ids.ARROW, 3)
    for h in range(2):
        interaction.set_active_hand(h)
        _equip(Stack.new(Ids.BOW) if h == 0 else Stack.new(Ids.STICK), Stack.new(Ids.BOW) if h == 1 else Stack.new(Ids.STICK))
        _pose(0.40)
        _check(held[h].mesh == view_rest and held[h + 2].mesh == rest, "mão %d partiu do arco sem flexão" % h)
        var old: float = cow.hp
        var before: int = inventory.count_of(Ids.ARROW)
        var damage := 5.0
        var child_count: int = mobs.get_child_count()
        _shot(true)
        _check(is_equal_approx(cow.hp, old - damage) and inventory.count_of(Ids.ARROW) == before - 1
            and mobs.get_child_count() > child_count,
            "mão %d: acertou além de 5 blocos, gastou 1 flecha e iniciou traço ao soltar" % h)
        _pose()
        _check(held[h].mesh == Bow.mesh(1.0, true) and held[h + 2].mesh == Bow.mesh(1.0),
            "mão %d iniciou formato de rebote nas duas perspectivas" % h)
        _check(_grip_gap(held[h]) < 0.06 and _grip_gap(held[h + 2]) < 0.06,
            "mão %d mantém o grip ao disparar" % h)
        if h == 1:
            _shot()
            _check(is_equal_approx(cow.hp, old - damage) and inventory.count_of(Ids.ARROW) == before - 1,
                "cooldown não produz dano/flecha extra")
        _switch_hand()
        var next := 1 - h
        _check(interaction.active_hand == next and inventory.get_stack(interaction.active_slot()).id == Ids.BOW
            and held[h].mesh != Bow.mesh(1.0, true) and held[next].mesh == view_rest and held[next + 2].mesh == rest,
            "trocar arco da mão %d durante rebote não transporta o quadro animado" % h)
        _pose()
        _check(held[next].mesh == view_rest and held[next + 2].mesh == rest,
            "arco na mão nova não herda o próximo quadro antigo (origem %d)" % h)
        _switch_hand()
        _pose()
        _check(interaction.active_hand == h and held[h].mesh == view_rest and held[h + 2].mesh == rest,
            "dois comandos K rápidos não ressuscitam o rebote anterior na mão %d" % h)
        _pose(0.40)
        _pose()
        _check(held[h].mesh == view_rest and held[h + 2].mesh == rest, "mão %d terminou rebote com mesh em repouso" % h)
    _check(await _wait_until(func() -> bool: return Time.get_ticks_msec() >= int(interaction.get("_attack_ready_at")[interaction.active_hand]), 2.0),
        "espera pelo cooldown real")
    _check(world.set_block(wall.x, wall.y, wall.z, Ids.STONE), "parede de fixture está entre jogador e alvo")
    var occlusion: Dictionary = world.raycast(player.eye_position(), -player.get("head").global_basis.z, 32.0)
    _check(occlusion.get("pos") == wall, "raio encontrou a parede antes do alvo")
    var unchanged: float = cow.hp
    _shot()
    _check(is_equal_approx(cow.hp, unchanged) and inventory.count_of(Ids.ARROW) == 0,
        "parede bloqueia dano; flecha disparada é gasta")
    _pose(0.40)
    _pose()
    _check(await _wait_until(func() -> bool: return Time.get_ticks_msec() >= int(interaction.get("_attack_ready_at")[interaction.active_hand]), 2.0),
        "cooldown da flecha bloqueada terminou antes de testar sem munição")
    var messages: Array[String] = []
    var on_message := func(message: String) -> void: messages.append(message)
    interaction.message.connect(on_message)
    _shot()
    interaction.message.disconnect(on_message)
    _check(is_equal_approx(cow.hp, unchanged) and inventory.count_of(Ids.ARROW) == 0
        and held[1].mesh == view_rest and messages.has(TranslationServer.translate("Sem flechas")),
        "sem munição não dispara e informa Sem flechas; não fica preso em pose")
    cow.queue_free()
    await process_frame


func _test_sword() -> void:
    player.get("head").rotation.x = 0.0
    _set_camera(0)
    var facts := []
    for h in range(2):
        interaction.set_active_hand(h)
        _equip(Stack.new(SWORD) if h == 0 else null, Stack.new(SWORD) if h == 1 else null)
        _pose(0.40)
        _pose(0.0)
        var model := held[h]
        var size := model.get_aabb().size
        var rest := _projection(model)
        var clipped := 0
        var centers := 0
        var gone := 0
        player.call("swing_arm")
        for ignored in range(21):
            _pose()
            var d := _projection(model)
            clipped += int(not root.get_visible_rect().encloses(d.rect) or d.behind > 0)
            gone += int(not root.get_visible_rect().intersects(d.rect))
            centers += int(_center_ray(model))
        _check(_grip_gap(model) < 0.06 and rest.behind == 0 and root.get_visible_rect().intersects(rest.rect)
            and gone == 0, "ID 322 permanece segurado/enquadrado em repouso e no golpe, mão %d" % h)
        facts.append({"hand": h, "aabb": size, "idle": rest.rect, "part_clipped": clipped, "center_ray": centers, "gone": gone})
    print("ESPADA 322 ", DB.item_name(SWORD), " ", facts)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável dentro de /tmp.")
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var game := root.get_node("Game")
    var id: String = saves.create_world("QA itens prioritários", 1557406479, Ids.MODE_SURVIVAL, 0, 2)
    if id.is_empty() or not game.start_world(id) or not await _wait_until(_ready_world):
        printerr("FAIL mundo descartável não abriu")
        quit(1)
        return
    player = current_scene.get("player")
    camera = player.get("camera")
    interaction = current_scene.get("interaction")
    inventory = current_scene.get("inventory")
    stats = current_scene.get("stats")
    world = current_scene.get("world")
    mobs = current_scene.get("mobs")
    atlas = Atlas.get_image()
    for field: String in MODELS:
        held.append(player.get(field))
    var arena_ready := func() -> bool: return world.is_simulation_active(0, -12) and world.is_simulation_active(0, -1)
    if not _check(await _wait_until(arena_ready), "arena descartável está em chunks ativos"):
        quit(1)
        return
    await _wait_until(func() -> bool: return player.get("input_enabled"), 3.0)
    player.set_physics_process(false)
    player.set_process(false)
    interaction.set_physics_process(false)
    player.call("teleport", FEET)
    player.rotation = Vector3.ZERO
    player.get("head").rotation.x = 0.0
    _pose(0.0)
    _test_boats()
    await _test_shields()
    await _test_bow()
    _test_sword()
    _equip(null, null)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.3, true, false, true).timeout
    print("Held priority visuals: %d checks / %d falhas" % [count, failures])
    quit(int(failures > 0))
