extends RefCounted
## Local camera view only. Selection is an explicit one-shot query.
const USAGE := "/spectate [@e[type=horse|rabbit|deer|zombie|skeleton,limit=1,sort=nearest]]"
const REACH := 8.0
const ANIMAL_TYPES := ["horse", "rabbit", "deer"]


static func apply(game: Node, args: PackedStringArray) -> String:
    if not game.command_spectator or game._lan_mode or game.hunger_games or game._leaving or not game.started:
        return _text("Entre no modo espectador com /gamemode spectator para observar uma criatura.")
    if args.size() == 1:
        return _text("Câmera livre restaurada.") if game.player.stop_command_spectating() else _text("A câmera já está livre.")
    if args.size() != 2:
        return _text("Uso: %s") % USAGE
    var kind := _type_filter(args[1])
    if kind.is_empty():
        return _text("Uso: %s") % USAGE
    var target := _nearest(game, kind)
    if not is_instance_valid(target):
        return _text("Nenhuma criatura visível desse tipo a até oito blocos.")
    game.player.start_command_spectating(target)
    return _text("Câmera seguindo a criatura. Use /spectate para voltar à câmera livre.")


static func _type_filter(selector: String) -> String:
    if not selector.begins_with("@e[") or not selector.ends_with("]"):
        return ""
    var filters := selector.substr(3, selector.length() - 4).split(",")
    if filters.size() != 3 or "limit=1" not in filters or "sort=nearest" not in filters:
        return ""
    for filter in filters:
        if not filter.begins_with("type="):
            continue
        var kind := filter.substr(5)
        if kind.begins_with("minecraft:") or kind.begins_with("cuboterra:"):
            kind = kind.get_slice(":", 1) if kind.count(":") == 1 else ""
        return kind if kind in ["horse", "rabbit", "deer", "zombie", "skeleton"] else ""
    return ""


static func _nearest(game: Node, kind: String) -> Node3D:
    var best := REACH
    var selected: Node3D
    var origin: Vector3 = game.player.eye_position()
    var candidates: Array = game.mobs.animals if kind in ANIMAL_TYPES else game.mobs.mobs
    for actor in candidates:
        if not is_instance_valid(actor) or not actor.is_visible_in_tree() or actor.is_queued_for_deletion() or actor.hp <= 0:
            continue
        if kind in ANIMAL_TYPES:
            var kinds: Array = [actor.Kind.HORSE, actor.Kind.PONY] if kind == "horse" else ([actor.Kind.RABBIT] if kind == "rabbit" else [actor.Kind.DEER])
            if actor.kind not in kinds:
                continue
        elif actor.skeleton != (kind == "skeleton"):
            continue
        var at: Vector3 = actor.global_position
        if not game.world.is_simulation_active(floori(at.x), floori(at.z)):
            continue
        var delta: Vector3 = at + Vector3.UP * float(actor.body.height) * .66 - origin
        var distance := delta.length()
        if not is_finite(distance) or distance > best or (selected != null and distance == best):
            continue
        if distance > .001 and not game.world.raycast(origin, delta.normalized(), distance, true).is_empty():
            continue
        selected = actor
        best = distance
    return selected


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
