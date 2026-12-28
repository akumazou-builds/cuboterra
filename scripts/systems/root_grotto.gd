extends Node3D
## Ambientação subterrânea local, derivada dos voxels existentes.
## Nenhum dado de geração, colisão ou salvamento é alterado.
signal interior_entered(region: Vector2i, plan: Dictionary)
signal interior_exited
signal cathedral_entered(region: Vector2i, plan: Dictionary)
signal cathedral_exited
signal lake_entered(region: Vector2i, plan: Dictionary)
signal lake_exited
signal rust_entered(region: Vector2i, plan: Dictionary)
signal rust_exited
signal furnace_entered(region: Vector2i, plan: Dictionary)
signal furnace_exited
signal garden_entered(region: Vector2i, plan: Dictionary)
signal garden_exited

const Realms = preload("res://scripts/living/realms.gd")
const Plan = preload("res://scripts/voxel/root_grotto_plan.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Visual = preload("res://scripts/entities/root_grotto_visual.gd")
const RustPlan = preload("res://scripts/voxel/rust_gallery_plan.gd")
const RustAnchor = preload("res://scripts/voxel/rust_gallery_anchor.gd")
const RustVisual = preload("res://scripts/entities/rust_gallery_visual.gd")
const CrystalPlan = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const CrystalVisual = preload("res://scripts/entities/crystal_cathedral_visual.gd")
const LakePlan = preload("res://scripts/voxel/silent_lake_plan.gd")
const LakeVisual = preload("res://scripts/entities/silent_lake_visual.gd")
const FurnacePlan = preload("res://scripts/voxel/earth_furnace_plan.gd")
const FurnaceAnchor = preload("res://scripts/voxel/earth_furnace_anchor.gd")
const FurnaceVisual = preload("res://scripts/entities/earth_furnace_visual.gd")
const GardenPlan = preload("res://scripts/voxel/petrified_garden_plan.gd")
const GardenVisual = preload("res://scripts/entities/petrified_garden_visual.gd")
const LumeliaPlan = preload("res://scripts/voxel/lumelia_plan.gd")
const LumeliaVisual = preload("res://scripts/entities/lumelia_visual.gd")
const ChunkStorage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const REGION_SHIFT := 7
const NO_REGION := Vector2i(1073741824, 1073741824)

var game: Node3D
var world: Node3D
var _hall := -1
var region := NO_REGION
var theme := &""
var plan := {}
var sites_by_chunk := {}
var views := {}
var _deps := {}
var _edited := {}
var _near := false
var _announced := false
var _candidates_by_chunk := {}
var _candidate_columns := {}
var _lake_watch := {}
var _fixed_floor_watch := {}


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
    if not _near or views.is_empty():
        return ""
    match theme:
        &"rust":
            return "Galerias Ferruginosas"
        &"crystal":
            return "Catedrais de Cristal"
        &"lake":
            return "Lagos do Silêncio"
        &"furnace":
            return "Fornalhas da Terra"
        &"garden":
            return "Jardim Petrificado"
        &"lumelia":
            return "Jardins de Lumélia"
        _:
            return "Grutas das Raízes"


func _on_player_cell(p: Vector3) -> void:
    if not game.started:
        return
    var next := Vector2i(floori(p.x) >> REGION_SHIFT, floori(p.z) >> REGION_SHIFT)
    if world.living:
        var chunk := Vector2i(floori(p.x) >> 4,floori(p.z) >> 4)
        var index: int = Realms.BY_CHUNK.get(chunk,-1)
        if index != _hall:
            _leave()
            _hall = index
            region = next
            plan = {} if index < 0 else Realms.plan(index,world.seed_value)
            theme = &"" if index < 0 else StringName(Realms.DATA.halls[index].theme)
            _index_candidates()
    elif next != region:
        _leave()
        region = next
        _select_theme()
        _index_candidates()
    if plan.is_empty():
        return
    var center: Vector3i = plan.center
    var r: float = float(plan.radius) + (2.0 if _near else 0.0)
    var offset := Vector2(p.x - center.x - 0.5, p.z - center.z - 0.5)
    var depth := 16 if theme == &"crystal" or theme == &"lake" else 14
    var height := 14 if theme == &"crystal" else 11
    var in_zone := offset.length_squared() <= r * r and p.y >= center.y - depth and p.y <= center.y + height
    if in_zone == _near:
        return
    if not in_zone:
        _leave()
        return
    _near = true
    if theme == &"roots":
        interior_entered.emit(region, plan)
    elif theme == &"crystal":
        cathedral_entered.emit(region, plan)
    elif theme == &"lake":
        lake_entered.emit(region, plan)
    elif theme == &"rust":
        rust_entered.emit(region, plan)
    elif theme == &"furnace":
        furnace_entered.emit(region, plan)
    elif theme == &"garden":
        garden_entered.emit(region, plan)
    for key: Vector2i in _candidates_by_chunk:
        _on_activate(key)


func _select_theme() -> void:
    plan = Plan.plan(world.generator, region)
    theme = &"roots" if not plan.is_empty() else &""
    if plan.is_empty():
        plan = RustPlan.plan(world.generator, region, true)
        if not plan.is_empty():
            theme = &"rust"
    if plan.is_empty():
        plan = CrystalPlan.plan(world.generator, region, true)
        if not plan.is_empty():
            theme = &"crystal"
    if plan.is_empty():
        plan = LakePlan.plan(world.generator, region)
        if not plan.is_empty():
            theme = &"lake"
    if plan.is_empty():
        plan = FurnacePlan.plan(world.generator, region, true)
        if not plan.is_empty():
            theme = &"furnace"
    if plan.is_empty():
        plan = GardenPlan.plan(world.generator, region, true)
        if not plan.is_empty():
            theme = &"garden"
    # Tema só ambiental e CBT1, depois das variantes que já usam o salão.
    if plan.is_empty() and world._chunk_format == ChunkStorage.FORMAT_CBT1:
        plan = LumeliaPlan.plan(world.generator, region, true)
        if not plan.is_empty():
            theme = &"lumelia"


func _index_candidates() -> void:
    _candidates_by_chunk.clear()
    _candidate_columns.clear()
    _lake_watch.clear()
    _fixed_floor_watch.clear()
    for raw: Variant in plan.get("candidates", []):
        var site: Dictionary = raw if raw is Dictionary else {"cell": raw, "direction": Vector3i.UP}
        var cell: Vector3i = site.cell
        var key := Vector2i(cell.x >> 4, cell.z >> 4)
        _candidates_by_chunk.get_or_add(key, []).append(site)
        if theme in [&"furnace", &"garden", &"lumelia"]:
            for pos in _fixed_floor_cells(site):
                _fixed_floor_watch[pos] = key
        elif theme == &"lake":
            var water: Vector3i = site.water
            for pos: Vector3i in [cell, cell - Vector3i.UP, cell + Vector3i.UP, water]:
                _lake_watch[pos] = key
        elif theme == &"rust":
            var direction: Vector3i = site.direction
            var side := Vector3i(-direction.z, 0, direction.x)
            # A crosta pertence à face prevista. Não migra para a parede
            # atrás dela quando o apoio original for minerado.
            _watch_column(cell, cell.y - 1, cell.y + 1)
            _watch_column(cell + direction, cell.y, cell.y)
            _watch_column(cell - side, cell.y, cell.y)
            _watch_column(cell + side, cell.y, cell.y)
        else:
            var ceiling: int = plan.get("supports", {}).get(cell, cell.y + Anchor.MAX_UP)
            _watch_column(cell, cell.y - Anchor.MAX_DOWN, ceiling)


func _fixed_floor_cells(site: Dictionary) -> Array[Vector3i]:
    var cell: Vector3i = site.cell
    return [site.support, cell, cell + Vector3i.UP, cell + Vector3i.UP * 2]


func _watch_column(cell: Vector3i, low: int, high: int) -> void:
    var key := Vector2i(cell.x, cell.z)
    var prior: Vector2i = _candidate_columns.get(key, Vector2i(low, high))
    _candidate_columns[key] = Vector2i(mini(low, prior.x), maxi(high, prior.y))


func _in_window(key: Vector2i) -> bool:
    return _near and _candidates_by_chunk.has(key)


func _on_activate(key: Vector2i) -> void:
    if _in_window(key) and world.is_simulation_active(key.x << 4, key.y << 4):
        _build_chunk(key)


func _on_deactivate(key: Vector2i) -> void:
    _remove_chunk(key)


func _on_block_changed(pos: Vector3i, old_id: int, new_id: int) -> void:
    if not _near:
        return
    if theme in [&"furnace", &"garden", &"lumelia"]:
        # Acompanha as quatro células mesmo quando o apoio fica temporariamente
        # inválido. A coluna nunca procura uma pedra alternativa.
        if _fixed_floor_watch.has(pos) and old_id != new_id:
            _on_activate(_fixed_floor_watch[pos])
        return
    if theme == &"lake":
        # Alterar só o nível da água não muda presença nem apoio.
        if _lake_watch.has(pos) and not (Ids.is_water(old_id) and Ids.is_water(new_id)):
            _on_activate(_lake_watch[pos])
        return
    var column := Vector2i(pos.x, pos.z)
    if _candidate_columns.has(column):
        var watched: Vector2i = _candidate_columns[column]
        if pos.y >= watched.x and pos.y <= watched.y:
            _edited[pos] = true
    # Mudanças fora de uma decoração já ativa não disparam reconstrução.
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


func _allowed_wall_cell(cell: Vector3i, key: Vector2i, candidate: Vector3i, direction: Vector3i) -> bool:
    var offset := cell - candidate
    var along: int = offset.x * direction.x + offset.z * direction.z
    return (along == 0 or along == 1) and _allowed_cell(cell, key)


func _allowed_crystal_cell(cell: Vector3i, key: Vector2i, ceiling: int) -> bool:
    # Minerar o teto não transfere a agulha à pedra de cima na reabertura.
    return cell.y <= ceiling and _allowed_cell(cell, key)


func _build_chunk(key: Vector2i) -> void:
    _remove_chunk(key)
    var marks: Array = []
    var base := Vector3i(key.x << 4, 0, key.y << 4)
    var allowed := _allowed_cell.bind(key)
    for placement: Dictionary in _candidates_by_chunk[key]:
        var candidate: Vector3i = placement.cell
        var variant := hash([plan.style_seed, candidate.x, candidate.z]) & 0x7fffffff
        var anchor: Dictionary
        if theme in [&"furnace", &"garden"]:
            anchor = FurnaceAnchor.find(placement, world.get_block, allowed)
        elif theme == &"lumelia":
            anchor = _lumelia_anchor(placement, key)
        elif theme == &"lake":
            anchor = _lake_anchor(placement, key)
        elif theme == &"rust":
            var direction: Vector3i = placement.direction
            anchor = RustAnchor.find(candidate, direction, world.get_block, _allowed_wall_cell.bind(key, candidate, direction))
        elif theme == &"crystal":
            var ceiling: int = plan.get("supports", {}).get(candidate, -1)
            if ceiling <= candidate.y:
                continue
            anchor = Anchor.find(candidate, world.get_block, _allowed_crystal_cell.bind(key, ceiling), 2.0, 1.0)
            if not anchor.is_empty() and anchor.support.y != ceiling:
                continue
        else:
            anchor = Anchor.find(candidate, world.get_block, allowed, 2.0, 0.85)
        if anchor.is_empty():
            continue
        var site: Vector3i = anchor.cell
        var support_cell: Vector3i = anchor.support
        var record := {"cell": site - base, "support": support_cell - site, "variant": variant,
            "support_cell": support_cell, "dependencies": anchor.cells}
        if theme == &"lumelia":
            record["kind"] = placement.kind
        marks.append(record)
        for touched: Vector3i in anchor.cells:
            _deps[touched] = key
    if marks.is_empty():
        return
    sites_by_chunk[key] = marks
    var mesh := _mesh_for_theme(marks)
    if mesh == null or mesh.get_surface_count() == 0:
        return
    var accent := MeshInstance3D.new()
    accent.name = "%s_%d_%d" % [_theme_prefix(), key.x, key.y]
    accent.position = Vector3(base)
    accent.mesh = mesh
    accent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    views[key] = accent
    add_child(accent)
    if not _announced:
        _announced = true
        game.hud.add_message(local_name())


func _lumelia_anchor(placement: Dictionary, key: Vector2i) -> Dictionary:
    var cells := _fixed_floor_cells(placement)
    for pos in cells:
        if not _allowed_cell(pos, key):
            return {}
    if not LumeliaPlan.validate_site(world, placement):
        return {}
    return {"cell": placement.cell, "support": placement.support, "cells": cells}


func _lake_anchor(placement: Dictionary, key: Vector2i) -> Dictionary:
    var cell: Vector3i = placement.cell
    var water: Vector3i = placement.water
    if not _allowed_cell(cell, key) or Vector2i(water.x >> 4, water.z >> 4) != key:
        return {}
    var floor_cell := cell - Vector3i.UP
    var floor_id: int = world.get_block(floor_cell.x, floor_cell.y, floor_cell.z)
    if (floor_id not in Anchor.NATURAL_FLOORS or floor_id in [Ids.SAND, Ids.GRAVEL]
            or world.get_block(cell.x, cell.y, cell.z) != Ids.AIR
            or world.get_block(cell.x, cell.y + 1, cell.z) != Ids.AIR
            or not Ids.is_water(world.get_block(water.x, water.y, water.z))):
        return {}
    return {"cell": cell, "support": floor_cell, "cells": [floor_cell, cell, cell + Vector3i.UP, water]}


func _mesh_for_theme(marks: Array) -> ArrayMesh:
    match theme:
        &"rust":
            return RustVisual.build(marks)
        &"crystal":
            return CrystalVisual.build(marks)
        &"lake":
            return LakeVisual.build(marks)
        &"furnace":
            return FurnaceVisual.build(marks)
        &"garden":
            return GardenVisual.build(marks)
        &"lumelia":
            return LumeliaVisual.build(marks)
        _:
            return Visual.build(marks)


func _theme_prefix() -> String:
    match theme:
        &"rust":
            return "Ferrugem"
        &"crystal":
            return "Cristais"
        &"lake":
            return "Lagos"
        &"furnace":
            return "Fornalhas"
        &"garden":
            return "Petrificado"
        &"lumelia":
            return "Lumelia"
        _:
            return "Raizes"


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
    if _near and theme == &"roots":
        interior_exited.emit()
    elif _near and theme == &"crystal":
        cathedral_exited.emit()
    elif _near and theme == &"lake":
        lake_exited.emit()
    elif _near and theme == &"rust":
        rust_exited.emit()
    elif _near and theme == &"furnace":
        furnace_exited.emit()
    elif _near and theme == &"garden":
        garden_exited.emit()
    for key: Vector2i in sites_by_chunk.keys():
        _remove_chunk(key)
    _edited.clear()
    _near = false
    _announced = false
