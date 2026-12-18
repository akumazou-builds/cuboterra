extends Node3D
## Desafio opcional das Grutas das Raízes, sem alterações na geometria salva.
const Arena = preload("res://scripts/voxel/dona_brota_arena.gd")
const Boss = preload("res://scripts/entities/dona_brota.gd")
const Model = preload("res://scripts/entities/dona_brota_visual.gd")
const Progress = preload("res://scripts/core/dona_brota_progress.gd")
const Reward = preload("res://scripts/core/dona_brota_reward.gd")
const RewardSite = preload("res://scripts/voxel/dona_brota_reward_site.gd")
const Ids = preload("res://scripts/core/ids.gd")
const RewardPedestal = preload("res://scripts/entities/boss_reward_pedestal.gd")

var game: Node3D
var world: Node3D
var boss: Node3D
var creative_practice := false
var marker: Node3D
var reward_pedestal: Node3D
var _reward_site := {}
var _progress_save_queued := false
var warning: MeshInstance3D
var eruption: MeshInstance3D
var _eruption_tween: Tween
var arena := {}
var _grotto_plan := {}
var _region := Vector2i.ZERO
var _boss_awake := false


func setup(owner_game: Node3D) -> void:
    game = owner_game
    world = game.world
    game.root_grotto.interior_entered.connect(_on_enter)
    game.root_grotto.interior_exited.connect(_on_leave)
    world.simulation_activated.connect(_on_chunk)
    world.simulation_deactivated.connect(_on_reward_chunk_off)
    world.block_changed.connect(_on_block_changed)
    game.stats.died.connect(_on_player_died)
    game.player.moved_cell.connect(_update_duel_activity)
    game.player.teleported.connect(_update_duel_activity)


func _on_enter(region: Vector2i, plan: Dictionary) -> void:
    _region = region
    _grotto_plan = plan
    if _reward_pending():
        _refresh_reward()
    else:
        _prepare()


func _on_leave() -> void:
    _grotto_plan = {}
    arena = {}
    _remove_marker()
    _clear_reward()
    _drop_boss()


func _on_chunk(chunk: Vector2i) -> void:
    if _grotto_plan.is_empty():
        return
    var center: Vector3i = _grotto_plan.center
    var key := Vector2i(center.x >> 4, center.z >> 4)
    if absi(key.x - chunk.x) > 1 or absi(key.y - chunk.y) > 1:
        return
    if _reward_pending():
        if not is_instance_valid(reward_pedestal):
            _refresh_reward()
    elif arena.is_empty() and not is_instance_valid(boss):
        _prepare()


func _on_reward_chunk_off(chunk: Vector2i) -> void:
    if not is_instance_valid(reward_pedestal):
        return
    for kind: String in ["cell", "approach"]:
        var at: Vector3i = _reward_site[kind]
        if chunk == Vector2i(at.x >> 4, at.z >> 4):
            _remove_reward_pedestal()
            return


func _on_block_changed(at: Vector3i, _before: int, _after: int) -> void:
    if _reward_pending():
        var watch: AABB = _reward_site.get("watch", AABB())
        if watch.has_point(Vector3(at) + Vector3.ONE * 0.5):
            _refresh_reward()
        return
    if arena.is_empty():
        return
    if is_instance_valid(boss):
        if boss.hp > 0.0:
            var trunk: Vector3i = arena.boss
            if absi(at.x - trunk.x) <= 1 and absi(at.z - trunk.z) <= 1 and at.y >= trunk.y - 1 and at.y <= trunk.y + 2:
                _drop_boss()
                arena = {}
                _prepare()
                game.hud.add_message("O apoio da guardiã mudou. O desafio foi interrompido.")
        return
    var point: Vector3i = arena.pedestal
    if at.x == point.x and at.z == point.z and at.y in [point.y - 1, point.y, point.y + 1]:
        _prepare()


func _prepare() -> void:
    if _grotto_plan.is_empty() or Progress.is_defeated(game.meta, _region):
        return
    var candidate := Arena.plan(_grotto_plan, world.get_block, world.is_simulation_active)
    if candidate == arena:
        return
    arena = candidate
    _remove_marker()
    if arena.is_empty():
        return
    marker = Node3D.new()
    marker.position = Vector3(arena.pedestal) + Vector3(0.5, 0.0, 0.5)
    var leaf := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(0.58, 0.18, 0.58)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#a09b53")
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    box.material = material
    leaf.mesh = box
    leaf.rotation.y = PI * 0.25
    leaf.position.y = 0.09
    leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    marker.add_child(leaf)
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.text = tr("Dona Brota\nBotão direito para desafiar")
    label.position.y = 0.72
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 36
    label.pixel_size = 0.009
    label.modulate = Color("#dcf3aa")
    marker.add_child(label)
    add_child(marker)


