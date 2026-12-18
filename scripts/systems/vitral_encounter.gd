extends Node3D
## Um desafio voluntário, local a uma Catedral. Sem trabalho periódico.
const Arena = preload("res://scripts/voxel/vitral_arena_plan.gd")
const Boss = preload("res://scripts/entities/vitral_boss.gd")
const Visual = preload("res://scripts/entities/vitral_visual.gd")
const Progress = preload("res://scripts/core/vitral_progress.gd")
const Reward = preload("res://scripts/core/vitral_reward.gd")
const RewardSite = preload("res://scripts/voxel/vitral_reward_site.gd")
const RewardPedestal = preload("res://scripts/entities/boss_reward_pedestal.gd")
const Ids = preload("res://scripts/core/ids.gd")

var game: Node3D
var world: Node3D
var pedestal: Node3D
var reward_pedestal: Node3D
var _reward_site := {}
var boss: Node3D
var creative_practice := false
var warning: Node3D
var current_region := Vector2i.ZERO
var duel_bounds := AABB()
var _interior := false
var _awake := false
var _victory_save_queued := false
var _pending_terrain_repair := false
var _cathedral := {}
var arena := {}


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    game.root_grotto.cathedral_entered.connect(_on_enter)
    game.root_grotto.cathedral_exited.connect(_on_leave)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_deactivate)
    world.block_changed.connect(_on_block)
    game.player.moved_cell.connect(_update_duel)
    game.player.teleported.connect(_update_duel)
    game.stats.died.connect(_on_player_died)


func _on_enter(region: Vector2i, plan: Dictionary) -> void:
    current_region = region
    _cathedral = plan
    _interior = true
    if _reward_pending():
        _refresh_reward()
    else:
        _prepare()


func _on_leave() -> void:
    _interior = false
    _pending_terrain_repair = false
    _cathedral = {}
    _clear_reward()
    _clear_arena()


func _on_chunk(key: Vector2i) -> void:
    if not _interior:
        return
    var center: Vector3i = _cathedral.center
    var middle := Vector2i(center.x >> 4, center.z >> 4)
    if absi(middle.x - key.x) > 1 or absi(middle.y - key.y) > 1:
        return
    if _reward_pending():
        if not is_instance_valid(reward_pedestal):
            _refresh_reward()
    elif arena.is_empty():
        _prepare()


func _on_deactivate(key: Vector2i) -> void:
    if is_instance_valid(reward_pedestal):
        for kind: String in ["cell", "approach"]:
            var at: Vector3i = _reward_site[kind]
            if key == Vector2i(at.x >> 4, at.z >> 4):
                _remove_reward_pedestal()
                break
    if arena.is_empty():
        return
    var approach: Vector3 = arena.approach
    var first := duel_bounds.position.min(approach)
    var last := (duel_bounds.end - Vector3.ONE * 0.01).max(approach)
    if (key.x >= (floori(first.x) >> 4) and key.x <= (floori(last.x) >> 4)
            and key.y >= (floori(first.z) >> 4) and key.y <= (floori(last.z) >> 4)):
        _clear_arena()


func _on_block(cell: Vector3i, _old: int, _new: int) -> void:
    if not _interior:
        return
    if _reward_pending():
        var watch: AABB = _reward_site.get("watch", AABB())
        if watch.has_point(Vector3(cell) + Vector3.ONE * 0.5):
            _refresh_reward()
        return
    if arena.is_empty():
        if _pending_terrain_repair:
            var offset: Vector3i = cell - _cathedral.center
            if (absi(offset.x) <= 10 and absi(offset.z) <= 10
                    and offset.y >= -Arena.MAX_FLOOR_DROP - 1 and offset.y <= Arena.HEADROOM):
                _prepare()
        return
    var watched := AABB(duel_bounds.position - Vector3(1.0, 2.0, 1.0),
        duel_bounds.size + Vector3(2.0, 2.0, 2.0))
    if not watched.has_point(Vector3(cell) + Vector3(0.5, 0.5, 0.5)):
        return
    var was_fighting: bool = is_instance_valid(boss) and boss.hp > 0.0
    var candidate := Arena.resolve(world, _cathedral)
    if candidate == arena:
        return
    _clear_arena()
    _pending_terrain_repair = candidate.is_empty() and not Progress.is_defeated(game.meta, current_region)
    _prepare(candidate, true)
    if was_fighting:
        game.hud.add_message("O piso da Catedral mudou. O duelo foi interrompido.")


