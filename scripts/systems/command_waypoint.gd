extends Control
## Opt-in solo locator for one loaded horse/pony. No forced chunk loading,
## entity metadata changes, multiplayer broadcast or background scans.

const UI = preload("res://scripts/ui/ui_theme.gd")
const NODE_NAME := "CommandWaypoint"
const STYLE := "cuboterra:locator"
const MAX_RANGE := 48.0
const USAGE := "/waypoint list · /waypoint modify @n[type=horse] <style set cuboterra:locator|style reset|color <name|hex RRGGBB|reset>>"
const DEFAULT_COLOR := Color("#ffd285")
const COLORS := {
    "black": "161616", "dark_blue": "0000aa", "dark_green": "00aa00", "dark_aqua": "00aaaa",
    "dark_red": "aa0000", "dark_purple": "aa00aa", "gold": "ffaa00", "gray": "aaaaaa",
    "dark_gray": "555555", "blue": "5555ff", "green": "55ff55", "aqua": "55ffff",
    "red": "ff5555", "light_purple": "ff55ff", "yellow": "ffff55", "white": "ffffff",
}


class TransformWatch:
    extends Node3D
    signal changed

    func _ready() -> void:
        set_notify_transform(true)

    func _notification(what: int) -> void:
        if what == NOTIFICATION_TRANSFORM_CHANGED:
            changed.emit()



class ArrowMarker:
    extends Control
    var tint := Color.WHITE
    var faces_back := false

    func _draw() -> void:
        var edge := Color("#f2f3ef") if tint.get_luminance() < .21 else Color("#1b2727")
        var point_y := 16.0 if faces_back else 3.0
        var base_y := 4.0 if faces_back else 15.0
        var points := PackedVector2Array([Vector2(11.0, point_y), Vector2(19.0, base_y), Vector2(3.0, base_y)])
        draw_colored_polygon(points, tint)
        points.append(points[0])
        draw_polyline(points, edge, 1.4, true)

var _game: Node
var _target: Node3D
var _horse_watch: TransformWatch
var _camera_watch: TransformWatch
var _arrow: ArrowMarker
var _caption: Label
var _color := DEFAULT_COLOR
var _last_witness := Vector3i(-999, -999, -999)
var _generation := 0
var _pending_drop := false


static func _allowed(game: Node) -> bool:
    return (is_instance_valid(game) and game.started and not game._leaving and not game._lan_mode
        and not game.hunger_games and not game.solo_spectator and not game.player.spectator and not game.stats.dead)


static func apply(game: Node, args: PackedStringArray) -> String:
    if not _allowed(game):
        return _tr("Comando indisponível. Use /help.")
    var locator = game.hud.get_node_or_null(NODE_NAME)
    if is_instance_valid(locator) and locator.is_queued_for_deletion():
        locator = null
    if args.size() == 2 and args[1] == "list":
        return _tr("Nenhum cavalo está sendo seguido.") if locator == null else locator.describe()
    if args.size() not in [5, 6] or args[1] != "modify" or args[2] not in [
            "@n[type=horse]", "@n[type=minecraft:horse]", "@n[type=cuboterra:horse]"]:
        return _tr("Uso: %s") % USAGE

    var next_color := DEFAULT_COLOR
    if args[3] == "style":
        if not (args.size() == 5 and args[4] == "reset"
                or args.size() == 6 and args[4] == "set" and args[5] == STYLE):
            return _tr("O estilo disponível é cuboterra:locator.")
    elif args[3] == "color":
        if args.size() == 6 and args[4] == "hex":
            var raw := args[5].trim_prefix("#").to_lower()
            if raw.length() != 6 or not _is_hex(raw):
                return _tr("Use uma cor nomeada ou hex RRGGBB.")
            next_color = Color.html(raw)
        elif args.size() == 5 and COLORS.has(args[4]):
            next_color = Color.html(COLORS[args[4]])
        elif args.size() != 5 or args[4] != "reset":
            return _tr("Use uma cor nomeada ou hex RRGGBB.")
    else:
        return _tr("Uso: %s") % USAGE

    var horse := _nearest_horse(game)
    if horse == null:
        return _tr("Nenhum cavalo carregado a até 48 blocos.")
    if args[3] == "style" and args[4] == "set":
        if locator == null:
            var old: Node = game.hud.get_node_or_null(NODE_NAME)
            if is_instance_valid(old):
                old.name = NODE_NAME + "Discarded"
            locator = load("res://scripts/systems/command_waypoint.gd").new()
            locator.name = NODE_NAME
            game.hud.add_child(locator)
        locator._watch(game, horse)
        return locator.describe()
    if locator == null or locator._target != horse:
        return _tr("Ative o localizador desse cavalo com style set cuboterra:locator.")
    if args[3] == "style":
        locator._drop()
        return _tr("Localizador do cavalo removido.")
    locator._set_color(next_color)
    return _tr("Cor do localizador atualizada.")


static func clear(game: Node) -> void:
    var locator: Node = game.hud.get_node_or_null(NODE_NAME)
    if is_instance_valid(locator):
        locator._drop()


static func _nearest_horse(game: Node) -> Node3D:
    # Selection only on a command; subsequent updates follow this exact
    # entity, not a search for a different or unloaded horse.
    var origin: Vector3 = game.player.global_position
    var closest := MAX_RANGE * MAX_RANGE
    var answer: Node3D
    for actor in game.mobs.animals:
        if (not is_instance_valid(actor) or actor.is_queued_for_deletion()
                or actor.kind not in [actor.Kind.HORSE, actor.Kind.PONY] or actor.hp <= 0.0):
            continue
        var at: Vector3 = actor.global_position
        var d2 := at.distance_squared_to(origin)
        if not is_finite(d2) or d2 > closest or (answer != null and is_equal_approx(d2, closest)):
            continue
        if not game.world.is_simulation_active(floori(at.x), floori(at.z)):
            continue
        answer = actor
        closest = d2
    return answer