func use_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if is_instance_valid(reward_pedestal):
        return _use_reward_in_view(origin, direction, reach, target)
    if arena.is_empty() or not is_instance_valid(marker) or Progress.is_defeated(game.meta, _region):
        return false
    if is_instance_valid(boss) or is_instance_valid(game.mobs.encounter_actor):
        return false
    var floor_cell: Vector3i = arena.pedestal - Vector3i.UP
    var box := AABB(marker.global_position - Vector3(0.4, 0.0, 0.4), Vector3(0.8, 0.25, 0.8))
    var limit: float = minf(reach, float(target.get("dist", reach)))
    if target.get("pos") != floor_cell and box.intersects_segment(origin, origin + direction * limit) == null:
        return false
    var candidate := Arena.plan(_grotto_plan, world.get_block, world.is_simulation_active)
    if candidate != arena:
        _prepare()
        game.hud.add_message("O espaço do desafio mudou. Procure o novo pedestal.")
        return true
    _summon()
    return true


func _summon() -> void:
    _remove_marker()
    var actor := Boss.new()
    actor.creative_practice = creative_practice
    boss = actor
    actor.position = Vector3(arena.boss) + Vector3(0.5, 0.0, 0.5)
    add_child(actor)
    actor.configure(world, arena.bounds, game.player, Model.new())
    actor.telegraph.connect(_show_warning.bind(actor))
    actor.telegraph_cleared.connect(_hide_warning.bind(actor))
    actor.eruption_at.connect(_show_eruption.bind(actor))
    if not creative_practice:
        actor.defeated.connect(_on_victory.bind(actor, _region))
    var label := Label3D.new()
    label.font = preload("res://scripts/ui/ui_theme.gd").get_theme().default_font
    label.position.y = 2.2
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 40
    label.pixel_size = 0.008
    label.modulate = Color("#dcf3aa")
    label.text = "Dona Brota  %d/%d" % [ceili(actor.hp), Boss.MAX_HP]
    actor.add_child(label)
    actor.damaged.connect(func(_damage: float) -> void:
        if boss == actor and not actor.is_queued_for_deletion():
            label.text = "Dona Brota  %d/%d" % [ceili(actor.hp), Boss.MAX_HP] if actor.hp > 0.0 else tr("Dona Brota derrotada"))
    if not creative_practice:
        game.mobs.encounter_actor = actor
    _boss_awake = true
    _update_duel_activity(game.player.global_position)
    game.hud.add_message("Dona Brota despertou. Saia do círculo antes que as raízes brotem!")


func _update_duel_activity(player_position: Vector3) -> void:
    if not is_instance_valid(boss) or boss.hp <= 0.0:
        return
    var actor := boss
    var bounds: AABB = arena.bounds
    var should_wake := bounds.has_point(player_position)
    if should_wake != _boss_awake:
        _boss_awake = should_wake
        actor.set_active(should_wake)
        if boss == actor and not _boss_awake:
            _suspend_effects(actor)


func _effect_owner(actor: Node3D, phase: StringName) -> bool:
    return (is_instance_valid(actor) and boss == actor and _boss_awake
        and not actor.is_queued_for_deletion() and actor.hp > 0.0 and actor.phase == phase)


func _show_warning(point: Vector3, radius: float, duration: float, actor: Node3D) -> void:
    if not _effect_owner(actor, &"windup"):
        return
    var cue := warning
    if not is_instance_valid(cue) or cue.is_queued_for_deletion():
        cue = Model.RootWarning.new()
        cue.name = "AvisoDaErupcao"
        warning = cue
        add_child(cue)
    # Um sinal síncrono na entrada da árvore pode trocar o dono do efeito.
    if (_effect_owner(actor, &"windup") and warning == cue
            and is_instance_valid(cue) and not cue.is_queued_for_deletion()):
        cue.set_warning(point, radius, duration)


func _hide_warning(actor: Node3D) -> void:
    if boss == actor and is_instance_valid(warning):
        warning.clear()


