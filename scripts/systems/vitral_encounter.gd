extends "res://scripts/systems/seal_encounter.gd"
## Um desafio voluntário, local a uma Catedral. Sem trabalho periódico.
const Arena = preload("res://scripts/voxel/vitral_arena_plan.gd")
const Boss = preload("res://scripts/entities/vitral_boss.gd")
const Visual = preload("res://scripts/entities/vitral_visual.gd")
const Progress = preload("res://scripts/core/vitral_progress.gd")
const Reward = preload("res://scripts/core/vitral_reward.gd")
const RewardSite = preload("res://scripts/voxel/vitral_reward_site.gd")
const Ids = preload("res://scripts/core/ids.gd")

var _pending_terrain_repair := false


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    game.root_grotto.cathedral_entered.connect(_on_enter)
    game.root_grotto.cathedral_exited.connect(_on_leave)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_chunk_off)
    world.block_changed.connect(_on_block)
    game.player.moved_cell.connect(_update_duel)
    game.player.teleported.connect(_update_duel)
    game.stats.died.connect(_on_player_died)


func _on_leave() -> void:
    _pending_terrain_repair = false
    super()


# A passagem de entrada da Catedral pode estar fora do retângulo do duelo.
func _arena_touches_chunk(key: Vector2i) -> bool:
    var approach: Vector3 = arena.approach
    return _chunk_in_range(key, duel_bounds.position.min(approach),
        (duel_bounds.end - Vector3.ONE * 0.01).max(approach))


func _terrain_changed(cell: Vector3i) -> void:
    if arena.is_empty():
        if _pending_terrain_repair:
            var offset: Vector3i = cell - _room.center
            if (absi(offset.x) <= 10 and absi(offset.z) <= 10
                    and offset.y >= -Arena.MAX_FLOOR_DROP - 1 and offset.y <= Arena.HEADROOM):
                _refresh()
        return
    var watched := AABB(duel_bounds.position - Vector3(1.0, 2.0, 1.0),
        duel_bounds.size + Vector3(2.0, 2.0, 2.0))
    if not watched.has_point(Vector3(cell) + Vector3(0.5, 0.5, 0.5)):
        return
    var was_fighting: bool = is_instance_valid(boss) and boss.hp > 0.0
    var candidate := _resolve_arena()
    if candidate == arena:
        return
    _clear_arena()
    _pending_terrain_repair = candidate.is_empty() and not Progress.is_defeated(game.meta, current_region)
    _refresh(candidate, true)
    if was_fighting:
        game.hud.add_message("O piso da Catedral mudou. O duelo foi interrompido.")


func _is_defeated() -> bool:
    return Progress.is_defeated(game.meta, current_region)


func _resolve_arena() -> Dictionary:
    return Arena.resolve(world, _room)


func _make_pedestal() -> void:
    _pending_terrain_repair = false
    pedestal = Node3D.new()
    pedestal.name = "PedestalDoVitral"
    pedestal.position = arena.pedestal
    var gem := MeshInstance3D.new()
    var crystal := BoxMesh.new()
    crystal.size = Vector3(0.50, 0.48, 0.50)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#a077e1")
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    crystal.material = material
    gem.mesh = crystal
    gem.rotation = Vector3(PI * 0.25, PI * 0.25, 0.0)
    gem.position.y = 0.29
    gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pedestal.add_child(gem)
    var label := _make_label(tr("Vitral\nBotão direito para desafiar"), 0.83, 36)
    pedestal.add_child(label)
    add_child(pedestal)


