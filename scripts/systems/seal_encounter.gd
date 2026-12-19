@abstract
extends Node3D
## Ciclo dos duelos de Ardelume, Barão, Ferrúm e Vitral. Cada sala decide
## como resolver o piso, apresentar o ataque e entregar o próprio selo.

const RewardPedestal = preload("res://scripts/entities/boss_reward_pedestal.gd")

var _room := {}
var _queued_save := false
var game: Node3D
var world: Node3D
var pedestal: Node3D
var reward_pedestal: Node3D
var _reward_site := {}
var boss: Node3D
var creative_practice := false
var warning: Node3D
var current_region := Vector2i.ZERO
var arena := {}
var duel_bounds := AABB()
var _interior := false
var _awake := false


@abstract func _reward_pending() -> bool
@abstract func _resolve_reward_site() -> Dictionary
@abstract func _build_reward(cell: Vector3i) -> Node3D
@abstract func _is_defeated() -> bool
@abstract func _resolve_arena() -> Dictionary
@abstract func _make_pedestal() -> void
@abstract func _terrain_changed(cell: Vector3i) -> void
@abstract func _on_save_failed() -> void


func _room_center() -> Vector3i:
    return _room.center


func _on_enter(region: Vector2i, plan: Dictionary) -> void:
    current_region = region
    _room = plan
    _interior = true
    if _reward_pending():
        _refresh_reward()
    else:
        _refresh()


func _on_leave() -> void:
    _interior = false
    _room = {}
    _clear_reward()
    _clear_arena()


func _on_chunk(key: Vector2i) -> void:
    if not _interior:
        return
    var center: Vector3i = _room_center()
    var origin := Vector2i(center.x >> 4, center.z >> 4)
    if absi(key.x - origin.x) > 1 or absi(key.y - origin.y) > 1:
        return
    if _reward_pending():
        if not is_instance_valid(reward_pedestal):
            _refresh_reward()
    elif arena.is_empty():
        _refresh()


func _on_block(cell: Vector3i, _old_id: int, _new_id: int) -> void:
    if not _interior:
        return
    if _reward_pending():
        var watch: AABB = _reward_site.get("watch", AABB())
        if watch.has_point(Vector3(cell) + Vector3.ONE * 0.5):
            _refresh_reward()
        return
    _terrain_changed(cell)


func _refresh(candidate: Dictionary = {}, resolved: bool = false) -> void:
    if not _interior or _is_defeated():
        return
    if not resolved:
        candidate = _resolve_arena()
    if candidate == arena:
        return
    _clear_arena()
    if candidate.is_empty():
        return
    arena = candidate
    duel_bounds = candidate.bounds
    _make_pedestal()


func _on_chunk_off(key: Vector2i) -> void:
    # A recompensa e a área de combate podem ocupar chunks diferentes.
    if is_instance_valid(reward_pedestal):
        for kind: String in ["cell", "approach"]:
            var at: Vector3i = _reward_site[kind]
            if key == Vector2i(at.x >> 4, at.z >> 4):
                _remove_reward_pedestal()
                break
    if not arena.is_empty() and _arena_touches_chunk(key):
        _clear_arena()


func _arena_touches_chunk(key: Vector2i) -> bool:
    var check: AABB = arena.get("watch", duel_bounds)
    return _chunk_in_range(key, check.position, check.end - Vector3.ONE * 0.01)


static func _chunk_in_range(key: Vector2i, first: Vector3, last: Vector3) -> bool:
    return (key.x >= (floori(first.x) >> 4) and key.x <= (floori(last.x) >> 4)
        and key.y >= (floori(first.z) >> 4) and key.y <= (floori(last.z) >> 4))


func _remove_pedestal() -> void:
    RewardPedestal.dismiss(pedestal)
    pedestal = null


func _remove_reward_pedestal() -> void:
    RewardPedestal.dismiss(reward_pedestal)
    reward_pedestal = null


func _clear_reward() -> void:
    _remove_reward_pedestal()
    _reward_site = {}


func _clear_arena() -> void:
    arena = {}
    duel_bounds = AABB()
    _remove_pedestal()
    _remove_boss()


func _reset_pattern(cue: Node3D) -> void:
    cue.clear()


func _remove_pattern() -> void:
    # Soltar a referência antes de cancelar a animação. Sinais síncronos
    # podem retirar este aviso ou iniciar um novo duelo durante a limpeza.
    var cue := warning
    warning = null
    if is_instance_valid(cue):
        _reset_pattern(cue)
        if is_instance_valid(cue):
            cue.queue_free()


func _remove_boss() -> void:
    var actor := boss
    boss = null
    _awake = false
    if is_instance_valid(actor) and game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    _remove_pattern()
    if is_instance_valid(actor):
        actor.hide()
        actor.queue_free()
        actor.set_active(false)


func _on_fall_finished(actor: Node3D) -> void:
    if boss == actor and actor.hp <= 0.0:
        _remove_boss()


func _on_player_died() -> void:
    if is_instance_valid(boss) and boss.hp > 0.0:
        _clear_arena()
        _refresh()


## O sinal de derrota pode chegar depois da troca de sala ou de chefe.
func _finish_victory(actor: Node3D, original_region: Vector2i, message: String) -> void:
    if game.mobs.encounter_actor == actor:
        game.mobs.encounter_actor = null
    if boss == actor:
        _awake = false
        _remove_pattern()
    if _interior and current_region == original_region:
        _remove_pedestal()
        _refresh_reward()
    game.count_event("Chefes derrotados")
    game.hud.add_message(message)
    _queue_progress_save()


func _refresh_reward() -> void:
    if not _reward_pending():
        _clear_reward()
        return
    var choice := _resolve_reward_site()
    if choice == _reward_site and is_instance_valid(reward_pedestal):
        return
    _remove_reward_pedestal()
    _reward_site = choice
    if not choice.has("cell"):
        return
    reward_pedestal = _build_reward(choice.cell)
    add_child(reward_pedestal)


func _try_claim(origin: Vector3, direction: Vector3, reach: float, target: Dictionary,
        claim: Callable, moved: String, received: String) -> bool:
    if not _reward_pending() or game.stats.dead:
        return false
    if not RewardPedestal.in_view(reward_pedestal, origin, direction, reach, target):
        return false
    var verified := _resolve_reward_site()
    if not verified.has("cell") or verified.cell != _reward_site.cell:
        _refresh_reward()
        game.hud.add_message(moved)
        return true
    if not claim.call(game.meta, current_region, game.inventory):
        game.hud.add_message("Mochila cheia. O selo continua no pedestal.")
        return true
    _clear_reward()
    game.hud.add_message(received)
    _queue_progress_save()
    return true


func _queue_progress_save() -> void:
    # O golpe ainda termina o desgaste e as estatísticas neste tick.
    if not _queued_save:
        _queued_save = true
        _save_victory.call_deferred()


func _save_victory() -> void:
    _queued_save = false
    if not is_instance_valid(game) or not game.is_inside_tree() or game.is_queued_for_deletion():
        return
    if not game.save_game():
        _on_save_failed()