## A raiz aparece no ponto validado pelo golpe, mesmo quando o jogador esquiva.
## Um lote reutilizado e um tween curto, sem gerenciador por quadro.
func _show_eruption(point: Vector3, radius: float, actor: Node3D) -> void:
    if not _effect_owner(actor, &"eruption"):
        return
    var roots := eruption
    if not is_instance_valid(roots) or roots.is_queued_for_deletion():
        roots = MeshInstance3D.new()
        roots.name = "RaizesDaErupcao"
        roots.mesh = _make_eruption_mesh()
        roots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        roots.hide()
        eruption = roots
        add_child(roots)
    if (not _effect_owner(actor, &"eruption") or eruption != roots
            or not is_instance_valid(roots) or roots.is_queued_for_deletion()):
        return
    _cancel_eruption_tween()
    roots.global_position = point
    roots.scale = Vector3(radius, 0.75, radius)
    var tween := roots.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    _eruption_tween = tween
    tween.tween_property(roots, "scale:y", 1.0, 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
    tween.tween_property(roots, "scale:y", 0.06, 0.27).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
    tween.tween_callback(_finish_eruption.bind(roots))
    # visibility_changed já pode cancelar o tween antes de retornar de show.
    roots.show()


func _finish_eruption(roots: MeshInstance3D) -> void:
    if eruption == roots and is_instance_valid(roots):
        _eruption_tween = null
        roots.hide()


func _make_eruption_mesh() -> ArrayMesh:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    tool.set_material(material)
    for i in 9:
        var theta := TAU * float(i) / 9.0
        var radial := Vector3(cos(theta), 0.0, sin(theta))
        var base := radial * (0.26 if i % 3 == 0 else 0.68)
        var tip := base + radial * 0.10 + Vector3.UP * (0.79 if i % 3 == 0 else 0.53)
        var corners := [base + Vector3(-0.095, 0.0, -0.095), base + Vector3(-0.095, 0.0, 0.095),
            base + Vector3(0.095, 0.0, 0.095), base + Vector3(0.095, 0.0, -0.095)]
        for side in 4:
            tool.set_color(Color("#996045") if side % 2 == 0 else Color("#c69a69"))
            tool.add_vertex(corners[side])
            tool.add_vertex(corners[(side + 1) % 4])
            tool.set_color(Color("#9c9a57"))
            tool.add_vertex(tip)
    return tool.commit()


func _remove_marker() -> void:
    if is_instance_valid(marker):
        marker.hide()
        marker.queue_free()
        marker = null


func _cancel_eruption_tween() -> void:
    if _eruption_tween != null:
        _eruption_tween.kill()
        _eruption_tween = null


func _suspend_effects(actor: Node3D) -> void:
    var roots := eruption
    _cancel_eruption_tween()
    if is_instance_valid(roots):
        roots.hide()
    if boss == actor and not _boss_awake:
        _hide_warning(actor)


func _discard_effects() -> void:
    var cue := warning
    var roots := eruption
    warning = null
    eruption = null
    _cancel_eruption_tween()
    if is_instance_valid(cue):
        cue.clear()
        if is_instance_valid(cue):
            cue.queue_free()
    if is_instance_valid(roots):
        roots.hide()
        if is_instance_valid(roots):
            roots.queue_free()


func _drop_boss() -> void:
    var actor := boss
    boss = null
    _boss_awake = false
    if is_instance_valid(actor) and game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    _discard_effects()
    if is_instance_valid(actor):
        actor.hide()
        actor.queue_free()
        actor.set_active(false)


func _on_player_died() -> void:
    if not is_instance_valid(boss):
        return
    _drop_boss()
    arena = {}
    _prepare()


func _on_victory(actor: Node3D, region: Vector2i) -> void:
    # A vitória pertence à arena original, mesmo se um sinal mover o jogador.
    if not Progress.record_victory(game.meta, region):
        return
    if game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    if boss == actor:
        _boss_awake = false
        _discard_effects()
    if _region == region:
        _remove_marker()
        _refresh_reward()
    game.count_event("Chefes derrotados")
    game.hud.add_message("Dona Brota derrotada. A Gruta voltou ao silêncio.")
    _queue_progress_save()


func _reward_pending() -> bool:
    return not _grotto_plan.is_empty() and not game.creative and Reward.is_pending(game.meta, _region)


func _refresh_reward() -> void:
    if not _reward_pending():
        _clear_reward()
        return
    var choice := RewardSite.resolve(_grotto_plan, world.get_block, world.is_simulation_active)
    if choice == _reward_site and is_instance_valid(reward_pedestal):
        return
    _remove_reward_pedestal()
    _reward_site = choice
    if not choice.has("cell"):
        return
    reward_pedestal = RewardPedestal.build(choice.cell, Ids.BROTA_SEAL, "SeloDaRaizDesperta",
        Color("#544832"), Color("#e4edb9"))
    add_child(reward_pedestal)


func _use_reward_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if not _reward_pending() or game.stats.dead:
        return false
    if not RewardPedestal.in_view(reward_pedestal, origin, direction, reach, target):
        return false
    var verified := RewardSite.resolve(_grotto_plan, world.get_block, world.is_simulation_active)
    if not verified.has("cell") or verified.cell != _reward_site.cell:
        _refresh_reward()
        game.hud.add_message("O apoio do selo mudou. Procure o pedestal na Gruta.")
        return true
    if not Reward.claim(game.meta, _region, game.inventory):
        game.hud.add_message("Mochila cheia. O selo continua no pedestal.")
        return true
    _clear_reward()
    game.hud.add_message("Selo da Raiz Desperta recebido.")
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
    if not _progress_save_queued:
        _progress_save_queued = true
        _save_progress.call_deferred()


func _save_progress() -> void:
    _progress_save_queued = false
    if not is_instance_valid(game) or not game.is_inside_tree() or game.is_queued_for_deletion():
        return
    if not game.save_game():
        game.hud.add_message("Não foi possível gravar o progresso da Gruta. Tente salvar novamente.")
