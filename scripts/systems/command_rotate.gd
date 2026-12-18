extends RefCounted
## Changes the local camera; never teleports or moves a vehicle.
const USAGE := "/rotate <@s|@p|@a> <yaw pitch|facing x y z>"
const TARGETS := ["@s", "@p", "@a"]
const MAX_VALUE := 1000000.0

static func apply(game: Node, args: PackedStringArray) -> String:
    if game._lan_mode or game.hunger_games or not game.started or game.stats.dead:
        return _tr("Comando indisponível. Use /help.")
    if args.size() < 4 or args[1] not in TARGETS:
        return _tr("Uso: %s") % USAGE
    var player = game.player
    # Riding and seated camera limits are controlled by the original interactions.
    if is_instance_valid(player.mount) or player.seated:
        return _tr("Levante ou desmonte para girar a câmera por comando.")
    var yaw: float
    var pitch: float
    if args[2] == "facing" and args.size() == 6:
        var eye: Vector3 = player.eye_position()
        var target := Vector3(
            _number(args[3], eye.x),
            _number(args[4], eye.y),
            _number(args[5], eye.z))
        if not target.is_finite():
            return _tr("Direção inválida.")
        var delta := target - eye
        if delta.length_squared() < 0.000001:
            return _tr("Direção inválida.")
        var horizontal := Vector2(delta.x, delta.z).length()
        yaw = rad_to_deg(PI - player.rotation.y) if horizontal < 0.000001 else rad_to_deg(atan2(-delta.x, delta.z))
        pitch = rad_to_deg(atan2(-delta.y, horizontal))
    elif args.size() == 4:
        yaw = _number(args[2], rad_to_deg(PI - player.rotation.y))
        pitch = _number(args[3], -rad_to_deg(player.head.rotation.x))
        if not is_finite(yaw) or not is_finite(pitch):
            return _tr("Direção inválida.")
    else:
        return _tr("Uso: %s") % USAGE
    yaw = wrapf(yaw, -180.0, 180.0)
    pitch = clampf(pitch, -90.0, 90.0)
    player.rotation.y = wrapf(PI - deg_to_rad(yaw), -PI, PI)
    player.head.rotation.x = -deg_to_rad(pitch)
    return _tr("Câmera girada: ângulo %.1f, inclinação %.1f.") % [yaw, pitch]


static func _number(raw: String, origin: float) -> float:
    if raw == "~":
        return origin
    var relative := raw.begins_with("~")
    var token := raw.substr(1) if relative else raw
    if token.length() > 24 or not token.is_valid_float():
        return NAN
    var value := float(token) + (origin if relative else 0.0)
    return value if is_finite(value) and absf(value) <= MAX_VALUE else NAN


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