func use_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if is_instance_valid(reward_pedestal):
        return _use_reward_in_view(origin, direction, reach, target)
    if not _interior or not is_instance_valid(pedestal) or is_instance_valid(game.mobs.encounter_actor):
        return false
    var box := AABB(pedestal.global_position - Vector3(0.40, 0.0, 0.40), Vector3(0.80, 0.65, 0.80))
    var limit: float = minf(reach, float(target.get("dist", reach)))
    if box.intersects_segment(origin, origin + direction * limit) == null:
        return false
    if not duel_bounds.has_point(game.player.global_position):
        game.hud.add_message("Entre no salão para desafiar o Vitral.")
        return true
    var candidate := _resolve_arena()
    if candidate != arena:
        _clear_arena()
        _refresh(candidate, true)
        game.hud.add_message("O espaço do desafio mudou.")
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
    var model := Visual.new()
    actor.configure(world, duel_bounds, game.player, model, float(arena.radius))
    model.fall_finished.connect(_on_fall_finished.bind(actor), CONNECT_ONE_SHOT)
    actor.telegraph.connect(_show_cross.bind(&"windup", actor))
    actor.refraction_at.connect(_show_refraction.bind(actor))
    actor.telegraph_cleared.connect(_clear_cross.bind(actor))
    actor.phase_changed.connect(_on_phase_changed.bind(actor))
    if not creative_practice:
        actor.defeated.connect(_on_victory.bind(actor, current_region))
    var label := _make_label("Vitral  %d/%d" % [ceili(actor.hp), Boss.MAX_HP], 2.48, 40)
    actor.add_child(label)
    actor.damaged.connect(func(_amount: float) -> void:
        if boss == actor:
            label.text = ("Vitral  %d/%d" % [ceili(actor.hp), Boss.MAX_HP]
                if actor.hp > 0.0 else tr("Vitral derrotado")))
    if not creative_practice:
        game.mobs.encounter_actor = actor
    _awake = false
    _update_duel(game.player.global_position)
    game.hud.add_message("Vitral despertou. Saia das faixas e ataque quando o brilho baixar!")


func _make_label(value: String, height: float, size: int) -> Label3D:
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.position.y = height
    label.text = value
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = size
    label.pixel_size = 0.009
    label.modulate = Color("#e5d5fc")
    return label


func _update_duel(pos: Vector3) -> void:
    if not is_instance_valid(boss) or boss.hp <= 0.0:
        return
    var should_wake := duel_bounds.has_point(pos)
    if should_wake == _awake and should_wake == boss.is_physics_processing():
        return
    var actor := boss
    _awake = should_wake
    actor.set_active(_awake)
    if not should_wake and boss == actor:
        _clear_cross(actor)


func _show_cross(point: Vector3, length: float, width: float, seconds: float, phase: StringName, actor: Node3D) -> void:
    if not is_instance_valid(actor) or boss != actor or not _awake or actor.hp <= 0.0:
        return
    var cue := warning
    if not is_instance_valid(cue) or cue.is_queued_for_deletion():
        cue = Visual.CrossVisual.new()
        cue.name = "FaixasDoVitral"
        warning = cue
        add_child(cue)
    # Entrar na árvore pode retirar o duelo dentro de um sinal síncrono.
    if boss == actor and _awake and warning == cue and is_instance_valid(cue) and not cue.is_queued_for_deletion():
        cue.set_cross(point, length, width, phase, 0.0, seconds)


func _show_refraction(point: Vector3, length: float, width: float, actor: Node3D) -> void:
    _show_cross(point, length, width, 0.0, &"refraction", actor)


func _on_phase_changed(phase: StringName, actor: Node3D) -> void:
    if phase == &"exposed" or phase == &"idle" or phase == &"dead":
        _clear_cross(actor)


func _clear_cross(actor: Node3D) -> void:
    if boss == actor and is_instance_valid(warning):
        warning.clear_cross()


func _reset_pattern(cue: Node3D) -> void:
    cue.clear_cross()


func _on_player_died() -> void:
    if is_instance_valid(boss) and boss.hp > 0.0:
        _clear_arena()
        _refresh()


func _on_victory(actor: Node3D, original_region: Vector2i) -> void:
    if Progress.record_victory(game.meta, original_region):
        _finish_victory(actor, original_region, "Vitral derrotado. A Catedral voltou ao silêncio.")


func _reward_pending() -> bool:
    return _interior and not game.creative and Reward.is_pending(game.meta, current_region)


func _resolve_reward_site() -> Dictionary:
    return RewardSite.resolve(_room, world.get_block, world.is_simulation_active)


func _build_reward(cell: Vector3i) -> Node3D:
    return RewardPedestal.build(cell, Ids.VITRAL_SEAL, "SeloDoPrisma",
        Color("#423654"), Color("#e9ddff"))


func _use_reward_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    return _try_claim(origin, direction, reach, target, Reward.claim,
        "O apoio do selo mudou. Procure o pedestal na Catedral.", "Selo do Prisma recebido.")


func _on_save_failed() -> void:
    game.hud.add_message("Não foi possível gravar o progresso da Catedral. Tente salvar novamente.")
