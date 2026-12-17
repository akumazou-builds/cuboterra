extends Node3D
## Encontros locais da Mina do Sino Partido. A geometria gravada nunca é alterada.
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Boss = preload("res://scripts/entities/brocaco.gd")
const BossVisual = preload("res://scripts/entities/brocaco_visual.gd")
const Progress = preload("res://scripts/core/brocaco_progress.gd")
const GATE_FLOORS := {"gate": Ids.BRICKS, "seal": Ids.POLISHED_STONE, "shortcut": Ids.COBBLE}
const MARKERS := {"key": Ids.COBBLE, "treasure": Ids.COBBLE}
var game: Node3D
var world: Node3D
var layouts := {}
var active_chunks := {}
var layout_chunks := {}
var marks := {}
var views := {}
var barriers := {}
var boss: Node3D
var _boss_region := Vector2i.ZERO
var _gate_material: StandardMaterial3D
var _gate_mesh: BoxMesh


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    _gate_material = StandardMaterial3D.new()
    _gate_material.albedo_color = Color("#765044")
    _gate_material.emission_enabled = true
    _gate_material.emission = Color("#61392d")
    _gate_material.emission_energy_multiplier = 0.38
    _gate_mesh = BoxMesh.new()
    _gate_mesh.size = Vector3(0.92, 1.0, 0.92)
    _gate_mesh.material = _gate_material
    world.simulation_activated.connect(_on_chunk.bind(true))
    world.simulation_deactivated.connect(_on_chunk.bind(false))
    game.player.moved_cell.connect(_on_player_cell)
    game.player.teleported.connect(_on_player_cell)
    game.stats.died.connect(_despawn)


func _mine_id(region: Vector2i) -> String:
    return "%d,%d" % [region.x, region.y]


func _key_found(region: Vector2i) -> bool:
    var keys: Variant = game.meta.get("brocaco_keys", {})
    return keys is Dictionary and keys.get(_mine_id(region), false) == true


func _on_chunk(chunk: Vector2i, active: bool) -> void:
    var region := Vector2i(chunk.x >> 3, chunk.y >> 3)
    if active and not Mine.has_mine(region.x, region.y, world.seed_value):
        return
    if active:
        active_chunks[region] = int(active_chunks.get(region, 0)) + 1
        if not layouts.has(region):
            var layout: Dictionary = Mine.encounter_layout(world.seed_value, region)
            layouts[region] = layout
            var used := {}
            for kind: String in MARKERS:
                var cell: Vector3i = layout[kind]
                used[Vector2i(cell.x >> 4, cell.z >> 4)] = true
            for kind: String in GATE_FLOORS:
                for cell: Vector3i in layout[kind]:
                    used[Vector2i(cell.x >> 4, cell.z >> 4)] = true
            var arena: Vector3i = layout.arena
            used[Vector2i(arena.x >> 4, arena.z >> 4)] = true
            layout_chunks[region] = used
    elif active_chunks.has(region):
        active_chunks[region] = int(active_chunks[region]) - 1
    else:
        return
    if active_chunks[region] <= 0:
        active_chunks.erase(region)
        layouts.erase(region)
        layout_chunks.erase(region)
        _clear_views(region)
    elif layout_chunks[region].has(chunk):
        _refresh(region)
    else:
        return
    var p: Vector3 = game.player.global_position
    if _region_at(p) == region or (is_instance_valid(boss) and _boss_region == region):
        _on_player_cell(p)


func _region_at(p: Vector3) -> Vector2i:
    return Vector2i(floori(p.x) >> 7, floori(p.z) >> 7)


func _clear_views(region: Vector2i) -> void:
    for cell: Vector3i in barriers.get(region, []):
        world.set_mine_barrier(cell, false)
    barriers.erase(region)
    for cell: Vector3i in marks.get(region, []):
        marks.erase(cell)
    marks.erase(region)
    if views.has(region):
        var old: Node3D = views[region]
        old.hide()
        old.queue_free()
        views.erase(region)


func _floor_is(cell: Vector3i, id: int) -> bool:
    return world.is_simulation_active(cell.x, cell.z) and world.get_block(cell.x, cell.y - 1, cell.z) == id


