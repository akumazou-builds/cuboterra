extends Node3D
## Ovos usam os atores, animações e avisos naturais sem ligar os sinais de
## progresso, selos, altares ou recompensas. O duelo não entra no save.
const Ids = preload("res://scripts/core/ids.gd")
const CONTROLLERS := [
    preload("res://scripts/systems/mine_encounter.gd"),
    preload("res://scripts/systems/dona_brota_encounter.gd"),
    preload("res://scripts/systems/vitral_encounter.gd"),
    preload("res://scripts/systems/barao_encounter.gd"),
    preload("res://scripts/systems/ferrum_encounter.gd"),
    preload("res://scripts/systems/ardelume_encounter.gd"),
    preload("res://scripts/systems/odran_encounter.gd"),
]

var _game: Node3D
var _duel: Node3D
var _anchor: Vector3i


func setup(game: Node3D) -> void:
    _game = game
    _game.player.report_moved_cell = true
    _game.player.moved_cell.connect(_on_move)
    _game.player.teleported.connect(_on_move)
    _game.world.simulation_deactivated.connect(_on_chunk_off)


func spawn(id: int, cell: Vector3i) -> bool:
    if not _game.creative or Game.lan_active() or not Ids.boss_egg(id) or not _clear_space(cell):
        return false
    var index := id - Ids.BOSS_EGG_FIRST
    var at := Vector3(cell) + Vector3(.5, 0, .5)
    var axis := _cardinal_toward(_game.player.global_position - at)
    var across := Vector3(axis.z, 0, -axis.x)
    var bounds := AABB(at - Vector3(6, .25, 6), Vector3(12, 3.75, 12))
    var arena := {"boss": at, "bounds": bounds, "pedestal": at + axis * 2.0}
    match index:
        1:
            arena.boss = cell
        2:
            arena.radius = 3.3
        3:
            arena.merge(_wave_lane(at, axis))
        4:
            arena.merge({"strikes": [at + axis * 1.2, at - axis * 1.0 + across * 1.1,
                at - axis * 1.0 - across * 1.1], "radius": .65})
        5:
            arena.merge({"fan_origin": at, "fan_axis": axis, "fan_range": 4.2, "fan_half_angle": .56})
        6:
            arena.merge({"ring_origin": at, "gap_axis": axis, "ring_range": 2.8, "gap_half_angle": .48})
    clear()
    _anchor = cell
    _duel = CONTROLLERS[index].new()
    # setup() dos encontros naturais liga o terreno e o progresso; não o usamos.
    _duel.game = _game
    _duel.world = _game.world
    add_child(_duel)
    if index == 0:
        _duel.summon_at(at, Vector2i.ZERO, true)
    else:
        _duel.creative_practice = true
        _duel.arena = arena
        if index >= 2:
            _duel.duel_bounds = bounds
        _duel._summon()
    var actor: Node3D = _duel.boss
    _game.mobs.practice_actor = actor
    actor.defeated.connect(_finish.bind(_duel), CONNECT_ONE_SHOT)
    if index == 3:
        _game.hud.add_message("Barão de treino: a onda não altera o terreno.")
    return true


func _clear_space(cell: Vector3i) -> bool:
    if cell.y < 1 or cell.y > 124:
        return false
    var world: Node3D = _game.world
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            var base := cell + Vector3i(dx, 0, dz)
            if not world.is_simulation_active(base.x, base.z) or not world.is_solid(base.x, base.y - 1, base.z):
                return false
            for dy in range(3):
                var p := base + Vector3i.UP * dy
                var cover: int = world.get_block(p.x, p.y, p.z)
                var terrain_blocked := cover != Ids.AIR and not Ids.is_grass_plant(cover) and not Ids.is_petal(cover)
                if (terrain_blocked or _game.player.body.intersects_cell(p.x, p.y, p.z)
                        or _game.mobs.cell_blocked(p, _game.mobs.practice_actor)):
                    return false
    return true


func _wave_lane(at: Vector3, preferred: Vector3) -> Dictionary:
    var fallback := {}
    for axis: Vector3 in [preferred, -preferred, Vector3(-preferred.z, 0, preferred.x),
            Vector3(preferred.z, 0, -preferred.x)]:
        var source := at + axis * 2.0 + Vector3.UP * .1
        var lane := {"wave_from": source, "wave_to": source + axis * 3.0, "lane_axis": axis,
            "half_width": .55, "lane_offsets": [-1.0, 0.0, 1.0]}
        if fallback.is_empty():
            fallback = lane
        for depth in range(2):
            var offset := Vector3.DOWN * float(depth)
            var wet := true
            for step in range(4):
                var cell := Vector3i((source + offset + axis * float(step)).floor())
                if not _game.world.is_simulation_active(cell.x, cell.z) \
                        or _game.world.get_block(cell.x, cell.y, cell.z) != Ids.WATER:
                    wet = false
                    break
            if wet:
                lane.wave_from += offset
                lane.wave_to += offset
                return lane
    return fallback


static func _cardinal_toward(offset: Vector3) -> Vector3:
    if absf(offset.x) > absf(offset.z):
        return Vector3.RIGHT if offset.x > 0.0 else Vector3.LEFT
    return Vector3.BACK if offset.z > 0.0 else Vector3.FORWARD


func _on_move(at: Vector3) -> void:
    if is_instance_valid(_duel):
        var offset := at - (Vector3(_anchor) + Vector3(.5, 0, .5))
        if not _game.creative or absf(offset.y) > 4.0 or absf(offset.x) > 7.0 or absf(offset.z) > 7.0:
            clear()
        elif _duel.has_method("_update_duel"):
            _duel._update_duel(at)
        elif _duel.has_method("_update_duel_activity"):
            _duel._update_duel_activity(at)


func _on_chunk_off(chunk: Vector2i) -> void:
    if is_instance_valid(_duel) and chunk == Vector2i(_anchor.x >> 4, _anchor.z >> 4):
        clear()


func _finish(duel: Node3D) -> void:
    await get_tree().create_timer(2.0, false).timeout
    if is_instance_valid(duel) and duel == _duel:
        clear()


func clear() -> void:
    if is_instance_valid(_duel):
        _game.mobs.practice_actor = null
        if is_instance_valid(_duel.boss):
            _duel.boss.set_active(false)
        _duel.hide()
        _duel.queue_free()
        _duel = null
