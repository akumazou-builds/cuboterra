extends Node3D
## Confronto final após o ritual; a restauração é visual e derivada da vitória.
const RewardPedestal = preload("res://scripts/entities/boss_reward_pedestal.gd")
const Arena = preload("res://scripts/voxel/odran_arena_plan.gd")
const Boss = preload("res://scripts/entities/odran_boss.gd")
const Visual = preload("res://scripts/entities/odran_visual.gd")
const Progress = preload("res://scripts/core/odran_progress.gd")
const Ritual = preload("res://scripts/core/odran_ritual_progress.gd")

var game: Node3D
var world: Node3D
var pedestal: Node3D
var boss: Node3D
var creative_practice := false
var warning: Node3D
var restoration: Node3D
var current_region := Vector2i.ZERO
var arena := {}
var duel_bounds := AABB()
var _interior := false
var _garden := {}
var _restore_site := {}
var _quest_open := false
var _won := false
var _awake := false
var _queued_save := false


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    game.root_grotto.garden_entered.connect(_on_enter)
    game.root_grotto.garden_exited.connect(_on_leave)
    game.odran_ritual.ritual_opened.connect(_on_ritual_opened)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_chunk_off)
    world.block_changed.connect(_on_block)
    game.player.moved_cell.connect(_update_duel)
    game.player.teleported.connect(_update_duel)
    game.stats.died.connect(_on_player_died)


func _on_enter(region: Vector2i, garden: Dictionary) -> void:
    current_region = region
    _garden = garden
    _interior = true
    _quest_open = Ritual.is_armed(game.meta, region)
    _won = Progress.is_defeated(game.meta, region)
    _refresh()


func _on_ritual_opened(region: Vector2i) -> void:
    if _interior and current_region == region:
        _quest_open = Ritual.is_armed(game.meta, region)
        _refresh()


func _on_leave() -> void:
    _interior = false
    _garden = {}
    _quest_open = false
    _won = false
    _clear_arena()


func _on_chunk(key: Vector2i) -> void:
    if not _interior or not (_quest_open or _won):
        return
    var center: Vector3i = _garden.center
    var origin := Vector2i(center.x >> 4, center.z >> 4)
    if absi(key.x - origin.x) > 1 or absi(key.y - origin.y) > 1:
        return
    if _won:
        if not is_instance_valid(restoration) and not is_instance_valid(boss):
            _show_palace()
    elif arena.is_empty():
        _refresh()


func _on_chunk_off(key: Vector2i) -> void:
    if is_instance_valid(restoration) and _touches_chunk(_restore_site.get("watch", AABB()), key):
        _remove_palace()
    if not arena.is_empty() and _touches_chunk(arena.get("watch", duel_bounds), key):
        if _won:
            _remove_boss()
            arena = {}
            duel_bounds = AABB()
        else:
            _clear_arena()


func _touches_chunk(box: AABB, key: Vector2i) -> bool:
    var first := box.position
    var last := box.end - Vector3.ONE * 0.01
    return box.has_volume() and key.x >= (floori(first.x) >> 4) and key.x <= (floori(last.x) >> 4) \
        and key.y >= (floori(first.z) >> 4) and key.y <= (floori(last.z) >> 4)


func _on_block(cell: Vector3i, _old_id: int, _new_id: int) -> void:
    if not _interior or not (_quest_open or _won):
        return
    if _won:
        var restored_watch: AABB = _restore_site.get("watch", AABB())
        if restored_watch.has_point(Vector3(cell) + Vector3.ONE * 0.5):
            _show_palace()
        return
    var center: Vector3i = _garden.center
    # Uma edição local pode reparar um piso que não aceitou o desafio.
    var check: AABB = arena.get("watch", AABB(Vector3(center) - Vector3(10, 16, 10), Vector3(21, 21, 21)))
    if not check.has_point(Vector3(cell) + Vector3.ONE * 0.5):
        return
    var was_fighting: bool = is_instance_valid(boss) and boss.hp > 0.0
    _refresh()
    if was_fighting and not is_instance_valid(boss):
        game.hud.add_message("O piso mudou. O desafio de Odran foi interrompido.")


