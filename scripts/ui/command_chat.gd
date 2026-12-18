extends PanelContainer
## Chat local para mensagens e comandos do mundo atual.

signal closed

const UI = preload("res://scripts/ui/ui_theme.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const HISTORY_LIMIT := 32

var game: Node
var input: LineEdit
var _log: RichTextLabel
var _entries: Array[String] = []
var _history: Array[String] = []
var _history_index: int = 0


func setup(game_world: Node) -> void:
    game = game_world
    theme = UI.get_theme()
    var panel: StyleBoxFlat = UI.box(Color(0.06, 0.10, 0.12, 0.97), Color("#65776d"), 1, 12)
    panel.set_corner_radius_all(8)
    add_theme_stylebox_override("panel", panel)
    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation", 7)
    add_child(content)
    _log = RichTextLabel.new()
    _log.scroll_following = true
    _log.custom_minimum_size.y = 152.0
    _log.add_theme_font_size_override("normal_font_size", 15)
    content.add_child(_log)
    input = LineEdit.new()
    input.placeholder_text = "Mensagem ou /ajuda"
    input.max_length = 180
    input.text_submitted.connect(_submit)
    content.add_child(input)
    visible = false
    _record("Use /ajuda para listar os comandos.")


func open(initial: String = "") -> void:
    show()
    input.text = initial
    _history_index = _history.size()
    input.grab_focus()
    input.caret_column = input.text.length()


func close() -> void:
    input.release_focus()
    hide()
    closed.emit()


func handle_key(event: InputEvent) -> bool:
    if event.is_action_pressed("pause"):
        close()
        return true
    var key := event as InputEventKey
    if key == null or not key.pressed or key.echo or _history.is_empty():
        return false
    var physical: Key = key.physical_keycode if key.physical_keycode != 0 else key.keycode
    if physical == KEY_UP:
        _history_index = maxi(0, _history_index - 1)
    elif physical == KEY_DOWN:
        _history_index = mini(_history.size(), _history_index + 1)
    else:
        return false
    input.text = _history[_history_index] if _history_index < _history.size() else ""
    input.caret_column = input.text.length()
    return true


func _submit(raw: String) -> void:
    var text: String = raw.strip_edges()
    input.clear()
    close()
    if text.is_empty():
        return
    _append_bounded(_history, text)
    _history_index = _history.size()
    if text.begins_with("/"):
        _record(text)
        var result: String = _command(text.substr(1))
        _record(result)
        game.hud.add_message(result)
    else:
        _record("Você: " + text)


func _append_bounded(entries: Array[String], text: String) -> void:
    entries.append(text)
    if entries.size() > HISTORY_LIMIT:
        entries.pop_front()


func _record(text: String) -> void:
    _append_bounded(_entries, text)
    _log.text = "\n".join(_entries)


func _command(text: String) -> String:
    if game.hunger_games and not game.spectator:
        return "Comandos liberados depois da morte no Hunger Games."
    var args: PackedStringArray = text.strip_edges().split(" ", false)
    if args.is_empty():
        return "Use /ajuda para listar os comandos."
    if game.solo_spectator and args[0].to_lower() not in ["ajuda", "help", "pos", "vila", "tp", "salvar", "save"]:
        return tr("Espectador") + ": /pos · /vila · /tp · /salvar"
    match args[0].to_lower():
        "ajuda", "help":
            if game.solo_spectator:
                return "/pos · /vila · /tp <x> <y> <z> · /salvar"
            return "/pos   /vila   /hora <dia|noite|0–23>   /clima <limpo|leve|forte|tempestade|neve>\n/modo <criativo|sobrevivencia>   /dificuldade <nome>   /dar <id> [quantidade]   /tp <x> <y> <z>   /raio [x z]   /salvar"
        "vila":
            var village: Dictionary = preload("res://scripts/voxel/villages.gd").plan(game.world.generator, Vector2i.ZERO)
            if village.is_empty():
                return "Este mundo não tem vila inicial. Experimente um mundo novo."
            var plaza: Vector3i = village.center
            return "Praça da vila inicial · X %d, Y %d, Z %d · %d moradores" % [plaza.x, plaza.y, plaza.z, village.population]
        "pos":
            var p: Vector3 = game.player.global_position
            return "Posição %.1f, %.1f, %.1f · chunk %d, %d" % [p.x, p.y, p.z, floori(p.x) >> 4, floori(p.z) >> 4]
        "hora", "time":
            if args.size() == 2:
                return _set_time(args[1].to_lower())
            return "Uso: /hora <dia|noite|0–23>"
        "clima", "weather":
            if args.size() == 2 and game.weather.set_from_command(args[1].to_lower()):
                return "Clima ajustado para " + args[1].to_lower() + "."
            return "Uso: /clima <limpo|leve|forte|tempestade|neve>"
        "raio", "lightning":
            var p: Vector3 = game.player.global_position
            var x: int = floori(p.x)
            var z: int = floori(p.z)
            if args.size() == 3 and args[1].is_valid_int() and args[2].is_valid_int():
                x = int(args[1])
                z = int(args[2])
            elif args.size() != 1:
                return "Uso: /raio [x z]"
            if game.world.column_top(x,z) < 1:
                return "Coluna fora da área carregada."
            var guardian: bool = game.weather.strike_column(x,z)
            return "O raio despertou um guardião de neve." if guardian else "Raio lançado."
        "dificuldade":
            if args.size()==2:
                var name_key: String = args[1].to_lower().replace("í","i").replace("á","a")
                var level := ["pacifico","facil","normal","complicado","dificil"].find(name_key)
                if level>=0:
                    game.set_difficulty(level)
                    return "Dificuldade agora em " + Ids.DIFFICULTY_NAMES[level]
            return "Use /dificuldade pacifico, facil, normal, complicado ou dificil."
        "modo", "gamemode":
            if game.hunger_games:
                return "O modo Hunger Games mantém a condição de espectador."
            if args.size() == 2 and args[1].to_lower() in ["criativo", "sobrevivencia", "sobrevivência"]:
                game.set_command_mode(args[1].to_lower() == "criativo")
                return "Modo " + args[1].to_lower() + " ativado."
            return "Uso: /modo <criativo|sobrevivencia>"
        "dar", "give":
            return _give(args)
        "tp":
            return _teleport(args)
        "salvar", "save":
            game.save_game()
            return "Salvamento solicitado."
    return "Comando desconhecido. Use /ajuda."


func _set_time(value: String) -> String:
    if value == "dia":
        value = "12"
    elif value == "noite":
        value = "0"
    if not value.is_valid_int() or int(value) < 0 or int(value) > 23:
        return "Uso: /hora <dia|noite|0–23>"
    game.sky.time_of_day = float(int(value)) / 24.0
    return "Hora ajustada para %02d:00." % int(value)


func _give(args: PackedStringArray) -> String:
    if args.size() < 2 or args.size() > 3 or not args[1].is_valid_int():
        return "Uso: /dar <id numérico> [quantidade de 1 a 64]"
    if args.size() == 3 and not args[2].is_valid_int():
        return "A quantidade deve ser um número inteiro."
    var id: int = int(args[1])
    var count: int = int(args[2]) if args.size() == 3 else 1
    if not ItemDB.is_valid(id) or count < 1 or count > 64:
        return "ID inválido ou quantidade fora de 1 a 64."
    var remaining: int = game.inventory.add_item(id, count)
    return "%d de %d adicionado(s): %s." % [count - remaining, count, ItemDB.item_name(id)]


func _teleport(args: PackedStringArray) -> String:
    if args.size() != 4 or not args[1].is_valid_float() or not args[2].is_valid_float() or not args[3].is_valid_float():
        return "Uso: /tp <x> <y> <z>"
    var p := Vector3(float(args[1]), float(args[2]), float(args[3]))
    if not p.is_finite() or absf(p.x) > 1000000.0 or absf(p.z) > 1000000.0 or p.y < 1.0 or p.y > 255.0:
        return "Coordenadas fora do limite de teleporte."
    if game.world.get_block(floori(p.x), 1, floori(p.z)) < 0 or game.player.body.overlaps(game.world, p):
        return "Destino bloqueado ou fora da área carregada."
    game.player.teleport(p)
    return "Teleportado para %.1f, %.1f, %.1f." % [p.x, p.y, p.z]