static func _is_hex(raw: String) -> bool:
    for digit in raw:
        if digit not in "0123456789abcdef":
            return false
    return true


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))


func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    UI.place(self, .5, 0.0, -125.0, 63.0, 125.0, 108.0)
    var panel := PanelContainer.new()
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    panel.add_theme_stylebox_override("panel", UI.box(Color(0.07, 0.11, 0.12, .91), Color("#667a70"), 1, 3))
    add_child(panel)
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var padding := Control.new()
    padding.mouse_filter = Control.MOUSE_FILTER_IGNORE
    panel.add_child(padding)
    _caption = UI.label("", 14, UI.TEXT)
    _caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
    padding.add_child(_caption)
    UI.place(_caption, .5, 0.0, -119.0, 19.0, 119.0, 39.0)
    _arrow = ArrowMarker.new()
    _arrow.tint = DEFAULT_COLOR
    _arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    padding.add_child(_arrow)
    UI.place(_arrow, .5, 0.0, -11.0, -2.0, 11.0, 18.0)
    hide()


func _watch(game: Node, horse: Node3D) -> void:
    if _target == horse:
        _refresh()
        return
    _disconnect()
    _generation += 1
    _pending_drop = false
    _game = game
    _target = horse
    _target.tree_exiting.connect(_drop)
    _target.died.connect(_target_died)
    _game.stats.died.connect(_drop)
    _game.world.simulation_deactivated.connect(_check_chunk)
    _horse_watch = TransformWatch.new()
    _horse_watch.changed.connect(_refresh)
    _target.add_child(_horse_watch)
    _camera_watch = TransformWatch.new()
    _camera_watch.changed.connect(_refresh)
    _game.player.camera.add_child(_camera_watch)
    _last_witness = Vector3i(-999, -999, -999)
    _set_color(DEFAULT_COLOR)
    show()
    _refresh()


func _set_color(value: Color) -> void:
    _color = value
    _arrow.tint = _color
    _arrow.queue_redraw()


func _check_chunk(_key: Vector2i) -> void:
    _refresh()


func _watching() -> bool:
    return _allowed(_game) and is_instance_valid(_target) and not _target.is_queued_for_deletion() and _target.hp > 0.0


func describe() -> String:
    if not _watching():
        return _tr("Nenhum cavalo está sendo seguido.")
    var distance: float = _game.player.global_position.distance_to(_target.global_position)
    var name_key := "Pônei" if _target.kind == _target.Kind.PONY or _target.dwarf else "Cavalo"
    return _tr("%s · %d blocos") % [_tr(name_key), roundi(distance)]


func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_caption):
        _last_witness = Vector3i(-999, -999, -999)
        _refresh()


func _refresh() -> void:
    if _target == null or is_queued_for_deletion():
        return
    if not _watching():
        _schedule_drop()
        return
    var at: Vector3 = _target.global_position
    var delta: Vector3 = at - _game.player.global_position
    if (not delta.is_finite() or delta.length_squared() > MAX_RANGE * MAX_RANGE
            or not _game.world.is_simulation_active(floori(at.x), floori(at.z))):
        _schedule_drop()
        return
    var basis: Basis = _game.player.camera.global_basis
    var right := Vector2(basis.x.x, basis.x.z).normalized()
    var forward := Vector2(right.y, -right.x)
    var flat := Vector2(delta.x, delta.z)
    var bearing := atan2(flat.dot(right), flat.dot(forward)) if flat.length_squared() > .04 else 0.0
    var pixels := roundi(clampf(bearing / (PI * .67), -1.0, 1.0) * 100.0)
    var distance := roundi(delta.length())
    var behind := absf(bearing) > PI * .84
    var witness := Vector3i(pixels, distance, int(behind))
    if witness == _last_witness:
        return
    _last_witness = witness
    _arrow.offset_left = pixels - 11.0
    _arrow.offset_right = pixels + 11.0
    if _arrow.faces_back != behind:
        _arrow.faces_back = behind
        _arrow.queue_redraw()
    _caption.text = describe()


func _schedule_drop() -> void:
    if not _pending_drop:
        _pending_drop = true
        _drop_current.call_deferred(_generation)


func _drop_current(generation: int) -> void:
    if generation == _generation:
        _drop()


func _target_died(_horse: Node3D) -> void:
    _drop()


func _drop() -> void:
    if is_queued_for_deletion():
        return
    hide()
    _disconnect()
    queue_free()


func _disconnect() -> void:
    if is_instance_valid(_target):
        if _target.tree_exiting.is_connected(_drop):
            _target.tree_exiting.disconnect(_drop)
        if _target.died.is_connected(_target_died):
            _target.died.disconnect(_target_died)
    if is_instance_valid(_game) and is_instance_valid(_game.stats) and _game.stats.died.is_connected(_drop):
        _game.stats.died.disconnect(_drop)
    if is_instance_valid(_game) and is_instance_valid(_game.world) and _game.world.simulation_deactivated.is_connected(_check_chunk):
        _game.world.simulation_deactivated.disconnect(_check_chunk)
    for watch in [_horse_watch, _camera_watch]:
        if is_instance_valid(watch):
            watch.set_notify_transform(false)
            watch.queue_free()
    _horse_watch = null
    _camera_watch = null
    _target = null
    _game = null


func _exit_tree() -> void:
    _disconnect()
