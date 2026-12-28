extends Node3D
## Encontros locais da Mina do Sino Partido. A geometria gravada nunca é alterada.
const Living = preload("res://scripts/living/village.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Boss = preload("res://scripts/entities/brocaco.gd")
const BossVisual = preload("res://scripts/entities/brocaco_visual.gd")
const Mechanism = preload("res://scripts/entities/mine_mechanism_visual.gd")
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
var _gate_views := {}
var _marker_views := {}
var boss: Node3D
var _boss_region := Vector2i.ZERO
var _gate_mesh: Mesh
var _bell: MeshInstance3D


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    _gate_mesh = Mechanism.gate_mesh()
    world.simulation_activated.connect(_on_chunk.bind(true))
    world.simulation_deactivated.connect(_on_chunk.bind(false))
    game.player.moved_cell.connect(_on_player_cell)
    game.player.teleported.connect(_on_player_cell)
    game.stats.died.connect(_despawn)
    if world.living:
        world.block_changed.connect(_on_support_changed)


func _on_support_changed(pos: Vector3i, _old: int, _new: int) -> void:
    var region := _region_at(Vector3(pos))
    if layouts.has(region) and pos == layouts[region].arena + Vector3i.UP * 7:
        _update_bell(region, pos)


func _update_bell(region: Vector2i, beam: Vector3i) -> void:
    var attached: bool = world.is_simulation_active(beam.x,beam.z) and world.get_block(beam.x,beam.y,beam.z) == Ids.TIMBER
    if attached and not is_instance_valid(_bell):
        _bell = MeshInstance3D.new()
        _bell.mesh = Mechanism.bell_mesh()
        _bell.position = Vector3(beam) + Vector3(0.5,0.0,0.5)
        _bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _root_for(region).add_child(_bell)
    if is_instance_valid(_bell):
        _bell.visible = attached


func _mine_id(region: Vector2i) -> String:
    return "%d,%d" % [region.x, region.y]


func _key_found(region: Vector2i) -> bool:
    var keys: Variant = game.meta.get("brocaco_keys", {})
    return keys is Dictionary and keys.get(_mine_id(region), false) == true


func _on_chunk(chunk: Vector2i, active: bool) -> void:
    var region := Vector2i(chunk.x >> 3, chunk.y >> 3)
    if world.living:
        # A planta fixa ocupa uma região. Colunas clássicas seguem o plano da própria seed.
        if region != Vector2i(-1, -1):
            return
    elif active and not Mine.has_mine(region.x, region.y, world.seed_value):
        return
    if active:
        active_chunks[region] = int(active_chunks.get(region, 0)) + 1
        if not layouts.has(region):
            var layout: Dictionary = Living.bell_layout() if world.living else Mine.encounter_layout(world.seed_value, region)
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
    _bell = null
    _gate_views.erase(region)
    _marker_views.erase(region)
    if views.has(region):
        var old: Node3D = views[region]
        old.hide()
        old.queue_free()
        views.erase(region)


func _floor_is(cell: Vector3i, id: int) -> bool:
    return world.is_simulation_active(cell.x, cell.z) and world.get_block(cell.x, cell.y - 1, cell.z) == id


func _refresh(region: Vector2i) -> void:
    var layout: Dictionary = layouts[region]
    if layout.is_empty():
        return
    var id := _mine_id(region)
    var defeated := Progress.is_defeated(game.meta, id)
    var has_key := _key_found(region)
    var old_cells: Array = barriers.get(region, [])
    var cells: Array[Vector3i] = []
    var turns: Array[bool] = []
    for kind: String in GATE_FLOORS:
        if defeated or (kind == "gate" and has_key):
            continue
        var passage: Array = layout[kind]
        var turn: bool = passage[0].x == passage[3].x
        for cell: Vector3i in passage:
            var floor_cell := Vector3i(cell.x, layout.arena.y, cell.z)
            if _floor_is(floor_cell, GATE_FLOORS[kind]) and (old_cells.has(cell) or world.get_block(cell.x, cell.y, cell.z) == Ids.AIR):
                cells.append(cell)
                turns.append(turn)
    if old_cells != cells:
        for cell: Vector3i in old_cells:
            if not cells.has(cell):
                world.set_mine_barrier(cell, false)
        for cell: Vector3i in cells:
            if not old_cells.has(cell):
                world.set_mine_barrier(cell, true)
        barriers[region] = cells
        _update_gate_mesh(region, cells, turns)
    _update_markers(region, layout, has_key, Progress.is_pending(game.meta, id))
    if world.living:
        _update_bell(region, layout.arena + Vector3i.UP * 7)


func _root_for(region: Vector2i) -> Node3D:
    if not views.has(region):
        var root := Node3D.new()
        views[region] = root
        add_child(root)
    return views[region]


func _update_gate_mesh(region: Vector2i, cells: Array[Vector3i], turns: Array[bool]) -> void:
    var bars: MultiMeshInstance3D = _gate_views.get(region)
    if cells.is_empty():
        if bars != null:
            bars.hide()
            # Reutilizado se a região continua ativa e um chunk volta.
            bars.multimesh.visible_instance_count = 0
        return
    if bars == null:
        var mesh := MultiMesh.new()
        mesh.transform_format = MultiMesh.TRANSFORM_3D
        mesh.mesh = _gate_mesh
        mesh.instance_count = GATE_FLOORS.size() * 9
        bars = MultiMeshInstance3D.new()
        bars.multimesh = mesh
        bars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _gate_views[region] = bars
        _root_for(region).add_child(bars)
    var right_angle := Basis(Vector3.UP, PI * 0.5)
    var bounds := AABB(Vector3(cells[0]), Vector3.ONE)
    for i in cells.size():
        var t := Transform3D(right_angle if turns[i] else Basis.IDENTITY, Vector3(cells[i]) + Vector3.ONE * 0.5)
        bars.multimesh.set_instance_transform(i, t)
        bounds = bounds.merge(AABB(Vector3(cells[i]), Vector3.ONE))
    # Instâncias invisíveis não devem esticar o culling até a origem.
    bars.multimesh.custom_aabb = bounds
    bars.multimesh.visible_instance_count = cells.size()
    bars.show()


func _update_markers(region: Vector2i, layout: Dictionary, has_key: bool, pending: bool) -> void:
    var old_marks: Dictionary = _marker_views.get(region, {})
    var local_marks: Array[Vector3i] = []
    for kind: String in MARKERS:
        var cell: Vector3i = layout[kind]
        var at := cell - Vector3i.UP
        var should_show := (not has_key if kind == "key" else pending) and _floor_is(cell, MARKERS[kind])
        if should_show:
            local_marks.append(at)
            if not old_marks.has(at):
                marks[at] = {"region": region, "kind": kind}
                var marker := _make_marker(cell, kind)
                _root_for(region).add_child(marker)
                old_marks[at] = marker
        elif old_marks.has(at):
            marks.erase(at)
            var marker: Node3D = old_marks[at]
            marker.hide()
            marker.queue_free()
            old_marks.erase(at)
    marks[region] = local_marks
    _marker_views[region] = old_marks


func _make_marker(cell: Vector3i, kind: String) -> Node3D:
    var marker := Node3D.new()
    marker.position = Vector3(cell) + Vector3(0.5, 0.0, 0.5)
    var model := Mechanism.new()
    model.configure(&"key" if kind == "key" else &"seal", true)
    marker.add_child(model)
    var clue := Label3D.new()
    clue.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    # Label3D atualiza a tradução ao trocar o idioma com a mina já carregada.
    clue.text = "Chave da mina\nBotão direito" if kind == "key" else "Selo do Sino Partido\nBotão direito"
    clue.position.y = 0.95
    clue.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    clue.font_size = 24 if world.living else 36
    clue.pixel_size = 0.008
    clue.modulate = Color("#ffdf9d")
    marker.add_child(clue)
    return marker


## Testa só ao usar, sem busca global; a parede/grade mais próxima limita o raio.
func use_in_view(origin: Vector3, direction: Vector3, max_distance: float, target: Dictionary) -> bool:
    if not target.is_empty() and marks.has(target.pos):
        return use_marker(target.pos)
    var limit: float = minf(max_distance, float(target.get("dist", max_distance)))
    if limit <= 0.0:
        return false
    var nearest: Variant = null
    for cell: Vector3i in marks.get(_region_at(origin), []):
        var bounds := AABB(Vector3(cell) + Vector3(0.12, 1.0, 0.12), Vector3(0.76, 0.58, 0.76))
        var hit: Variant = bounds.intersects_segment(origin, origin + direction * limit)
        if hit != null:
            limit = origin.distance_to(hit)
            nearest = cell
    return nearest != null and use_marker(nearest)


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
        _save_event("Selo do Sino Partido recebido. Siga as tochas ao norte até as Raízes." if world.living else "Selo do Sino Partido recebido.")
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
    summon_at(point, region)


func summon_at(point: Vector3, region: Vector2i, practice := false) -> void:
    var actor := Boss.new()
    actor.creative_practice = practice
    boss = actor
    actor.position = point
    if world.living:
        actor.rotation.y = -PI * 0.5
    add_child(actor)
    var arena := AABB(point - Vector3(4.65, 0.0, 4.65), Vector3(9.3, 3.0, 9.3))
    var target_zone := AABB(point - Vector3(5.5, 0.25, 5.5), Vector3(11.0, 3.35, 11.0))
    actor.configure(world, arena, game.player, BossVisual.new(), target_zone)
    if not practice:
        actor.defeated.connect(_on_victory.bind(actor, region))
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.position.y = 2.1
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 42
    label.pixel_size = 0.008
    label.modulate = Color("#ffcf88")
    actor.add_child(label)
    label.text = "Brocaço  %d/%d" % [ceili(actor.hp), Boss.MAX_HP]
    actor.damaged.connect(func(_damage: float) -> void:
        if boss == actor and not actor.is_queued_for_deletion():
            label.text = "Brocaço  %d/%d" % [ceili(actor.hp), Boss.MAX_HP] if actor.hp > 0.0 else tr("Brocaço derrotado"))
    if not practice:
        game.mobs.encounter_actor = actor
    game.hud.add_message(tr("A broca atordoa! Saia da linha e ataque pelos flancos.") if world.living else tr("Brocaço acordou!"))


func _near_arena(p: Vector3, center: Vector3i) -> bool:
    return absf(p.y - center.y) < 3.5 and absf(p.x - center.x - 0.5) < 8.0 and absf(p.z - center.z - 0.5) < 8.0


func _despawn() -> void:
    var actor := boss
    boss = null
    if not is_instance_valid(actor):
        return
    if game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    actor.hide()
    actor.queue_free()
    actor.set_active(false)


func _on_victory(actor: Node3D, region: Vector2i) -> void:
    # O jogador pode sair pelo sinal de fase antes da emissão de defeated.
    if not Progress.record_victory(game.meta, _mine_id(region)):
        return
    if game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    game.count_event("Chefes derrotados")
    if layouts.has(region):
        _refresh(region)
    _save_event("Brocaço derrotado! Selo na sala do tesouro. O atalho está aberto.")


func _save_event(message: String) -> void:
    game.hud.add_message(message)
    if not game.save_game():
        game.hud.add_message("Não foi possível gravar o progresso da mina. Tente salvar novamente.")