func _refresh(region: Vector2i) -> void:
    _clear_views(region)
    var layout: Dictionary = layouts[region]
    if layout.is_empty():
        return
    var defeated := Progress.is_defeated(game.meta, _mine_id(region))
    var cells: Array[Vector3i] = []
    for kind: String in GATE_FLOORS:
        if defeated or (kind == "gate" and _key_found(region)):
            continue
        for cell: Vector3i in layout[kind]:
            var floor_cell := Vector3i(cell.x, layout.arena.y, cell.z)
            if _floor_is(floor_cell, GATE_FLOORS[kind]) and world.get_block(cell.x, cell.y, cell.z) == Ids.AIR:
                world.set_mine_barrier(cell, true)
                cells.append(cell)
    barriers[region] = cells
    var local_marks: Array[Vector3i] = []
    var root := Node3D.new()
    if not cells.is_empty():
        var mesh := MultiMesh.new()
        mesh.transform_format = MultiMesh.TRANSFORM_3D
        mesh.mesh = _gate_mesh
        mesh.instance_count = cells.size()
        for i in cells.size():
            mesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(cells[i]) + Vector3.ONE * 0.5))
        var bars := MultiMeshInstance3D.new()
        bars.multimesh = mesh
        bars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(bars)
    for kind: String in MARKERS:
        if (kind == "key" and _key_found(region)) or (kind == "treasure" and not Progress.is_pending(game.meta, _mine_id(region))):
            continue
        var cell: Vector3i = layout[kind]
        if not _floor_is(cell, MARKERS[kind]):
            continue
        var at := cell - Vector3i.UP
        local_marks.append(at)
        marks[at] = {"region": region, "kind": kind}
        var clue := Label3D.new()
        clue.text = "Chave da mina\nBotão direito no pedestal" if kind == "key" else "Selo do Sino Partido\nBotão direito no pedestal"
        clue.position = Vector3(cell) + Vector3(0.5, 0.95, 0.5)
        clue.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        clue.font_size = 36
        clue.pixel_size = 0.008
        clue.modulate = Color("#ffdf9d")
        root.add_child(clue)
    marks[region] = local_marks
    if root.get_child_count() > 0:
        views[region] = root
        add_child(root)
    else:
        root.free()


func use_marker(cell: Vector3i) -> bool:
    if not marks.has(cell):
        return false
    var entry: Dictionary = marks[cell]
    var region: Vector2i = entry.region
    if entry.kind == "key":
        var keys: Dictionary = game.meta.get("brocaco_keys", {}) if game.meta.get("brocaco_keys") is Dictionary else {}
        keys[_mine_id(region)] = true
        game.meta["brocaco_keys"] = keys
        _refresh(region)
        _save_event("Chave encontrada. O portão da arena abriu.")
        return true
    if Progress.claim(game.meta, _mine_id(region), game.inventory, Ids.BROCACO_SEAL):
        _refresh(region)
        _save_event("Selo do Sino Partido recebido.")
    else:
        game.hud.add_message("Mochila cheia. O selo continua no pedestal.")
    return true


func _on_player_cell(p: Vector3) -> void:
    if not game.started or game.stats.dead or game.spectator:
        return
    var region := _region_at(p)
    var layout: Dictionary = layouts.get(region, {})
    if is_instance_valid(boss):
        var old: Dictionary = layouts.get(_boss_region, {})
        if old.is_empty() or not _near_arena(p, old.arena) or not _floor_is(old.arena, Ids.POLISHED_STONE):
            _despawn()
        else:
            return
    if layout.is_empty() or not _key_found(region) or Progress.is_defeated(game.meta, _mine_id(region)):
        return
    var center: Vector3i = layout.arena
    if not _near_arena(p, center) or not _floor_is(center, Ids.POLISHED_STONE):
        return
    var point := Vector3(center) + Vector3(0.5, 0.0, 0.5)
    # Entrar na sala dispara o encontro; corredores próximos não disparam.
    if absf(p.x - point.x) >= 5.5 or absf(p.z - point.z) >= 5.5:
        return
    if world.get_block(center.x, center.y, center.z) != Ids.AIR or world.get_block(center.x, center.y + 1, center.z) != Ids.AIR:
        return
    _boss_region = region
    boss = Boss.new()
    boss.position = point
    add_child(boss)
    var arena := AABB(point - Vector3(4.65, 0.0, 4.65), Vector3(9.3, 3.0, 9.3))
    boss.configure(world, arena, game.player, BossVisual.new())
    boss.defeated.connect(_on_victory.bind(region))
    var label := Label3D.new()
    label.position.y = 2.1
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 42
    label.pixel_size = 0.008
    label.modulate = Color("#ffcf88")
    boss.add_child(label)
    label.text = "Brocaço  %d/%d" % [ceili(boss.hp), Boss.MAX_HP]
    boss.damaged.connect(func(_damage: float) -> void:
        label.text = "Brocaço  %d/%d" % [ceili(boss.hp), Boss.MAX_HP] if boss.hp > 0.0 else "Brocaço derrotado")
    game.mobs.encounter_actor = boss
    game.hud.add_message("Brocaço acordou!")


func _near_arena(p: Vector3, center: Vector3i) -> bool:
    return absf(p.y - center.y) < 3.5 and absf(p.x - center.x - 0.5) < 8.0 and absf(p.z - center.z - 0.5) < 8.0


func _despawn() -> void:
    if not is_instance_valid(boss):
        return
    game.mobs.encounter_actor = null
    boss.hide()
    boss.queue_free()
    boss = null


func _on_victory(region: Vector2i) -> void:
    if not Progress.record_victory(game.meta, _mine_id(region)):
        return
    game.mobs.encounter_actor = null
    game.count_event("Chefes derrotados")
    _refresh(region)
    _save_event("Brocaço derrotado! Selo na sala do tesouro. O atalho está aberto.")


func _save_event(message: String) -> void:
    game.hud.add_message(message)
    if not game.save_game():
        game.hud.add_message("Não foi possível gravar o progresso da mina. Tente salvar novamente.")
