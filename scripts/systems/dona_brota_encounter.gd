extends Node3D
## Desafio opcional das Grutas das Raízes, sem alterações na geometria salva.
const Arena = preload("res://scripts/voxel/dona_brota_arena.gd")
const Boss = preload("res://scripts/entities/dona_brota.gd")
const Model = preload("res://scripts/entities/dona_brota_visual.gd")
const Progress = preload("res://scripts/core/dona_brota_progress.gd")
const Reward = preload("res://scripts/core/dona_brota_reward.gd")
const RewardSite = preload("res://scripts/voxel/dona_brota_reward_site.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

var game: Node3D
var world: Node3D
var boss: Node3D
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
    label.text = "Dona Brota\nBotão direito para desafiar"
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
    boss = actor
    actor.position = Vector3(arena.boss) + Vector3(0.5, 0.0, 0.5)
    add_child(actor)
    actor.configure(world, arena.bounds, game.player, Model.new())
    actor.telegraph.connect(_show_warning.bind(actor))
    actor.telegraph_cleared.connect(func() -> void:
        if boss == actor:
            _hide_warning())
    actor.eruption_at.connect(_show_eruption.bind(actor))
    actor.defeated.connect(_on_victory.bind(actor, _region))
    var label := Label3D.new()
    label.position.y = 2.2
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 40
    label.pixel_size = 0.008
    label.modulate = Color("#dcf3aa")
    label.text = "Dona Brota  %d/%d" % [ceili(actor.hp), Boss.MAX_HP]
    actor.add_child(label)
    actor.damaged.connect(func(_damage: float) -> void:
        if boss == actor and not actor.is_queued_for_deletion():
            label.text = "Dona Brota  %d/%d" % [ceili(actor.hp), Boss.MAX_HP] if actor.hp > 0.0 else "Dona Brota derrotada")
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
            _stop_effects()


func _show_warning(point: Vector3, radius: float, _duration: float, actor: Node3D) -> void:
    if boss != actor or not _boss_awake:
        return
    if not is_instance_valid(warning):
        warning = MeshInstance3D.new()
        warning.name = "AvisoDaErupcao"
        warning.mesh = _make_warning_mesh()
        warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(warning)
    warning.global_position = point + Vector3.UP * 0.035
    warning.scale = Vector3(radius, 1.0, radius)
    warning.show()


func _hide_warning() -> void:
    if is_instance_valid(warning):
        warning.hide()


func _make_warning_mesh() -> ArrayMesh:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    tool.set_material(material)
    for i in 24:
        var a := Vector3(cos(TAU * float(i) / 24.0), 0.0, sin(TAU * float(i) / 24.0))
        var b := Vector3(cos(TAU * float(i + 1) / 24.0), 0.0, sin(TAU * float(i + 1) / 24.0))
        tool.set_color(Color("#faaf59") if i % 3 != 0 else Color("#fff3c0"))
        for vertex: Vector3 in [a, b, a * 0.83, b, b * 0.83, a * 0.83]:
            tool.add_vertex(vertex)
    return tool.commit()


## A raiz aparece no ponto validado pelo golpe, mesmo quando o jogador esquiva.
## Um lote reutilizado e um tween curto, sem gerenciador por quadro.
func _show_eruption(point: Vector3, radius: float, actor: Node3D) -> void:
    if boss != actor or not _boss_awake:
        return
    if not is_instance_valid(eruption):
        eruption = MeshInstance3D.new()
        eruption.name = "RaizesDaErupcao"
        eruption.mesh = _make_eruption_mesh()
        eruption.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(eruption)
    if _eruption_tween != null:
        _eruption_tween.kill()
    eruption.global_position = point
    eruption.scale = Vector3(radius, 0.75, radius)
    eruption.show()
    _eruption_tween = create_tween()
    _eruption_tween.tween_property(eruption, "scale:y", 1.0, 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
    _eruption_tween.tween_property(eruption, "scale:y", 0.06, 0.27).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
    _eruption_tween.tween_callback(eruption.hide)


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


func _stop_effects() -> void:
    _hide_warning()
    if _eruption_tween != null:
        _eruption_tween.kill()
        _eruption_tween = null
    if is_instance_valid(eruption):
        eruption.hide()


func _drop_boss() -> void:
    var actor := boss
    boss = null
    _boss_awake = false
    _stop_effects()
    if is_instance_valid(warning):
        warning.queue_free()
        warning = null
    if is_instance_valid(eruption):
        eruption.queue_free()
        eruption = null
    if is_instance_valid(actor):
        if game.mobs.encounter_actor == actor:
            game.mobs.encounter_actor = null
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
        _hide_warning()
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
    reward_pedestal = Node3D.new()
    reward_pedestal.name = "SeloDaRaizDesperta"
    reward_pedestal.position = Vector3(choice.cell) + Vector3(0.5, 0.0, 0.5)
    var plinth := MeshInstance3D.new()
    var shape := CylinderMesh.new()
    shape.top_radius = 0.30
    shape.bottom_radius = 0.33
    shape.height = 0.14
    shape.radial_segments = 8
    shape.rings = 0
    var stone := StandardMaterial3D.new()
    stone.albedo_color = Color("#544832")
    stone.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shape.material = stone
    plinth.mesh = shape
    plinth.position.y = 0.07
    plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    reward_pedestal.add_child(plinth)
    var seal := Sprite3D.new()
    seal.position.y = 0.40
    seal.texture = Atlas.icon(Items.icon_tile(Ids.BROTA_SEAL))
    seal.pixel_size = 0.018
    seal.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
    seal.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    seal.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
    seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    reward_pedestal.add_child(seal)
    var label := Label3D.new()
    label.text = "Selo da Raiz Desperta\nBotão direito para coletar"
    label.position.y = 0.91
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.pixel_size = 0.008
    label.font_size = 36
    label.modulate = Color("#e4edb9")
    reward_pedestal.add_child(label)
    add_child(reward_pedestal)


func _use_reward_in_view(origin: Vector3, direction: Vector3, reach: float, target: Dictionary) -> bool:
    if not _reward_pending() or game.stats.dead:
        return false
    var point: Vector3 = reward_pedestal.global_position
    var box := AABB(point - Vector3(0.36, 0.0, 0.36), Vector3(0.72, 0.73, 0.72))
    var limit: float = minf(reach, float(target.get("dist", reach)))
    if limit <= 0.0 or box.intersects_segment(origin, origin + direction * limit) == null:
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