func _prepare(candidate: Dictionary = {}, resolved: bool = false) -> void:
    if not _interior or Progress.is_defeated(game.meta, current_region):
        return
    if not resolved:
        candidate = Arena.resolve(world, _cathedral)
    if candidate.is_empty():
        return
    _pending_terrain_repair = false
    arena = candidate
    duel_bounds = candidate.bounds
    pedestal = Node3D.new()
    pedestal.name = "PedestalDoVitral"
    pedestal.position = candidate.pedestal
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
    var candidate := Arena.resolve(world, _cathedral)
    if candidate != arena:
        _clear_arena()
        _prepare(candidate, true)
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


func _remove_cross() -> void:
    var cue := warning
    warning = null
    if is_instance_valid(cue):
        cue.clear_cross()
        if is_instance_valid(cue):
            cue.queue_free()


func _remove_pedestal() -> void:
    if is_instance_valid(pedestal):
        pedestal.hide()
        pedestal.queue_free()
    pedestal = null


func _clear_arena() -> void:
    arena = {}
    duel_bounds = AABB()
    _remove_pedestal()
    _remove_boss()


func _remove_boss() -> void:
    var actor := boss
    boss = null
    _awake = false
    if is_instance_valid(actor) and game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    _remove_cross()
    if is_instance_valid(actor):
        actor.hide()
        actor.queue_free()
        actor.set_active(false)


func _on_player_died() -> void:
    if is_instance_valid(boss) and boss.hp > 0.0:
        _clear_arena()
        _prepare()


func _on_fall_finished(actor: Node3D) -> void:
    if boss == actor and actor.hp <= 0.0:
        _remove_boss()


func _on_victory(actor: Node3D, original_region: Vector2i) -> void:
    # Nunca limpe o ator de outra arena a partir de um sinal reentrante.
    if not Progress.record_victory(game.meta, original_region):
        return
    if game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    if boss == actor:
        _awake = false
        _remove_cross()
    if _interior and current_region == original_region:
        _remove_pedestal()
        _refresh_reward()
    game.count_event("Chefes derrotados")
    game.hud.add_message("Vitral derrotado. A Catedral voltou ao silêncio.")
    _queue_progress_save()


func _reward_pending() -> bool:
    return _interior and not game.creative and Reward.is_pending(game.meta, current_region)


func _refresh_reward() -> void:
    if not _reward_pending():
        _clear_reward()
        return
    var choice := RewardSite.resolve(_cathedral, world.get_block, world.is_simulation_active)
    if choice == _reward_site and is_instance_valid(reward_pedestal):
        return
    _remove_reward_pedestal()
    _reward_site = choice
    if not choice.has("cell"):
        return
    reward_pedestal = RewardPedestal.build(choice.cell, Ids.VITRAL_SEAL, "SeloDoPrisma",
        Color("#423654"), Color("#e9ddff"))
    add_child(reward_pedestal)


func _use_reward_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if not _reward_pending() or game.stats.dead:
        return false
    if not RewardPedestal.in_view(reward_pedestal, origin, direction, reach, target):
        return false
    var verified := RewardSite.resolve(_cathedral, world.get_block, world.is_simulation_active)
    if not verified.has("cell") or verified.cell != _reward_site.cell:
        _refresh_reward()
        game.hud.add_message("O apoio do selo mudou. Procure o pedestal na Catedral.")
        return true
    if not Reward.claim(game.meta, current_region, game.inventory):
        game.hud.add_message("Mochila cheia. O selo continua no pedestal.")
        return true
    _clear_reward()
    game.hud.add_message("Selo do Prisma recebido.")
    _queue_progress_save()
    return true


func _remove_reward_pedestal() -> void:
    if is_instance_valid(reward_pedestal):
        reward_pedestal.hide()
        reward_pedestal.queue_free()
    reward_pedestal = null


func _clear_reward() -> void:
    _remove_reward_pedestal()
    _reward_site = {}


func _queue_progress_save() -> void:
    # O golpe ainda termina desgaste, exaustão e estatísticas no mesmo tick.
    if not _victory_save_queued:
        _victory_save_queued = true
        _save_victory.call_deferred()


func _save_victory() -> void:
    _victory_save_queued = false
    if not is_instance_valid(game) or not game.is_inside_tree() or game.is_queued_for_deletion():
        return
    if not game.save_game():
        game.hud.add_message("Não foi possível gravar o progresso da Catedral. Tente salvar novamente.")
