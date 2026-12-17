extends Node3D
## Grutas das Raízes: apresentação local, derivada dos voxels existentes.
## Nenhum dado de geração, colisão ou salvamento é alterado.
signal interior_entered(region: Vector2i, plan: Dictionary)
signal interior_exited

const Plan = preload("res://scripts/voxel/root_grotto_plan.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Visual = preload("res://scripts/entities/root_grotto_visual.gd")
const REGION_SHIFT := 7
const NO_REGION := Vector2i(1073741824, 1073741824)

var game: Node3D
var world: Node3D
var region := NO_REGION
var plan := {}
var sites_by_chunk := {}
var views := {}
var _deps := {}
var _edited := {}
var _near := false
var _announced := false
var _candidates_by_chunk := {}
var _candidate_columns := {}


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    world.simulation_activated.connect(_on_activate)
    world.simulation_deactivated.connect(_on_deactivate)
    world.block_changed.connect(_on_block_changed)
    game.player.teleported.connect(_on_player_cell)
    game.player.moved_cell.connect(_on_player_cell)


func start_at(position_in_world: Vector3) -> void:
    _on_player_cell(position_in_world)


func local_name() -> String:
    return "Grutas das Raízes" if _near and not views.is_empty() else ""


func _on_player_cell(p: Vector3) -> void:
    if not game.started:
        return
    var next := Vector2i(floori(p.x) >> REGION_SHIFT, floori(p.z) >> REGION_SHIFT)
    if next != region:
        _leave()
        region = next
        plan = Plan.plan(world.generator, region)
        _candidates_by_chunk.clear()
        _candidate_columns.clear()
        for cell: Vector3i in plan.get("candidates", []):
            var key := Vector2i(cell.x >> 4, cell.z >> 4)
            _candidates_by_chunk.get_or_add(key, []).append(cell)
            _candidate_columns[Vector2i(cell.x, cell.z)] = cell.y
    if plan.is_empty():
        return
    var center: Vector3i = plan.center
    var r: float = float(plan.radius) + (2.0 if _near else 0.0)
    var offset := Vector2(p.x - center.x - 0.5, p.z - center.z - 0.5)
    var in_zone := offset.length_squared() <= r * r and p.y >= center.y - 14 and p.y <= center.y + 11
    if in_zone == _near:
        return
    if not in_zone:
        _leave()
        return
    _near = true
    interior_entered.emit(region, plan)
    for key: Vector2i in _candidates_by_chunk:
        _on_activate(key)


func _in_window(key: Vector2i) -> bool:
    return _near and _candidates_by_chunk.has(key)


func _on_activate(key: Vector2i) -> void:
    if _in_window(key) and world.is_simulation_active(key.x << 4, key.y << 4):
        _build_chunk(key)


func _on_deactivate(key: Vector2i) -> void:
    _remove_chunk(key)


func _on_block_changed(pos: Vector3i, _old: int, _new: int) -> void:
    if not _near:
        return
    var column := Vector2i(pos.x, pos.z)
    if _candidate_columns.has(column):
        var probe_y: int = _candidate_columns[column]
        if pos.y >= probe_y - Anchor.MAX_DOWN and pos.y <= probe_y + Anchor.MAX_UP:
            _edited[pos] = true
    # Mudanças fora de uma raiz já ativa não disparam reconstrução.
    if _deps.has(pos):
        var key: Vector2i = _deps[pos]
        _on_activate(key)


func _allowed_cell(cell: Vector3i, key: Vector2i) -> bool:
    if cell.y < 4 or cell.y >= 126 or Vector2i(cell.x >> 4, cell.z >> 4) != key or _edited.has(cell):
        return false
    var center: Vector3i = plan.center
    var limit: int = mini(18, int(plan.radius))
    var gap := Vector2i(cell.x - center.x, cell.z - center.z)
    return gap.length_squared() <= limit * limit


func _build_chunk(key: Vector2i) -> void:
    _remove_chunk(key)
    var marks: Array = []
    var base := Vector3i(key.x << 4, 0, key.y << 4)
    var allowed := _allowed_cell.bind(key)
    for candidate: Vector3i in _candidates_by_chunk[key]:
        var variant := hash([plan.style_seed, candidate.x, candidate.z]) & 0x7fffffff
        var anchor := Anchor.find(candidate, world.get_block, allowed, 2.0, 0.85)
        if anchor.is_empty():
            continue
        var site: Vector3i = anchor.cell
        marks.append({"cell": site - base, "support": Vector3i.UP, "variant": variant,
            "support_cell": anchor.support, "dependencies": anchor.cells})
        for touched: Vector3i in anchor.cells:
            _deps[touched] = key
    if marks.is_empty():
        return
    sites_by_chunk[key] = marks
    var mesh := Visual.build(marks)
    if mesh == null or mesh.get_surface_count() == 0:
        return
    var accent := MeshInstance3D.new()
    accent.name = "Raizes_%d_%d" % [key.x, key.y]
    accent.position = Vector3(base)
    accent.mesh = mesh
    accent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    views[key] = accent
    add_child(accent)
    if not _announced:
        _announced = true
        game.hud.add_message("Grutas das Raízes")


func _remove_chunk(key: Vector2i) -> void:
    for site: Dictionary in sites_by_chunk.get(key, []):
        for cell: Vector3i in site.dependencies:
            _deps.erase(cell)
    sites_by_chunk.erase(key)
    var view: MeshInstance3D = views.get(key)
    if view != null:
        view.hide()
        view.queue_free()
        views.erase(key)


func _leave() -> void:
    if _near:
        interior_exited.emit()
    for key: Vector2i in sites_by_chunk.keys():
        _remove_chunk(key)
    _edited.clear()
    _near = false
    _announced = false