func _refresh(candidate: Dictionary = {}, resolved: bool = false) -> void:
    if not _interior or not (_quest_open or _won):
        return
    if _won:
        if not is_instance_valid(boss):
            _show_palace()
        return
    if not resolved:
        candidate = Arena.resolve(world, _garden)
    if candidate != arena:
        _clear_arena()
        if not candidate.is_empty():
            arena = candidate
            duel_bounds = candidate.bounds
    if arena.is_empty():
        return
    if not is_instance_valid(pedestal) and not is_instance_valid(boss):
        _make_pedestal()


func _make_pedestal() -> void:
    pedestal = Node3D.new()
    pedestal.name = "PedestalDeOdran"
    pedestal.position = arena.pedestal
    var knob := MeshInstance3D.new()
    var shape := CylinderMesh.new()
    shape.radial_segments = 8
    shape.rings = 0
    shape.height = 0.42
    shape.bottom_radius = 0.31
    shape.top_radius = 0.23
    var bronze := StandardMaterial3D.new()
    bronze.albedo_color = Color("#b9a05a")
    bronze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shape.material = bronze
    knob.mesh = shape
    knob.position.y = 0.22
    knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pedestal.add_child(knob)
    pedestal.add_child(_label(tr("Odran\nBotão direito para desafiar"), 0.84, 36))
    add_child(pedestal)


func use_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if (not _interior or _won or not _quest_open or game.stats.dead or not is_instance_valid(pedestal)
            or is_instance_valid(game.mobs.encounter_actor)):
        return false
    var limit := minf(reach, float(target.get("dist", reach)))
    var box := AABB(pedestal.global_position - Vector3(0.36, 0.0, 0.36), Vector3(0.72, 0.60, 0.72))
    if limit <= 0.0 or box.intersects_segment(origin, origin + direction * limit) == null:
        return false
    if not duel_bounds.has_point(game.player.global_position):
        game.hud.add_message("Entre no salão para desafiar Odran.")
        return true
    if not Ritual.is_armed(game.meta, current_region):
        return false
    var candidate := Arena.resolve(world, _garden)
    if candidate != arena:
        _refresh(candidate, true)
        game.hud.add_message("O piso do desafio mudou.")
        return true
    _summon()
    return true


func _summon() -> void:
    _remove_pedestal()
    var actor := Boss.new()
    actor.creative_practice = creative_practice
    boss = actor
    actor.position = arena.boss
    add_child(actor)
    var facing: Vector3 = arena.pedestal - arena.boss
    facing.y = 0.0
    if not facing.is_zero_approx():
        actor.look_at(actor.global_position + facing)
    var model := Visual.new()
    actor.configure(world, duel_bounds, game.player, model, arena)
    model.fall_finished.connect(_on_fall_finished.bind(actor), CONNECT_ONE_SHOT)
    actor.telegraph.connect(_on_telegraph.bind(actor))
    actor.ring_advanced.connect(_on_ring.bind(actor))
    actor.cleared.connect(_clear_crown.bind(actor))
    if not creative_practice:
        actor.defeated.connect(_on_victory.bind(actor, current_region))
    var label := _label("Odran  %d/%d" % [ceili(actor.hp), Boss.MAX_HP], 2.65, 40)
    actor.add_child(label)
    actor.damaged.connect(func(_amount: float) -> void:
        if boss == actor:
            label.text = ("Odran  %d/%d" % [ceili(actor.hp), Boss.MAX_HP]
                if actor.hp > 0.0 else tr("Odran derrotado")))
    if not creative_practice:
        game.mobs.encounter_actor = actor
    _awake = false
    _update_duel(game.player.global_position)
    game.hud.add_message("Odran despertou. Entre na abertura da coroa e ataque quando a guarda abrir!")


func _label(text: String, height: float, size: int) -> Label3D:
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.position.y = height
    label.text = text
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = size
    label.pixel_size = 0.008
    label.modulate = Color("#eee2be")
    return label


