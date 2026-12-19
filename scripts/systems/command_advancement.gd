extends RefCounted
## Solo milestones are separate from boss victories, quests, XP and rewards.
const SAVE_KEY := "command_advancements_v1"
const USAGE := "/advancement <grant|revoke> @s <only <cuboterra:id>|everything>"
const NAMES := {
    "cuboterra:first_pickup": "Primeira coleta",
    "cuboterra:first_craft": "Primeira fabricação",
    "cuboterra:first_build": "Primeira construção",
}
const EVENTS := {
    "Itens recolhidos": "cuboterra:first_pickup",
    "Itens fabricados": "cuboterra:first_craft",
    "Blocos colocados": "cuboterra:first_build",
}


static func apply(game: Node, args: PackedStringArray) -> String:
    if not available(game):
        return _tr("Comando indisponível. Use /help.")
    if args.size() not in [4, 5] or args[1] not in ["grant", "revoke"] or args[2] != "@s":
        return _usage()
    var ids: Array = []
    if args[3] == "everything" and args.size() == 4:
        ids = NAMES.keys()
    elif args[3] == "only" and args.size() == 5:
        if not NAMES.has(args[4]):
            return _tr("Avanço desconhecido: %s.") % args[4]
        ids = [args[4]]
    else:
        return _usage()
    var data := read(game.meta)
    var revised := 0
    for id: String in ids:
        if args[1] == "grant" and not data.has(id):
            data[id] = true
            revised += 1
        elif args[1] == "revoke" and data.erase(id):
            revised += 1
    if revised > 0:
        _store(game, data)
    if args[1] == "grant":
        return _tr("Avanços concedidos: %d.") % revised
    return _tr("Avanços revogados: %d.") % revised


static func available(game: Node) -> bool:
    return game.started and not game._leaving and not game._lan_mode and not game.hunger_games and not game.spectator and not game.stats.dead


static func on_event(game: Node, key: String, count: int) -> void:
    if count <= 0 or game.creative or not EVENTS.has(key) or not available(game):
        return
    var id: String = EVENTS[key]
    var data := read(game.meta)
    if data.has(id):
        return
    data[id] = true
    _store(game, data)
    game.hud.add_message(_tr("Avanço realizado: %s.") % _tr(NAMES[id]))


static func read(meta: Dictionary) -> Dictionary:
    var value: Variant = meta.get(SAVE_KEY)
    var safe := {}
    if value is Dictionary:
        for id: String in NAMES:
            if value.get(id) is bool and value[id]:
                safe[id] = true
    return safe


static func _store(game: Node, value: Dictionary) -> void:
    if value.is_empty():
        game.meta.erase(SAVE_KEY)
    else:
        game.meta[SAVE_KEY] = value


static func _usage() -> String:
    return _tr("Uso: %s") % USAGE


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
