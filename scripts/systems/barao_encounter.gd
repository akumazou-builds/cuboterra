extends "res://scripts/systems/seal_encounter.gd"
## Desafio voluntário em Lagos aptos. Não escreve o nível de água ou o terreno.
const Arena = preload("res://scripts/voxel/barao_arena_plan.gd")
const Boss = preload("res://scripts/entities/barao_boss.gd")
const Visual = preload("res://scripts/entities/barao_visual.gd")
const Progress = preload("res://scripts/core/barao_progress.gd")
const Reward = preload("res://scripts/core/barao_reward.gd")
const RewardSite = preload("res://scripts/voxel/barao_reward_site.gd")
const Ids = preload("res://scripts/core/ids.gd")


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    game.root_grotto.lake_entered.connect(_on_enter)
    game.root_grotto.lake_exited.connect(_on_leave)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_chunk_off)
    world.block_changed.connect(_on_block)
    game.player.moved_cell.connect(_update_duel)
    game.player.teleported.connect(_update_duel)
    game.stats.died.connect(_on_player_died)


func _room_center() -> Vector3i:
    return _room.lake_center


func _terrain_changed(cell: Vector3i) -> void:
    var lake_center: Vector3i = _room.lake_center
    # Quando a bacia estiver imprópria, um reparo local permite revalidar.
    var check: AABB = arena.get("watch", AABB(Vector3(lake_center) - Vector3(8, 4, 8), Vector3(17, 9, 17)))
    if not check.has_point(Vector3(cell) + Vector3.ONE * 0.5):
        return
    var was_fighting: bool = is_instance_valid(boss) and boss.hp > 0.0
    _refresh()
    if was_fighting and not is_instance_valid(boss):
        game.hud.add_message("A margem mudou. O desafio do Barão foi interrompido.")


func _is_defeated() -> bool:
    return Progress.is_defeated(game.meta, current_region)


func _resolve_arena() -> Dictionary:
    return Arena.resolve(world, _room)


func _make_pedestal() -> void:
    pedestal = Node3D.new()
    pedestal.name = "PedestalDoBarao"
    pedestal.position = arena.pedestal
    var knob := MeshInstance3D.new()
    var shape := CylinderMesh.new()
    shape.radial_segments = 8
    shape.rings = 0
    shape.height = 0.42
    shape.bottom_radius = 0.31
    shape.top_radius = 0.23
    var bronze := StandardMaterial3D.new()
    bronze.albedo_color = Color("#5fae9d")
    bronze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shape.material = bronze
    knob.mesh = shape
    knob.position.y = 0.22
    knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pedestal.add_child(knob)
    pedestal.add_child(_label(tr("Barão das Comportas\nBotão direito para desafiar"), 0.84, 36))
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
        game.hud.add_message("Aproxime-se da margem para desafiar o Barão.")
        return true
    var candidate := _resolve_arena()
    if candidate != arena:
        _refresh(candidate, true)
        game.hud.add_message("A margem do desafio mudou.")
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
    var facing: Vector3 = (arena.wave_to - arena.wave_from).normalized()
    if not facing.is_zero_approx():
        actor.look_at(actor.global_position + facing)
    var model := Visual.new()
    actor.configure(world, duel_bounds, game.player, model, arena)
    model.fall_finished.connect(_on_fall_finished.bind(actor), CONNECT_ONE_SHOT)
    actor.telegraph.connect(_on_telegraph.bind(actor))
    actor.crest_advanced.connect(_on_crest.bind(actor))
    actor.cleared.connect(_clear_wave.bind(actor))
    if not creative_practice:
        actor.defeated.connect(_on_victory.bind(actor, current_region))
    var label := _label("Barão  %d/%d" % [ceili(actor.hp), Boss.MAX_HP], 2.48, 38)
    actor.add_child(label)
    actor.damaged.connect(func(_amount: float) -> void:
        if boss == actor:
            label.text = ("Barão  %d/%d" % [ceili(actor.hp), Boss.MAX_HP]
                if actor.hp > 0.0 else tr("Barão derrotado")))
    if not creative_practice:
        game.mobs.encounter_actor = actor
    _awake = false
    _update_duel(game.player.global_position)
    game.hud.add_message("O Barão despertou. Saia da faixa e ataque quando a comporta abrir!")


func _label(text: String, height: float, size: int) -> Label3D:
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.position.y = height
    label.text = text
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = size
    label.pixel_size = 0.008
    label.modulate = Color("#bfe7dd")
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
        _clear_wave(actor)


func _wave_owner(actor: Node3D, phase: StringName) -> bool:
    return (is_instance_valid(actor) and boss == actor and _awake
        and not actor.is_queued_for_deletion() and actor.hp > 0.0 and actor.phase == phase)


func _on_telegraph(start: Vector3, axis: Vector3, length: float, half_width: float,
        duration: float, actor: Node3D) -> void:
    if not _wave_owner(actor, &"windup"):
        return
    var cue := warning
    if not is_instance_valid(cue) or cue.is_queued_for_deletion():
        cue = Visual.WaveVisual.new()
        cue.name = "OndaDasComportas"
        warning = cue
        add_child(cue)
    # Entrar na árvore pode retirar ou suspender o duelo por um sinal síncrono.
    if (_wave_owner(actor, &"windup") and warning == cue
            and is_instance_valid(cue) and not cue.is_queued_for_deletion()):
        cue.set_warning(start, axis, length, half_width, duration)


func _on_crest(center: Vector3, axis: Vector3, half_width: float, half_depth: float,
        progress: float, actor: Node3D) -> void:
    if (_wave_owner(actor, &"wave") and is_instance_valid(warning)
            and not warning.is_queued_for_deletion()):
        warning.set_crest(center, axis, half_width, half_depth, progress)


func _clear_wave(actor: Node3D) -> void:
    if boss == actor and is_instance_valid(warning):
        warning.clear()


func _on_player_died() -> void:
    if is_instance_valid(boss) and boss.hp > 0.0:
        _clear_arena()
        _refresh()


func _on_victory(actor: Node3D, original_region: Vector2i) -> void:
    if Progress.record_victory(game.meta, original_region):
        _finish_victory(actor, original_region, "Barão derrotado. A água voltou a ficar calma.")


func _reward_pending() -> bool:
    return _interior and Reward.is_pending(game.meta, current_region)


func _resolve_reward_site() -> Dictionary:
    return RewardSite.resolve(_room, world.get_block, world.is_simulation_active)


func _build_reward(cell: Vector3i) -> Node3D:
    return RewardPedestal.build(cell, Ids.BARAO_SEAL, "SeloDaMare",
        Color("#31454b"), Color("#bfe7dd"))


func _use_reward_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    return _try_claim(origin, direction, reach, target, Reward.claim,
        "O apoio do selo mudou. Procure o pedestal na margem.", "Selo da Maré recebido.")


func _on_save_failed() -> void:
    game.hud.add_message("Não foi possível gravar o progresso do Lago. Tente salvar novamente.")