func _update_duel(pos: Vector3) -> void:
    if not is_instance_valid(boss) or boss.hp <= 0.0:
        return
    var wake := duel_bounds.has_point(pos)
    if wake == _awake and wake == boss.is_physics_processing():
        return
    var actor := boss
    _awake = wake
    actor.set_active(wake)
    if not wake:
        _clear_crown(actor)


func _on_telegraph(origin: Vector3, gap_axis: Vector3, reach: float, gap_half_angle: float,
        duration: float, actor: Node3D) -> void:
    if boss != actor or not _awake:
        return
    if not is_instance_valid(warning):
        warning = Visual.CrownVisual.new()
        warning.name = "CoroaDeOdran"
        add_child(warning)
    warning.set_warning(origin, gap_axis, reach, gap_half_angle, duration)


func _on_ring(origin: Vector3, gap_axis: Vector3, inner: float, outer: float, gap_half_angle: float,
        progress: float, actor: Node3D) -> void:
    if boss == actor and _awake and is_instance_valid(warning):
        warning.set_ring(origin, gap_axis, inner, outer, gap_half_angle, progress)


func _clear_crown(actor: Node3D) -> void:
    if boss == actor and is_instance_valid(warning):
        warning.clear()


func _remove_pedestal() -> void:
    RewardPedestal.dismiss(pedestal)
    pedestal = null


func _clear_arena() -> void:
    arena = {}
    duel_bounds = AABB()
    _remove_pedestal()
    _remove_boss()
    _remove_palace()
    _restore_site = {}


func _remove_boss() -> void:
    var actor := boss
    boss = null
    _awake = false
    if is_instance_valid(warning):
        warning.clear()
        warning.queue_free()
    warning = null
    if is_instance_valid(actor):
        if game.mobs.encounter_actor == actor:
            game.mobs.encounter_actor = null
        actor.hide()
        actor.queue_free()
        actor.set_active(false)


func _on_player_died() -> void:
    if is_instance_valid(boss) and boss.hp > 0.0:
        _clear_arena()
        _refresh()


func _on_fall_finished(actor: Node3D) -> void:
    if boss == actor and actor.hp <= 0.0:
        _remove_boss()
        if _won:
            _show_palace()


func _show_palace() -> void:
    if not _interior or not _won or is_instance_valid(boss):
        return
    var site := Arena.restore_site(world, _garden)
    if site == _restore_site and is_instance_valid(restoration):
        return
    _remove_palace()
    _restore_site = site
    if not site.has("position"):
        return
    restoration = Visual.PalaceVisual.new()
    restoration.name = "PalacioRestaurado"
    restoration.position = site.position
    add_child(restoration)
    restoration.look_at(restoration.global_position + Vector3.LEFT)
    restoration.add_child(_label(tr("Palácio restaurado"), 2.55, 40))


func _remove_palace() -> void:
    if is_instance_valid(restoration):
        restoration.hide()
        restoration.queue_free()
    restoration = null


func _on_victory(actor: Node3D, original_region: Vector2i) -> void:
    # O registro pertence ao duelo original, até numa saída no sinal de morte.
    if not Progress.record_victory(game.meta, original_region):
        return
    if game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    if boss == actor:
        _awake = false
        if is_instance_valid(warning):
            warning.clear()
            warning.queue_free()
            warning = null
    if _interior and current_region == original_region:
        _won = true
        _remove_pedestal()
        if not is_instance_valid(boss):
            _show_palace()
    game.odran_ritual.refresh_after_victory(original_region)
    game.count_event("Chefes derrotados")
    game.hud.add_message("Odran derrotado. O Palácio foi restaurado.")
    if not _queued_save:
        _queued_save = true
        _save_victory.call_deferred()


func _save_victory() -> void:
    _queued_save = false
    if not is_instance_valid(game) or not game.is_inside_tree() or game.is_queued_for_deletion():
        return
    if not game.save_game():
        game.hud.add_message("Não foi possível gravar a vitória. Tente salvar novamente.")
