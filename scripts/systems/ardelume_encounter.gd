extends "res://scripts/systems/seal_encounter.gd"
## Desafio voluntário nas Fornalhas da Terra, sem escrever nos voxels.
const Arena = preload("res://scripts/voxel/ardelume_arena_plan.gd")
const Boss = preload("res://scripts/entities/ardelume_boss.gd")
const Visual = preload("res://scripts/entities/ardelume_visual.gd")
const Progress = preload("res://scripts/core/ardelume_progress.gd")
const Reward = preload("res://scripts/core/ardelume_reward.gd")
const RewardSite = preload("res://scripts/voxel/ardelume_reward_site.gd")
const Ids = preload("res://scripts/core/ids.gd")


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    game.root_grotto.furnace_entered.connect(_on_enter)
    game.root_grotto.furnace_exited.connect(_on_leave)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_chunk_off)
    world.block_changed.connect(_on_block)
    game.player.moved_cell.connect(_update_duel)
    game.player.teleported.connect(_update_duel)
    game.stats.died.connect(_on_player_died)


func _terrain_changed(cell: Vector3i) -> void:
    var center: Vector3i = _room.center
    # Uma edição local pode reparar um piso que não aceitou o desafio.
    var check: AABB = arena.get("watch", AABB(Vector3(center) - Vector3(10, 16, 10), Vector3(21, 21, 21)))
    if not check.has_point(Vector3(cell) + Vector3.ONE * 0.5):
        return
    var was_fighting: bool = is_instance_valid(boss) and boss.hp > 0.0
    _refresh()
    if was_fighting and not is_instance_valid(boss):
        game.hud.add_message("O piso mudou. O desafio de Ardelume foi interrompido.")


func _is_defeated() -> bool:
    return Progress.is_defeated(game.meta, current_region)


func _resolve_arena() -> Dictionary:
    return Arena.resolve(world, _room)


func _make_pedestal() -> void:
    pedestal = Node3D.new()
    pedestal.name = "PedestalDeArdelume"
    pedestal.position = arena.pedestal
    var knob := MeshInstance3D.new()
    var shape := CylinderMesh.new()
    shape.radial_segments = 8
    shape.rings = 0
    shape.height = 0.42
    shape.bottom_radius = 0.31
    shape.top_radius = 0.23
    var bronze := StandardMaterial3D.new()
    bronze.albedo_color = Color("#b67848")
    bronze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shape.material = bronze
    knob.mesh = shape
    knob.position.y = 0.22
    knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pedestal.add_child(knob)
    pedestal.add_child(_label(tr("Ardelume\nBotão direito para desafiar"), 0.84, 36))
    add_child(pedestal)


func use_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if is_instance_valid(reward_pedestal):
        return _use_reward_in_view(origin, direction, reach, target)
    if (not _interior or game.stats.dead or not is_instance_valid(pedestal)
            or is_instance_valid(game.mobs.encounter_actor)):
        return false
    var limit := minf(reach, float(target.get("dist", reach)))
    var box := AABB(pedestal.global_position - Vector3(0.36, 0.0, 0.36), Vector3(0.72, 0.60, 0.72))
    if limit <= 0.0 or box.intersects_segment(origin, origin + direction * limit) == null:
        return false
    if not duel_bounds.has_point(game.player.global_position):
        game.hud.add_message("Entre no salão para desafiar Ardelume.")
        return true
    var candidate := _resolve_arena()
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
    var facing: Vector3 = arena.fan_axis
    facing.y = 0.0
    if not facing.is_zero_approx():
        actor.look_at(actor.global_position + facing)
    var model := Visual.new()
    actor.configure(world, duel_bounds, game.player, model, arena)
    model.fall_finished.connect(_on_fall_finished.bind(actor), CONNECT_ONE_SHOT)
    actor.telegraph.connect(_on_telegraph.bind(actor))
    actor.sweep_advanced.connect(_on_sweep.bind(actor))
    actor.cleared.connect(_clear_fan.bind(actor))
    if not creative_practice:
        actor.defeated.connect(_on_victory.bind(actor, current_region))
    var label := _label("Ardelume  %d/%d" % [ceili(actor.hp), Boss.MAX_HP], 1.98, 38)
    actor.add_child(label)
    actor.damaged.connect(func(_amount: float) -> void:
        if boss == actor:
            label.text = ("Ardelume  %d/%d" % [ceili(actor.hp), Boss.MAX_HP]
                if actor.hp > 0.0 else tr("Ardelume derrotado")))
    if not creative_practice:
        game.mobs.encounter_actor = actor
    _awake = false
    _update_duel(game.player.global_position)
    game.hud.add_message("Ardelume despertou. Saia do leque marcado e ataque quando a guarda abrir!")


func _label(text: String, height: float, size: int) -> Label3D:
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.position.y = height
    label.text = text
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = size
    label.pixel_size = 0.008
    label.modulate = Color("#ffd19a")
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
    if not wake and not _awake:
        _clear_fan(actor)


func _fan_owner(actor: Node3D, phase: StringName) -> bool:
    return (is_instance_valid(actor) and boss == actor and _awake
        and not actor.is_queued_for_deletion() and actor.hp > 0.0 and actor.phase == phase)


func _on_telegraph(origin: Vector3, axis: Vector3, reach: float, half_angle: float,
        duration: float, actor: Node3D) -> void:
    if not _fan_owner(actor, &"windup"):
        return
    var cue := warning
    if not is_instance_valid(cue) or cue.is_queued_for_deletion():
        cue = Visual.FanVisual.new()
        cue.name = "LequeDeArdelume"
        warning = cue
        add_child(cue)
    # Entrar na árvore pode retirar ou suspender o duelo por um sinal síncrono.
    if (_fan_owner(actor, &"windup") and warning == cue
            and is_instance_valid(cue) and not cue.is_queued_for_deletion()):
        cue.set_warning(origin, axis, reach, half_angle, duration)


func _on_sweep(origin: Vector3, axis: Vector3, inner: float, outer: float, half_angle: float,
        progress: float, actor: Node3D) -> void:
    if (_fan_owner(actor, &"sweep") and is_instance_valid(warning)
            and not warning.is_queued_for_deletion()):
        warning.set_sweep(origin, axis, inner, outer, half_angle, progress)


func _clear_fan(actor: Node3D) -> void:
    if boss == actor and is_instance_valid(warning):
        warning.clear()


func _on_player_died() -> void:
    if is_instance_valid(boss) and boss.hp > 0.0:
        _clear_arena()
        _refresh()


func _on_victory(actor: Node3D, original_region: Vector2i) -> void:
    if Progress.record_victory(game.meta, original_region):
        _finish_victory(actor, original_region, "Ardelume derrotado. O salão voltou ao silêncio.")


func _reward_pending() -> bool:
    return _interior and Reward.is_pending(game.meta, current_region)


func _resolve_reward_site() -> Dictionary:
    return RewardSite.resolve(_room, world.get_block, world.is_simulation_active)


func _build_reward(cell: Vector3i) -> Node3D:
    return RewardPedestal.build(cell, Ids.ARDELUME_SEAL, "SeloDaBrasa",
        Color("#594134"), Color("#ffd19a"))


func _use_reward_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    return _try_claim(origin, direction, reach, target, Reward.claim,
        "O apoio do selo mudou. Procure o pedestal no salão.", "Selo da Brasa recebido.")


func _on_save_failed() -> void:
    game.hud.add_message("Não foi possível gravar o progresso da Fornalha. Tente salvar novamente.")
