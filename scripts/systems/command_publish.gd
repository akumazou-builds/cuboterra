extends RefCounted
## Opens the invitation-only LAN setup from an ordinary single-player world.
## No command or bundled function can start a listener on its own.

const USAGE := "/publish [port]"
const DEFAULT_PORT := preload("res://scripts/ui/lan_dialog.gd").DEFAULT_PORT
const MAX_PORT := 65535


static func available(game: Node) -> bool:
    return is_instance_valid(game) and game.has_method("command_publish_available") \
        and bool(game.call("command_publish_available"))


static func apply(game: Node, args: PackedStringArray, depth: int) -> String:
    if depth != 0 or not available(game):
        return _tr("Comando indisponível. Use /help.")
    if args.size() < 1 or args.size() > 2:
        return _tr("Uso: %s") % USAGE
    var port := DEFAULT_PORT
    if args.size() == 2:
        if args[1].is_empty() or args[1].length() > 5:
            return _tr("Uso: %s") % USAGE
        for digit: String in args[1]:
            if not digit in "0123456789":
                return _tr("Uso: %s") % USAGE
        port = args[1].to_int()
        if port < 1 or port > MAX_PORT:
            return _tr("Uso: %s") % USAGE
    if not bool(game.call("command_open_publish", port)):
        return _tr("Comando indisponível. Use /help.")
    return _tr("Configuração de uma sala LAN separada aberta. Seu mundo solo não foi compartilhado.")


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
