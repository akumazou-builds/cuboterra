extends PanelContainer
## Chat local para mensagens e comandos do mundo atual.

signal closed

const Coordinates = preload("res://scripts/systems/command_coordinates.gd")
const CommandTest = preload("res://scripts/systems/command_test.gd")
const CommandForceLoad = preload("res://scripts/systems/command_forceload.gd")
const CommandDebug = preload("res://scripts/systems/command_debug.gd")
const CommandJfr = preload("res://scripts/systems/command_jfr.gd")
const CommandPerf = preload("res://scripts/systems/command_perf.gd")
const CommandWaypoint = preload("res://scripts/systems/command_waypoint.gd")
const CommandTeam = preload("res://scripts/systems/command_team.gd")
const CommandPublish = preload("res://scripts/systems/command_publish.gd")
const CommandTick = preload("res://scripts/systems/command_tick.gd")
const CommandParticle = preload("res://scripts/systems/command_particle.gd")
const CommandClone = preload("res://scripts/systems/command_clone.gd")
const CommandRecipe = preload("res://scripts/systems/command_recipe.gd")
const CommandPlace = preload("res://scripts/systems/command_place.gd")
const CommandLoot = preload("res://scripts/systems/command_loot.gd")
const CommandData = preload("res://scripts/systems/command_data.gd")
const CommandFillBiome = preload("res://scripts/systems/command_fill_biome.gd")
const CommandLocateBiome = preload("res://scripts/systems/command_locate_biome.gd")
const CommandSpreadPlayers = preload("res://scripts/systems/command_spread_players.gd")
const CommandDataPack = preload("res://scripts/systems/command_datapack.gd")
const CommandFunctionReturn = preload("res://scripts/systems/command_function_return.gd")
const CommandFetchProfile = preload("res://scripts/systems/command_fetch_profile.gd")
const CommandFunction = preload("res://scripts/systems/command_function.gd")
const CommandStopwatch = preload("res://scripts/systems/command_stopwatch.gd")
const CommandSpectate = preload("res://scripts/systems/command_spectate.gd")
const CommandRotate = preload("res://scripts/systems/command_rotate.gd")
const CommandAdvancement = preload("res://scripts/systems/command_advancement.gd")
const CommandSchedule = preload("res://scripts/systems/command_schedule.gd")
const CommandAttribute = preload("res://scripts/systems/command_attribute.gd")
const CommandBossbar = preload("res://scripts/systems/command_bossbar.gd")
const CommandSound = preload("res://scripts/systems/command_sound.gd")
const CommandSpawn = preload("res://scripts/systems/command_spawn.gd")
const CommandGameRules = preload("res://scripts/systems/command_game_rules.gd")
const CommandItem = preload("res://scripts/systems/command_item.gd")
const CommandTags = preload("res://scripts/systems/command_tags.gd")
const CommandScoreboard = preload("res://scripts/systems/command_scoreboard.gd")
const CommandSummon = preload("res://scripts/systems/command_summon.gd")
const CommandTitle = preload("res://scripts/systems/command_title.gd")
const CommandTellraw = preload("res://scripts/systems/command_tellraw.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const UI = preload("res://scripts/ui/ui_theme.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const CommandEnchant = preload("res://scripts/systems/command_enchant.gd")
const PlayerStats = preload("res://scripts/player/player_stats.gd")
const HISTORY_LIMIT := 32
const LanMessages = preload("res://scripts/network/lan_message_codec.gd")
const LAN_ADMIN_USAGE := "/help · /list · /kick <guest-id> · /stop · /setidletimeout <minutes>"
const LAN_WHITELIST_USAGE := "/whitelist <on|off|list|add|remove>"
const LAN_BAN_USAGE := "/ban <guest-id> · /banlist · /pardon <ban-id>"
const LAN_ADDRESS_USAGE := "/ban-ip <IPv4> · /pardon-ip <IPv4>"
const LAN_TRANSFER_USAGE := "/transfer"
const LAN_TEAM_USAGE := "/team <add <id>|remove <id>|list|join <id> <guest-id|@s>|leave <guest-id|@s>>"
const LAN_TEAM_OPERATOR_USAGE := "/team join <id> <guest-id> · /team leave <guest-id>"
const LAN_TEAM_GRANT_USAGE := "/op <guest-id> · /deop <guest-id>"
const LAN_TEAM_MSG_USAGE := "/teammsg <message> · /tm <message>"
const LAN_TEAM_MSG_COMMANDS := ["teammsg", "tm"]
const COMMANDS := {
    "tag": "/tag <@s|@p|@a> <add|remove> <tag> · /tag <target> list",
    "scoreboard": "/scoreboard <objectives|players> …",
    "trigger": "/trigger <objective> [add|set <value>]",
    "execute": "/execute <if|unless> <score|entity|loaded|block|biome|function|stopwatch> … [run <command>] · /execute store <result|success> score <holder> <objective> run <query>",
    "summon": "/summon <entity> [x y z]",
    "title": CommandTitle.USAGE,
    "tellraw": CommandTellraw.USAGE,
    "setworldspawn": "/setworldspawn [x y z]",
    "spawnpoint": "/spawnpoint [@s] [x y z]",
    "gamerule": "/gamerule [rule] [true|false]",
    "ride": "/ride @s <mount @e[type=horse|boat|minecart,limit=1,sort=nearest]|dismount>",
    "worldborder": "/worldborder <get|set <diameter>|add <delta>|center <x> <z>>",
    "item": "/item replace entity @s <slot> <with <item> [count]|from entity @s <slot>>",
    "playsound": "/playsound <sound> <source> @s [x y z [volume [pitch]]]",
    "stopsound": "/stopsound @s [source|* [sound]]",
    "bossbar": "/bossbar <add|remove|list|get|set> …",
    "experience": "/experience <add|set> <@s|@p|@a> <amount> [points|levels] · /experience query <target> <points|levels>",
    "particle": CommandParticle.USAGE,
    "recipe": CommandRecipe.USAGE,
    "place": CommandPlace.USAGE,
    "clone": "/clone <start xyz> <end xyz> <destination xyz> [masked|filtered <block>|replace] [normal]",
    "rotate": CommandRotate.USAGE,
    "spectate": CommandSpectate.USAGE,
    "stopwatch": CommandStopwatch.USAGE,
    "function": CommandFunction.USAGE,
    "return": CommandFunctionReturn.USAGE,
    "datapack": CommandDataPack.USAGE,
    "reload": CommandFunction.RELOAD_USAGE,
    "fetchprofile": "/fetchprofile name <player> · /fetchprofile id <uuid>",
    "loot": CommandLoot.USAGE,
    "data": CommandData.USAGE,
    "spreadplayers": CommandSpreadPlayers.USAGE,
    "attribute": CommandAttribute.USAGE,
    "schedule": CommandSchedule.USAGE,
    "advancement": CommandAdvancement.USAGE,
    "dialog": preload("res://scripts/ui/command_dialog.gd").USAGE,
    "version": "/version",
    "tick": CommandTick.USAGE,
    "perf": CommandPerf.USAGE,
    "jfr": CommandJfr.USAGE,
    "debug": CommandDebug.USAGE,
    "test": CommandTest.USAGE,
    "forceload": CommandForceLoad.USAGE,
    "waypoint": CommandWaypoint.USAGE,
    "team": CommandTeam.USAGE,
    "publish": CommandPublish.USAGE,
    "help": "/help [command]",
    "pos": "/pos",
    "village": "/village",
    "locate": "/locate <structure village|biome <id>>",
    "fillbiome": CommandFillBiome.USAGE,
    "time": "/time <set day|noon|night|midnight|ticks | add ticks | query daytime|day|gametime>",
    "weather": "/weather <clear|rain|thunder|drizzle|snow>",
    "gamemode": "/gamemode <survival|creative|spectator> [@s]",
    "defaultgamemode": "/defaultgamemode <survival|creative>",
    "difficulty": "/difficulty [peaceful|easy|normal|hard|challenging]",
    "give": "/give [@s] <id|item> [1–64]",
    "clear": "/clear [@s] [item] [maxCount]",
    "enchant": "/enchant [@s] <enchantment> [level]",
    "effect": "/effect <give|clear> @s [effect] [seconds] [amplifier]",
    "random": "/random <value|roll> <min..max>",
    "damage": "/damage @s <amount> [generic]",
    "kill": "/kill [@s]",
    "setblock": "/setblock <x> <y> <z> <block> [keep]",
    "fill": "/fill <x1> <y1> <z1> <x2> <y2> <z2> <block> [keep|outline]",
    "teleport": "/tp [@s] <x> <y> <z>",
    "lightning": "/lightning [x z]",
    "save": "/save · /save-all [flush]",
    "save-off": "/save-off",
    "save-on": "/save-on",
    "seed": "/seed",
    "list": "/list",
    "me": "/me <message>",
    "say": "/say <message>",
}
const ALIASES := {
    "xp": "experience",
    "ajuda": "help", "?": "help", "posição": "pos", "vila": "village",
    "hora": "time", "clima": "weather", "modo": "gamemode",
    "dificuldade": "difficulty", "dar": "give", "tp": "teleport",
    "raio": "lightning", "salvar": "save", "save-all": "save",
}
const SPECTATOR_COMMANDS := ["help", "pos", "village", "locate", "teleport", "save", "seed", "list", "random", "rotate", "version", "tick"]
const RANDOM_BOUND := 1000000
const MAX_COMMAND_DAMAGE := 1000.0
const MAX_FILL_CELLS := 128
const EFFECT_NAMES := {
    "speed": "Velocidade", "slowness": "Lentidão", "jump_boost": "Salto ampliado",
    "water_breathing": "Respiração aquática", "resistance": "Resistência",
    "regeneration": "Regeneração", "poison": "Veneno",
    "instant_health": "Cura instantânea", "instant_damage": "Dano instantâneo",
    "slow_falling": "Queda lenta", "saturation": "Saturação",
}
# Materiais comuns, sem estado especial, suporte próprio ou simulação.
const BUILD_BLOCKS := [Ids.DIRT, Ids.STONE, Ids.COBBLE, Ids.LOG_OAK, Ids.PLANKS,
    Ids.POLISHED_STONE, Ids.BRICKS, Ids.GLASS, Ids.CONCRETE]
const ITEM_IDS := {
    "cobblestone": Ids.COBBLE, "polished_stone": Ids.POLISHED_STONE,
    "bricks": Ids.BRICKS, "concrete": Ids.CONCRETE,
    "grass_block": Ids.GRASS, "dirt": Ids.DIRT, "stone": Ids.STONE,
    "sand": Ids.SAND, "gravel": Ids.GRAVEL, "oak_log": Ids.LOG_OAK,
    "oak_planks": Ids.PLANKS, "glass": Ids.GLASS, "torch": Ids.TORCH,
    "crafting_table": Ids.WORKBENCH, "furnace": Ids.FURNACE, "chest": Ids.CHEST,
    "stick": Ids.STICK, "coal": Ids.COAL, "iron_ingot": Ids.IRON_INGOT,
    "gold_ingot": Ids.GOLD_INGOT, "copper_ingot": Ids.COPPER_INGOT,
    "diamond": Ids.DIAMOND, "apple": Ids.APPLE, "iron_sword": Ids.SWORD_IRON,
    "iron_pickaxe": Ids.PICK_IRON, "shield": Ids.SHIELD, "bow": Ids.BOW,
    "arrow": Ids.ARROW, "bucket": Ids.BUCKET, "water_bucket": Ids.WATER_BUCKET,
    "saddle": Ids.SADDLE, "minecart": Ids.MINECART, "rail": Ids.MINE_TRACK,
    "powered_rail": Ids.POWERED_TRACK,
}

var _scoreboard = CommandScoreboard.new()
var _tags = CommandTags.new()
var game: Node
var input: LineEdit
var _log: RichTextLabel
var _entries: Array[String] = []
var _entry_styles: Array[Dictionary] = []
var _styled_entries := 0
var _reply_style: Dictionary = {}
var _history: Array[String] = []
var _history_index: int = 0
var _draft := ""
var _suggestions := PackedStringArray()
var _completion_index := -1
var _literal_reply := false
var _profile_lookup: Node
var _command_rng := RandomNumberGenerator.new()


func setup(game_world: Node) -> void:
    game = game_world
    if not game._lan_mode and not game.hunger_games and not game.solo_spectator:
        _scoreboard.setup(game.meta, game.hud)
        _tags.setup(game.meta)
        CommandBossbar.restore(game)
    _command_rng.randomize()
    theme = UI.get_theme()
    var panel: StyleBoxFlat = UI.box(UI.BG_DARK,UI.BORDER,1,12)
    panel.set_corner_radius_all(8)
    add_theme_stylebox_override("panel", panel)
    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation", 7)
    add_child(content)
    _log = RichTextLabel.new()
    _log.bbcode_enabled = false
    _log.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
    _log.scroll_following = true
    _log.custom_minimum_size.y = 152.0
    _log.add_theme_font_size_override("normal_font_size", 15)
    content.add_child(_log)
    input = LineEdit.new()
    input.placeholder_text = tr("Mensagem ou /help")
    input.max_length = 180
    input.text_submitted.connect(_submit)
    input.text_changed.connect(func(_value: String):
        _suggestions.clear()
        _completion_index = -1)
    content.add_child(input)
    visible = false
    _record(tr("Use /help para listar os comandos."))


func open(initial: String = "") -> void:
    show()
    input.placeholder_text = tr("Chat LAN: /help") if game._lan_mode else tr("Mensagem ou /help")
    _reset_edit()
    input.text = initial
    _history_index = _history.size()
    input.grab_focus()
    input.caret_column = input.text.length()


func _reset_edit() -> void:
    _draft = ""
    _suggestions.clear()
    _completion_index = -1


func close() -> void:
    _reset_edit()
    if is_instance_valid(_profile_lookup):
        _profile_lookup.cancel()
    input.release_focus()
    hide()
    closed.emit()


func handle_key(event: InputEvent) -> bool:
    if event.is_action_pressed("pause"):
        close()
        return true
    var key := event as InputEventKey
    if key == null or not key.pressed or key.echo:
        return false
    var physical: Key = key.physical_keycode if key.physical_keycode != 0 else key.keycode
    if physical == KEY_TAB and input.text.begins_with("/"):
        if not _suggestions.is_empty() and (_completion_index < 0 or input.text == _suggestions[_completion_index]+" "):
            var step := -1 if key.shift_pressed else 1
            if _completion_index < 0 and key.shift_pressed:
                _completion_index = 0
            _completion_index = posmod(_completion_index+step,_suggestions.size())
            input.text = _suggestions[_completion_index]+" "
            input.caret_column = input.text.length()
        elif not " " in input.text:
            _complete_command()
        return true
    _suggestions.clear()
    _completion_index = -1
    if _history.is_empty():
        return false
    if physical == KEY_UP:
        if _history_index == _history.size():
            _draft = input.text
        _history_index = maxi(0, _history_index - 1)
    elif physical == KEY_DOWN:
        if _history_index == _history.size():
            return true
        _history_index = mini(_history.size(), _history_index + 1)
    else:
        return false
    input.text = _history[_history_index] if _history_index < _history.size() else _draft
    input.caret_column = input.text.length()
    return true


func _submit(raw: String) -> void:
    _reset_edit()
    var text: String = raw.strip_edges()
    input.clear()
    if text.is_empty():
        close()
        return
    # Block transfer-shaped input before any history/echo, including accidental
    # inline invitations and attempts to invoke transfer through another command.
    if _is_private_transfer_submission(text):
        _submit_transfer(text, raw)
        return
    if game._lan_mode and (not game.lan_chat_allowed() or not text.begins_with("/")):
        _record(tr("Chat LAN: use /help."))
        close()
        return
    # Team text is shown only after the host accepts and delivers it.
    var command_name := text.get_slice(" ", 0).get_slice("\t", 0)
    # The literal address never enters command history, chat output, or an RPC.
    var slash_words := text.substr(1).strip_edges().replace("\t", " ") if text.begins_with("/") else ""
    var slash_name := slash_words.replace("\r", " ").replace("\n", " ").get_slice(" ", 0)
    if _canonical(slash_name) in ["ban-ip", "pardon-ip"]:
        var feedback := tr("Comando indisponível. Use /help.")
        if visible and game._lan_mode and game.lan_moderation_allowed():
            feedback = _submit_lan_address_ban(slash_words)
        _record(feedback)
        close()
        return
    # Explicit LineEdit submission is the only route to a public network lookup.
    if text.begins_with("/") and _canonical(command_name) == "fetchprofile":
        if visible:
            _record(_submit_fetch_profile(text))
        return
    var private_team_command: bool = game._lan_mode and _canonical(command_name) in LAN_TEAM_MSG_COMMANDS
    if not private_team_command:
        _append_bounded(_history, text)
    _history_index = _history.size()
    if text.begins_with("/"):
        if not private_team_command:
            _record(text)
        var result: String
        if not game._lan_mode and visible and _canonical(command_name) == "jfr":
            _literal_reply = false
            _reply_style = {}
            var args := text.replace("\t", " ").split(" ", false)
            result = CommandJfr.apply(game, args)
        else:
            result = _command(text.substr(1))
        if not is_inside_tree() or game._leaving:
            return
        _record(result, _reply_style)
        # A lista completa precisa continuar acessível na janela rolável.
        if "\n" in result and not _literal_reply:
            return
        close()
        game.hud.add_message(result, _literal_reply)
    else:
        close()
        var profile := CommandTeam.presence(game)
        if profile.is_empty():
            _record(tr("Você: %s") % text)
        else:
            var message := CommandTeam.message(profile, text, "", ": ")
            _record(message.text, message)


func _append_bounded(entries: Array[String], text: String) -> void:
    entries.append(text)
    if entries.size() > HISTORY_LIMIT:
        entries.pop_front()


func _record(text: String, style: Dictionary = {}) -> void:
    _append_bounded(_entries, text)
    _entry_styles.append(style)
    _styled_entries += int(not style.is_empty())
    if _entry_styles.size() > HISTORY_LIMIT:
        var removed: Dictionary = _entry_styles.pop_front()
        _styled_entries -= int(not removed.is_empty())
    if _styled_entries == 0:
        _log.text = "\n".join(_entries)
        return
    _log.clear()
    for i in _entries.size():
        if i > 0:
            _log.add_text("\n")
        var message := _entries[i]
        var span := _entry_styles[i]
        if span.is_empty():
            _log.add_text(message)
            continue
        var color: Color = span.color
        _log.add_text(message.left(span.start))
        if color.get_luminance() < .18:
            _log.push_bgcolor(Color("#cbd3ce"))
        _log.push_color(color)
        _log.add_text(message.substr(span.start, span.length))
        _log.pop()
        if color.get_luminance() < .18:
            _log.pop()
        _log.add_text(message.substr(span.start + span.length))


func _canonical(raw: String) -> String:
    var key := raw.to_lower().trim_prefix("/").trim_prefix("minecraft:")
    return ALIASES.get(key, key)


func _complete_command() -> void:
    _suggestions.clear()
    _completion_index = -1
    if game.hunger_games and not game.spectator:
        return
    var query := input.text.substr(1).to_lower()
    var command_namespace := "minecraft:" if query.begins_with("minecraft:") else ""
    var prefix := query.trim_prefix(command_namespace) if not command_namespace.is_empty() else query
    var candidates := PackedStringArray()
    if game._lan_mode:
        if not game.lan_chat_allowed():
            return
        candidates.append_array(["help", "list"])
        if _can_open_transfer():
            candidates.append("transfer")
        if game.lan_admin_allowed():
            candidates.append_array(["kick", "stop", "setidletimeout"])
        if game.lan_moderation_allowed():
            candidates.append_array(["ban", "banlist", "pardon", "whitelist", "ban-ip", "pardon-ip"])
        if Lan.local_messages_allowed():
            candidates.append_array(["msg", "tell", "w"])
        if Lan.local_team_chat_allowed():
            candidates.append_array(LAN_TEAM_MSG_COMMANDS)
            if game.lan_admin_allowed():
                candidates.append_array(["team", "op", "deop"])
            elif Lan.local_team_operator():
                candidates.append("team")
    else:
        for entry: String in COMMANDS:
            if _available(entry):
                candidates.append(entry)
        for alias: String in ["tp", "xp", "save-all"]:
            if _available(_canonical(alias)) and (alias != "xp" or not game.hunger_games):
                candidates.append(alias)
    var matches := PackedStringArray()
    for candidate: String in candidates:
        if candidate.begins_with(prefix):
            matches.append("/" + command_namespace + candidate)
    if matches.size() == 1:
        input.text = matches[0] + " "
        input.caret_column = input.text.length()
    elif not matches.is_empty():
        matches.sort()
        _suggestions = matches
        _record(tr("Comandos: %s") % " · ".join(matches))


func _usage(key: String) -> String:
    return tr("Uso: %s") % String(COMMANDS[key])


func _help(args: PackedStringArray) -> String:
    if args.size() > 2:
        return _usage("help")
    if args.size() == 2:
        var key := _canonical(args[1])
        if COMMANDS.has(key) and (_available(key)):
            if key in ["setblock", "fill"]:
                return _usage(key) + "\n" + tr("Construção criativa: só ar livre na área carregada, sem substituição, até %d blocos.") % MAX_FILL_CELLS
            if key in ["save-off", "save-on"]:
                return _usage(key) + "\n" + tr("Altera apenas os salvamentos periódicos desta sessão. Salvamento manual, ao sair e gravações de segurança continuam ativos.")
            if key == "scoreboard":
                return _usage(key) + "\n/scoreboard objectives add <id> <dummy|trigger> [name]\n/scoreboard objectives setdisplay sidebar [id]\n/scoreboard players set <holder> <id> <score>\n/scoreboard players enable @s <id>"
            if key == "reload":
                return _usage(key) + "\n" + tr("Reconstrói apenas o catálogo das rotinas internas, sem alterar a fila ou o mundo.")
            if key == "jfr":
                return _usage(key) + "\n" + tr("Diagnóstico local do Godot: linha do tempo JSON de até 20 s, não um arquivo Java JFR.")
            if key == "publish":
                return _usage(key) + "\n" + tr("Compartilha uma cópia do terreno salvo pela LAN após confirmação. Não leva itens, criaturas nem progresso.")
            if key == "fetchprofile":
                return _usage(key) + "\n" + tr("Envia o nome ou UUID informado ao serviço público de perfis do Minecraft. O resultado aparece apenas neste chat.")
            if key == "return":
                return _usage(key) + "\n" + tr(CommandFunctionReturn.OUTSIDE)
            if key == "execute":
                return _usage(key) + "\n/execute if score @s points matches 1.. run say Ready\n/execute unless entity @s[tag=ready] run say Wait\n/execute store result score @s clock run time query daytime\n/execute store success score @s found run scoreboard players get @s points\n/execute store result score @s depth run function cuboterra:surface_delta\n/execute if biome ~ ~ ~ cuboterra:cherry_grove run say Cherry grove\n/execute if function cuboterra:surface_delta run say Off the natural surface"
            if key == "effect":
                return _usage(key) + "\n" + tr("Efeitos disponíveis: %s.") % ", ".join(PlayerStats.EFFECTS)
            if key == "test":
                return _usage(key) + "\n" + tr("Testes isolados na memória:") + "\n" \
                    + "\n".join(PackedStringArray(CommandTest.IDS)) + "\n" \
                    + tr("diagnostic_failure falha de propósito para verificar as mensagens.")
            if key == "locate":
                return _usage(key) + "\n" + tr("IDs de bioma: %s.") % ", ".join(CommandLocateBiome.CUBOTERRA.keys())
            if key == "team":
                return _usage(key) + "\n/team add <id> [displayName] · /team list [id] · /team remove <id>" \
                    + "\n/team join <id> [@s] · /team leave @s" \
                    + "\n/team modify <id> <displayName|prefix|suffix|color> <value>" \
                    + "\n" + tr("Equipes locais afetam só o nome exibido no HUD e no chat.")
            if key == "ride":
                return _usage(key) + "\n/ride @s mount @e[type=horse,limit=1,sort=nearest]\n/ride @s dismount"
            if key == "worldborder":
                return _usage(key) + "\n/worldborder get\n/worldborder center ~ ~\n/worldborder set 64\n/worldborder add -8"
            if key == "experience":
                return _usage(key) + "\n/xp add @s 7 points\n/xp query @s levels"
            if key == "enchant":
                return _usage(key) + "\n" + tr("Encantamentos: protection (1–4) em armaduras, sharpness (1–5) em espadas e feather_falling (1–4) em botas.") + "\n" + tr("Ferramentas · efficiency 1–5, unbreaking 1–3, fortune 1–3 (picaretas).")
            return _usage(key)
        return tr("Comando indisponível. Use /help.")
    var lines := PackedStringArray()
    for key: String in COMMANDS:
        if _available(key):
            lines.append(String(COMMANDS[key]))
    return "\n".join(lines)


func _submit_fetch_profile(text: String) -> String:
    if not _available("fetchprofile"):
        return tr("Consulta de perfil disponível só digitando o comando em um mundo solo comum.")
    var args := text.strip_edges().replace("\t", " ").split(" ", false).slice(1)
    if args.size() != 2 or args[0] not in ["name", "id"]:
        return _usage("fetchprofile")
    if not is_instance_valid(_profile_lookup):
        _profile_lookup = CommandFetchProfile.new()
        add_child(_profile_lookup)
        _profile_lookup.completed.connect(_on_fetch_profile_completed)
    match _profile_lookup.begin(args):
        OK:
            return tr("Consultando o perfil público do Minecraft…")
        ERR_INVALID_PARAMETER:
            return _usage("fetchprofile")
        ERR_BUSY:
            return tr("Aguarde antes de fazer outra consulta de perfil.")
        _:
            return tr("O serviço de perfis do Minecraft está indisponível.")


func _on_fetch_profile_completed(status: int, player_name: String, uuid: String) -> void:
    if not is_inside_tree() or not visible or not is_instance_valid(game) or game.chat != self \
            or not _available("fetchprofile"):
        return
    match status:
        OK:
            _record(tr("Perfil público do Minecraft: %s · %s") % [player_name, uuid])
        ERR_DOES_NOT_EXIST:
            _record(tr("Perfil não encontrado. Confira o nome ou UUID."))
        ERR_TIMEOUT:
            _record(tr("A consulta de perfil demorou demais. Tente de novo."))
        _:
            _record(tr("O serviço de perfis do Minecraft está indisponível."))


func _is_private_transfer_submission(text: String) -> bool:
    if not text.begins_with("/"):
        return false
    var command_line := text.substr(1).replace("\t", " ").replace("\r", " ").replace("\n", " ").strip_edges()
    var tokens := command_line.split(" ", false)
    if tokens.is_empty():
        return false
    var first := _canonical(tokens[0])
    if first.begins_with("transfer"):
        return true
    if first not in ["execute", "return"]:
        return false
    for i in range(1, tokens.size() - 1):
        if tokens[i].to_lower() == "run" and _canonical(tokens[i + 1]).begins_with("transfer"):
            return true
    return false


func _can_open_transfer() -> bool:
    return is_instance_valid(game) and game._lan_mode and game.lan_chat_allowed() \
        and not game.lan_admin_allowed() and not game.hunger_games and not game.spectator \
        and game.has_method("command_transfer_available") and game.has_method("command_open_transfer") \
        and game.command_transfer_available()


func _submit_transfer(text: String, raw: String) -> void:
    if not visible:
        return
    if not _can_open_transfer():
        _record(tr("Comando indisponível. Use /help."))
        return
    if raw.contains("\r") or raw.contains("\n") or _canonical(text) != "transfer":
        _record(tr("Use /transfer sem endereço ou convite na mesma linha. Preencha os dados na janela privada."))
        return
    # The scene owns the exclusive consent panel and its gameplay/input state.
    # Do not close chat here: its closed signal may reactivate gameplay.
    match game.command_open_transfer():
        OK:
            pass
        ERR_BUSY:
            _record(tr("A janela de transferência já está aberta."))
        _:
            _record(tr("Transferência LAN indisponível nesta conexão."))


func record_lan_notice(text: String) -> void:
    _record(text)
    game.hud.add_message(text, true)


func _lan_chat(text: String) -> String:
    if not game.lan_chat_allowed():
        return tr("Comandos de mundo só funcionam no modo solo.")
    var can_message: bool = Lan.local_messages_allowed()
    var can_team: bool = Lan.local_team_chat_allowed()
    var is_host: bool = game.lan_admin_allowed()
    var is_operator: bool = not is_host and can_team and Lan.local_team_operator()
    var base_help := _lan_admin("help") if is_host else "/help · /list"
    var can_transfer := _can_open_transfer()
    if can_transfer:
        base_help += " · " + LAN_TRANSFER_USAGE
    if can_message:
        base_help += " · " + LanMessages.USAGE
    if can_team:
        base_help += " · " + LAN_TEAM_MSG_USAGE
        if is_host:
            base_help += "\n" + LAN_TEAM_USAGE + "\n" + LAN_TEAM_GRANT_USAGE
        elif is_operator:
            base_help += "\n" + LAN_TEAM_OPERATOR_USAGE
    # Parse the command and target, but do not interpret/normalize the body.
    var words := text.strip_edges().replace("\t", " ").split(" ", false, 2)
    var cmd := _canonical(words[0]) if not words.is_empty() else ""
    if cmd == "transfer":
        return tr("Comando indisponível. Use /help.")
    if can_message and cmd in ["msg", "tell", "w"]:
        return _lan_message(text)
    if can_team and cmd in LAN_TEAM_MSG_COMMANDS:
        return _lan_team_message(text)
    if can_team and cmd == "team":
        var args := text.strip_edges().replace("\t", " ").split(" ", false)
        if is_host:
            return _lan_team_admin(args)
        if is_operator:
            return _lan_team_as_operator(args)
    if can_team and is_host and cmd in ["op", "deop"]:
        return _lan_team_set_operator(words, cmd == "op")
    if cmd == "help":
        if words.size() == 1:
            return base_help
        if words.size() == 2:
            var topic := _canonical(words[1])
            if can_transfer and topic == "transfer":
                return LAN_TRANSFER_USAGE + "\n" + tr("Abre uma janela privada. Nada é enviado até você autorizar a conexão.")
            if is_host and game.lan_moderation_allowed() and topic in ["ban-ip", "pardon-ip"]:
                return LAN_ADDRESS_USAGE + "\n" + tr("Informe um IPv4 que você já conhece. O bloqueio dura até fechar a sala e afeta todos que usam o mesmo endereço.")
            if can_message and topic in ["msg", "tell", "w"]:
                return LanMessages.USAGE + "\n" + tr("Apenas o destinatário vê a mensagem no jogo. O anfitrião a retransmite e pode lê-la.")
            if can_team and topic in LAN_TEAM_MSG_COMMANDS:
                return LAN_TEAM_MSG_USAGE + "\n" + tr("Só sua equipe recebe a mensagem no jogo. O anfitrião a retransmite e pode lê-la.")
            if is_host and can_team and topic == "team":
                return LAN_TEAM_USAGE + "\n" + tr("Equipes LAN desta sessão. Use /list para ver os IDs dos visitantes conectados.")
            if is_operator and topic == "team":
                return LAN_TEAM_OPERATOR_USAGE + "\n" + tr("Você só pode mudar a equipe de outros visitantes comuns nesta sessão LAN.")
            if is_host and can_team and topic in ["op", "deop"]:
                return LAN_TEAM_GRANT_USAGE + "\n" + tr("Autoriza ou revoga apenas a organização de equipes nesta conexão LAN, sem acesso à moderação ou ao mundo.")
    if is_host:
        return _lan_admin(text)
    if can_message and cmd == "list" and words.size() == 1:
        var ids: PackedInt32Array = Lan.message_peer_ids()
        ids.sort()
        var labels := PackedStringArray()
        for id in ids:
            labels.append("host" if id == Lan.HOST_ID else str(id))
        return tr("Participantes LAN (IDs desta conexão): %s.") % ", ".join(labels)
    return base_help


func _lan_team_message(text: String) -> String:
    var separator := 0
    while separator < text.length() and text[separator] not in [" ", "\t"]:
        separator += 1
    if separator >= text.length() - 1:
        return LAN_TEAM_MSG_USAGE
    var body := text.substr(separator + 1).lstrip(" \t")
    if body.is_empty():
        return LAN_TEAM_MSG_USAGE
    match Lan.send_team_message(body):
        OK:
            return tr("Mensagem de equipe encaminhada para envio.")
        ERR_INVALID_PARAMETER:
            return tr("Use texto sem controles, até 140 caracteres e 384 bytes.")
        ERR_BUSY:
            return tr("Aguarde um momento antes de enviar outra mensagem de equipe.")
        _:
            return tr("Mensagem de equipe indisponível. Confira sua equipe ou tente novamente.")


func _lan_team_admin(args: PackedStringArray) -> String:
    if args.size() < 2 or not game.lan_admin_allowed() or not Lan.local_team_chat_allowed():
        return LAN_TEAM_USAGE
    var action := args[1].to_lower()
    var team_id := ""
    var peer_id := 0
    match action:
        "list":
            if args.size() != 2:
                return LAN_TEAM_USAGE
            var ids: PackedStringArray = Lan.team_catalog()
            ids.sort()
            return tr("Nenhuma equipe nesta sessão LAN.") if ids.is_empty() else tr("Equipes nesta sessão LAN: %s.") % ", ".join(ids)
        "add", "remove":
            if args.size() != 3:
                return LAN_TEAM_USAGE
            team_id = args[2]
        "join", "leave":
            if args.size() != (4 if action == "join" else 3):
                return LAN_TEAM_USAGE
            if action == "join":
                team_id = args[2]
            var target := args[args.size() - 1]
            if target == "@s":
                peer_id = Lan.HOST_ID
            else:
                peer_id = _lan_guest_id(target)
                if peer_id == 0:
                    return LAN_TEAM_USAGE
        _:
            return LAN_TEAM_USAGE
    match Lan.team_admin(action, team_id, peer_id):
        OK:
            return tr("Equipes da sessão LAN atualizadas.")
        ERR_INVALID_PARAMETER:
            return LAN_TEAM_USAGE
        _:
            return tr("Não foi possível atualizar as equipes. Confira /team list e /list.")


func _lan_guest_id(target: String) -> int:
    if target.is_empty() or target.length() > 10:
        return 0
    for letter in target:
        if not letter in "0123456789":
            return 0
    var peer_id := int(target)
    return peer_id if peer_id > Lan.HOST_ID and peer_id <= LanMessages.MAX_PEER else 0


func _lan_team_set_operator(words: PackedStringArray, enabled: bool) -> String:
    if not game.lan_admin_allowed() or not Lan.local_team_chat_allowed() or words.size() != 2:
        return LAN_TEAM_GRANT_USAGE
    var peer_id := _lan_guest_id(words[1])
    if peer_id == 0:
        return LAN_TEAM_GRANT_USAGE
    match Lan.set_team_operator(peer_id, enabled):
        OK:
            return (tr("Operador de equipes concedido a %d nesta conexão LAN.") if enabled \
                else tr("Operador de equipes revogado de %d nesta conexão LAN.")) % peer_id
        _:
            return tr("Não foi possível alterar o operador. Use /list e escolha um visitante compatível.")


func _lan_team_as_operator(args: PackedStringArray) -> String:
    if game.lan_admin_allowed() or not Lan.local_team_operator() or args.size() < 2:
        return LAN_TEAM_OPERATOR_USAGE
    var action := args[1].to_lower()
    if (action != "join" or args.size() != 4) and (action != "leave" or args.size() != 3):
        return LAN_TEAM_OPERATOR_USAGE
    var peer_id := _lan_guest_id(args[args.size() - 1])
    if peer_id == 0 or peer_id == multiplayer.get_unique_id():
        return LAN_TEAM_OPERATOR_USAGE
    var team_id := args[2] if action == "join" else ""
    match Lan.request_operator_team(action, team_id, peer_id):
        OK:
            return tr("Pedido de equipe enviado ao anfitrião.")
        ERR_BUSY:
            return tr("Aguarde um momento antes de enviar outro pedido de equipe.")
        ERR_INVALID_PARAMETER:
            return LAN_TEAM_OPERATOR_USAGE
        _:
            return tr("Pedido de equipe indisponível. Confira sua permissão ou tente novamente.")


func _lan_message(text: String) -> String:
    var separator := 0
    while separator < text.length() and text[separator] not in [" ", "\t"]:
        separator += 1
    while separator < text.length() and text[separator] in [" ", "\t"]:
        separator += 1
    var target_start := separator
    while separator < text.length() and text[separator] not in [" ", "\t"]:
        separator += 1
    var target := text.substr(target_start, separator - target_start)
    if target.is_empty() or target.length() > 10 or separator >= text.length() - 1:
        return LanMessages.USAGE
    var to_id := Lan.HOST_ID
    if target != "host":
        for letter in target:
            if not letter in "0123456789":
                return LanMessages.USAGE
        to_id = int(target)
        if to_id <= Lan.HOST_ID or to_id > LanMessages.MAX_PEER:
            return LanMessages.USAGE
    var message := text.substr(separator + 1).lstrip(" ")
    match Lan.send_private_message(to_id, message):
        OK:
            return tr("Mensagem privada encaminhada para envio.")
        ERR_INVALID_PARAMETER:
            return tr("Use texto sem controles, até 140 caracteres e 384 bytes.")
        ERR_BUSY:
            return tr("Aguarde um momento antes de enviar outra mensagem privada.")
        _:
            return tr("Destinatário indisponível para mensagens privadas. Confira /list.")


func _lan_whitelist(args: PackedStringArray) -> String:
    if args.size() < 2 or args.size() > 3:
        return LAN_WHITELIST_USAGE
    var action := args[1].to_lower()
    if action == "list" and args.size() == 2:
        var state: Dictionary = Lan.whitelist_status()
        var status := tr("ativa") if state["enabled"] else tr("inativa")
        var receipts: PackedStringArray = state["receipts"]
        return tr("Lista de permissão LAN (%s): %s.") % [status, tr("vazia") if receipts.is_empty() else ", ".join(receipts)]
    if ((action in ["on", "off"] and args.size() != 2)
            or (action in ["add", "remove"] and args.size() != 3) or action not in ["on", "off", "add", "remove"]):
        return LAN_WHITELIST_USAGE
    var target := args[2] if args.size() == 3 else ""
    if action == "add":
        if target.length() > 10 or not target.is_valid_int():
            return tr("Informe um ID de visitante exibido em /list.")
        for letter in target:
            if not letter in "0123456789":
                return tr("Informe um ID de visitante exibido em /list.")
    var result: Dictionary = game.change_lan_whitelist(action, target)
    match result["error"]:
        OK:
            match action:
                "on":
                    return tr("Lista de permissão ativa para novas conexões LAN.")
                "off":
                    return tr("Lista de permissão desativada; convites ainda são obrigatórios.")
                "add":
                    return tr("Visitante autorizado: %s.") % result["receipt"]
                "remove":
                    return tr("Permissão %s removida para futuras conexões.") % result["receipt"]
        ERR_CANT_CREATE:
            return tr("Não foi possível salvar a lista; nenhuma permissão mudou.")
        ERR_OUT_OF_MEMORY:
            return tr("A lista de permissão LAN atingiu o limite.")
    return tr("Use um visitante de /list ou um código de /whitelist list.")


func _submit_lan_address_ban(text: String) -> String:
    var args := text.replace("\t", " ").split(" ", false)
    if args.size() != 2 or "\r" in text or "\n" in text:
        return LAN_ADDRESS_USAGE
    var block := _canonical(args[0]) == "ban-ip"
    match game.change_lan_address_ban(args[1], block):
        OK:
            return tr("Endereço bloqueado nesta sessão LAN.") if block else tr("Bloqueio de endereço removido nesta sessão LAN.")
        ERR_INVALID_PARAMETER:
            return tr("Informe um IPv4 permitido nesta rede LAN, sem nome ou porta.")
        ERR_ALREADY_EXISTS:
            return tr("Esse endereço já está bloqueado nesta sessão LAN.")
        ERR_DOES_NOT_EXIST:
            return tr("Não há bloqueio para esse endereço nesta sessão LAN.")
        ERR_OUT_OF_MEMORY:
            return tr("Limite de bloqueios de endereço nesta sessão LAN atingido.")
        ERR_CANT_CREATE:
            return tr("Não foi possível salvar os visitantes afetados. Nenhum bloqueio novo foi aplicado.")
    return tr("Comando indisponível. Use /help.")


func _lan_admin(text: String) -> String:
    if not game.lan_admin_allowed():
        return tr("Comando indisponível. Use /help.")
    var args := text.strip_edges().replace("\t", " ").split(" ", false)
    if args.is_empty():
        return LAN_ADMIN_USAGE
    var cmd := args[0].to_lower().trim_prefix("minecraft:")
    var moderation: bool = game.lan_moderation_allowed()
    var usage := LAN_ADMIN_USAGE + (" · " + LAN_BAN_USAGE + " · " + LAN_WHITELIST_USAGE + " · " + LAN_ADDRESS_USAGE if moderation else "")
    if cmd == "help" and (args.size() == 1 or (args.size() == 2 and args[1] in ["kick", "list", "stop", "ban", "banlist", "pardon", "whitelist", "setidletimeout", "ban-ip", "pardon-ip"])):
        return usage
    if cmd == "whitelist":
        return _lan_whitelist(args) if moderation else tr("Comando indisponível. Use /help.")
    if cmd == "setidletimeout":
        if args.size() != 2 or args[1].is_empty() or args[1].length() > 3:
            return tr("Use /setidletimeout <0–120>; 0 desativa o limite.")
        for letter in args[1]:
            if not letter in "0123456789":
                return tr("Use /setidletimeout <0–120>; 0 desativa o limite.")
        var minutes := int(args[1])
        if not game.set_lan_idle_timeout(minutes):
            return tr("Use /setidletimeout <0–120>; 0 desativa o limite.")
        if minutes == 0:
            return tr("Limite de inatividade desativado nesta sessão LAN.")
        return tr("Limite de inatividade: %d min por visitante nesta sessão LAN.") % minutes
    if cmd == "stop" and args.size() == 1:
        return game.stop_lan_session()
    if cmd in ["ban", "banlist", "pardon"] and not moderation:
        return tr("Banimentos só estão disponíveis para o anfitrião de um mundo LAN com convites.")
    if cmd == "banlist" and args.size() == 1:
        var receipts: PackedStringArray = Lan.ban_receipts()
        if receipts.is_empty():
            return tr("Este mundo LAN não tem banimentos.")
        return tr("Banimentos deste mundo LAN: %s.") % ", ".join(receipts)
    if cmd == "pardon" and args.size() == 2:
        match game.pardon_lan_guest(args[1]):
            OK:
                return tr("Banimento %s removido deste mundo LAN.") % args[1]
            ERR_CANT_CREATE:
                return tr("Não foi possível salvar o perdão; o banimento foi mantido.")
            _:
                return tr("Informe um código de banimento exibido em /banlist.")
    if cmd == "list" and args.size() == 1:
        var ids: PackedInt32Array = Lan.active_peer_ids()
        ids.sort()
        if ids.is_empty():
            return tr("Nenhum visitante conectado à LAN.")
        var labels := PackedStringArray()
        for id in ids:
            labels.append(str(id))
        return tr("Visitantes LAN (IDs desta conexão): %s.") % ", ".join(labels)
    if cmd not in ["kick", "ban"] or args.size() != 2 or args[1].is_empty() or args[1].length() > 10:
        return usage
    for letter in args[1]:
        if not letter in "0123456789":
            return usage
    var id := int(args[1])
    if id <= Lan.HOST_ID or id > 2147483647:
        return tr("Informe um ID de visitante exibido em /list.")
    if cmd == "ban":
        var outcome: Dictionary = game.ban_lan_guest(id)
        match outcome.get("error"):
            OK:
                return tr("Visitante %d banido deste mundo LAN · código %s.") % [id, outcome["receipt"]]
            ERR_CANT_CREATE:
                return tr("Não foi possível salvar o banimento; a conexão foi mantida.")
            ERR_OUT_OF_MEMORY:
                return tr("Não há espaço para outro banimento neste mundo LAN.")
            _:
                return tr("Informe um ID de visitante exibido em /list.")
    match game.kick_lan_guest(id):
        OK:
            return tr("Visitante %d desconectado da LAN.") % id
        ERR_CANT_CREATE:
            return tr("A posição do visitante não pôde ser salva; a conexão foi mantida.")
        _:
            return tr("Informe um ID de visitante exibido em /list.")


func _command(text: String, depth: int = 0) -> String:
    if depth == 0:
        _literal_reply = false
        _reply_style = {}
    if game._lan_mode:
        return _lan_chat(text) if depth == 0 and game.lan_chat_allowed() else tr("Comandos de mundo só funcionam no modo solo.")
    if game.hunger_games and not game.spectator:
        return tr("Comandos liberados depois da morte no Hunger Games.")
    var args: PackedStringArray = text.strip_edges().replace("\t", " ").split(" ", false)
    if args.is_empty():
        return tr("Use /help para listar os comandos.")
    var raw := args[0].to_lower().trim_prefix("minecraft:")
    var key := _canonical(raw)
    if not _available(key):
        return tr("Comando indisponível. Use /help.")
    if key in ["scoreboard", "trigger", "execute", "tag"] and game.hunger_games:
        return tr("Placar e execução condicional só funcionam nos mundos solo comuns.")
    match key:
        "jfr":
            return tr("Use /jfr diretamente no chat para registrar quadros.")
        "fetchprofile":
            return tr("Consulta de perfil disponível só digitando o comando em um mundo solo comum.")
        "test":
            return CommandTest.apply(game, args)
        "forceload":
            return CommandForceLoad.apply(game, args, Coordinates.axis)
        "debug":
            return CommandDebug.apply(game, args)
        "perf":
            return CommandPerf.apply(game, args)
        "waypoint":
            return CommandWaypoint.apply(game, args)
        "team":
            return CommandTeam.apply(game, args, text)
        "publish":
            return CommandPublish.apply(game, args, depth)
        "tick":
            return CommandTick.apply(game, args)
        "version":
            if args.size() != 1:
                return _usage(key)
            return tr("%s %s · Godot %s") % [
                ProjectSettings.get_setting("application/config/name", "Cuboterra"),
                ProjectSettings.get_setting("application/config/version", "?"),
                Engine.get_version_info().get("string", "?"),
            ]
        "dialog":
            return game.command_dialog.apply(game, args)
        "particle":
            return CommandParticle.apply(game, args)
        "clone":
            return CommandClone.apply(game, args, _point, _item_id)
        "recipe":
            return CommandRecipe.apply(game, args, _item_id)
        "place":
            return CommandPlace.apply(game, args, _point, _edit_blocked)
        "rotate":
            return CommandRotate.apply(game, args)
        "spectate":
            return CommandSpectate.apply(game, args)
        "stopwatch":
            return CommandStopwatch.apply(game, args)
        "datapack":
            return CommandDataPack.apply(game, args)
        "reload":
            return CommandFunction.reload_bundle(game, args)
        "function":
            return CommandFunction.apply(game, args, _command, _execute_query)
        "return":
            return tr(CommandFunctionReturn.OUTSIDE)
        "loot":
            return CommandLoot.apply(game, args)
        "data":
            return CommandData.apply(game, args)
        "spreadplayers":
            return CommandSpreadPlayers.apply(game, args, Coordinates.axis)
        "schedule":
            if game._command_schedule == null:
                return tr("Comando indisponível. Use /help.")
            return game._command_schedule.apply(game, args)
        "attribute":
            return CommandAttribute.apply(game, args)
        "advancement":
            return CommandAdvancement.apply(game, args)
        "experience":
            if game.experience == null or game.hunger_games or game.player.spectator:
                return tr("Comando indisponível. Use /help.")
            return game.experience.command(args)
        "bossbar":
            return CommandBossbar.apply(game, key + text.strip_edges().substr(args[0].length()))
        "playsound":
            return CommandSound.play(game, args)
        "stopsound":
            return CommandSound.stop(game, args)
        "setworldspawn", "spawnpoint":
            return CommandSpawn.execute(game, key, args)
        "gamerule":
            return CommandGameRules.apply(game, args)
        "ride":
            return preload("res://scripts/systems/command_ride.gd").apply(game, args)
        "worldborder":
            return _worldborder(args)
        "item":
            return CommandItem.apply(game, args, _item_id)
        "summon":
            return CommandSummon.apply(game, args)
        "title":
            return CommandTitle.apply(game, key + text.strip_edges().substr(args[0].length()))
        "tellraw":
            if game.hunger_games or game.player.spectator or not game.started or game._leaving:
                return tr("Comando indisponível. Use /help.")
            var parsed := CommandTellraw.apply(text)
            _literal_reply = parsed.literal
            return parsed.text
        "tag":
            return _tags.command(args, _usage(key))
        "scoreboard":
            return _scoreboard.command(args, game.hud, _usage(key))
        "trigger":
            return _scoreboard.trigger(args, game.hud, _usage(key))
        "execute":
            if depth >= 4:
                return tr("Comandos encadeados demais.")
            if args.size() > 1 and args[1] == "store":
                return _execute_store(args)
            var predicate: Array
            if args.size() >= 3 and args[2] in ["loaded", "block", "biome", "function", "stopwatch"]:
                var condition := _native_execute_condition(args, depth)
                if condition.has("error"):
                    return condition.error
                predicate = condition.tokens
            else:
                predicate = _tags.predicate(args) if args.size() >= 3 and args[2] == "entity" else _scoreboard.predicate(args)
            if predicate.is_empty():
                return _usage(key)
            var end: int = predicate[1]
            if not _valid_execute_tail(args, end):
                return _usage(key)
            if not predicate[0]:
                return tr("Condição não satisfeita.")
            if args.size() == end:
                return tr("Condição satisfeita.")
            # Preserve quoted/multi-space text (for /title, /say, etc.).
            var cursor := 0
            var command_text := text.strip_edges()
            for i in range(end + 1):
                while cursor < command_text.length() and command_text[cursor] in [" ", "\t"]:
                    cursor += 1
                cursor += args[i].length()
            return _command(command_text.substr(cursor), depth + 1)
        "help":
            return _help(args)
        "village":
            return _village() if args.size() == 1 else _usage(key)
        "fillbiome":
            return CommandFillBiome.apply(game, args, _point)
        "locate":
            if args.size() == 3 and args[1].to_lower() == "structure" and args[2].to_lower().trim_prefix("minecraft:") == "village":
                return _village()
            if args.size() == 3 and args[1].to_lower() == "biome":
                return CommandLocateBiome.apply(game, args[2])
            return _usage(key)
        "pos":
            if args.size() != 1:
                return _usage(key)
            var p: Vector3 = game.player.global_position
            return tr("Posição %.1f, %.1f, %.1f · chunk %d, %d") % [p.x, p.y, p.z, floori(p.x) >> 4, floori(p.z) >> 4]
        "time":
            return _time(args, raw == "hora")
        "weather":
            if args.size() == 2:
                var weather := args[1].to_lower()
                var modes := {"clear": "limpo", "drizzle": "leve", "rain": "forte", "thunder": "tempestade", "snow": "neve"}
                var mode: String = modes.get(weather, weather)
                if game.weather.set_from_command(mode):
                    var descriptions := {"limpo": "Limpo", "leve": "Garoa", "forte": "Chuva", "tempestade": "Tempestade", "neve": "Neve"}
                    return tr("Clima: %s.") % tr(descriptions[mode])
            return _usage(key)
        "lightning":
            return _lightning(args)
        "difficulty":
            return _difficulty(args)
        "gamemode":
            return _gamemode(args)
        "defaultgamemode":
            return preload("res://scripts/systems/command_default_gamemode.gd").apply(game, args)
        "give":
            return _give(args)
        "clear":
            return _clear(args)
        "effect":
            return _effect(args)
        "random":
            return _random(args)
        "damage":
            return _damage(args)
        "kill":
            return _kill(args)
        "enchant":
            return CommandEnchant.apply(game, args)
        "setblock", "fill":
            return _build(args, key)
        "teleport":
            return _teleport(args)
        "save":
            var flush := raw == "save-all" and args.size() == 2 and args[1] == "flush"
            if args.size() != 1 and not flush:
                return _usage(key)
            if not game.save_game():
                return tr("Não foi possível salvar o mundo.")
            return tr("Mundo salvo.") if flush else tr("Salvamento solicitado.")
        "save-off", "save-on":
            return game.command_periodic_save(key == "save-on") if args.size() == 1 else _usage(key)
        "seed":
            return tr("Semente: %d") % game.world.seed_value if args.size() == 1 else _usage(key)
        "list":
            return tr("1 jogador neste mundo: você.") if args.size() == 1 else _usage(key)
        "me", "say":
            if args.size() < 2:
                return _usage(key)
            var profile := CommandTeam.presence(game)
            if not profile.is_empty():
                _reply_style = CommandTeam.message(profile, CommandTeam.tail(text, 1),
                    "[" if key == "say" else "* ", "] " if key == "say" else " ")
                _literal_reply = true
                return _reply_style.text
            var message := " ".join(args.slice(1))
            return tr("* Você %s") % message if key == "me" else tr("[Você] %s") % message
    return tr("Comando desconhecido. Use /help.")


func _worldborder(args: PackedStringArray) -> String:
    const KEY := "worldborder"
    if game.hunger_games or game.player.spectator or not game.started or game._leaving:
        return tr("Comando indisponível. Use /help.")
    if args.size() < 2:
        return _usage(KEY)
    match args[1]:
        "get":
            if args.size() == 2:
                return tr("Diâmetro da borda do mundo: %.2f blocos.") % game.command_world_border_get_diameter()
        "set", "add":
            if args.size() != 3 or not args[2].is_valid_float():
                return _usage(KEY)
            var change := float(args[2])
            var previous: float = game.command_world_border_get_diameter()
            var diameter := change + previous if args[1] == "add" else change
            if not is_finite(diameter):
                return tr("O diâmetro da borda deve estar entre 1 e 60.000.000 de blocos.")
            # Um delta zero não ativa a borda num mundo que ainda não a usa.
            if args[1] == "add" and diameter == previous:
                return tr("Diâmetro da borda do mundo: %.2f blocos.") % previous
            if not game.command_world_border_set_diameter(diameter):
                return tr("O diâmetro da borda deve estar entre 1 e 60.000.000 de blocos.")
            return tr("Diâmetro da borda do mundo: %.2f blocos.") % game.command_world_border_get_diameter()
        "center":
            if args.size() != 4:
                return _usage(KEY)
            var p: Vector3 = game.player.global_position
            var x := Coordinates.axis(args[2], p.x)
            var z := Coordinates.axis(args[3], p.z)
            const CENTER_LIMIT := 29999984.0
            if not is_finite(x) or not is_finite(z) or absf(x) > CENTER_LIMIT or absf(z) > CENTER_LIMIT:
                return tr("O centro da borda exige coordenadas X/Z válidas entre −29.999.984 e 29.999.984.")
            var center := Vector2(x, z)
            if not game.command_world_border_set_center(center):
                return tr("O centro da borda exige coordenadas X/Z válidas entre −29.999.984 e 29.999.984.")
            return tr("Centro da borda do mundo: X %.2f · Z %.2f.") % [center.x, center.y]
    return _usage(KEY)


func _village() -> String:
    var village: Dictionary = preload("res://scripts/voxel/villages.gd").plan(game.world.generator, Vector2i.ZERO)
    if village.is_empty():
        return tr("Este mundo não tem vila inicial. Experimente um mundo novo.")
    var plaza: Vector3i = village.center
    return tr("Praça da vila inicial · X %d, Y %d, Z %d · %d moradores") % [plaza.x, plaza.y, plaza.z, village.population]


func _lightning(args: PackedStringArray) -> String:
    var p: Vector3 = game.player.global_position
    var x: int = floori(p.x)
    var z: int = floori(p.z)
    if args.size() == 3 and args[1].is_valid_int() and args[2].is_valid_int():
        x = int(args[1])
        z = int(args[2])
    elif args.size() != 1:
        return _usage("lightning")
    if absi(x) > 1000000 or absi(z) > 1000000 or game.world.column_top(x, z) < 1:
        return tr("Coluna fora da área carregada.")
    var guardian: bool = game.weather.strike_column(x, z)
    return tr("O raio despertou um guardião de neve.") if guardian else tr("Raio lançado.")


func _difficulty(args: PackedStringArray) -> String:
    if args.size() == 1:
        return tr("Dificuldade: %s.") % tr(Ids.DIFFICULTY_NAMES[game.difficulty])
    if args.size() == 2:
        var name_key: String = args[1].to_lower().replace("í", "i").replace("á", "a")
        var levels := {"peaceful": 0, "easy": 1, "normal": 2, "challenging": 3, "hard": 4,
            "pacifico": 0, "facil": 1, "complicado": 3, "dificil": 4}
        if levels.has(name_key):
            var level: int = levels[name_key]
            game.set_difficulty(level)
            return tr("Dificuldade: %s.") % tr(Ids.DIFFICULTY_NAMES[level])
    return _usage("difficulty")


func _gamemode(args: PackedStringArray) -> String:
    if game.hunger_games:
        return tr("O modo Hunger Games mantém a condição de espectador.")
    if args.size() < 2 or args.size() > 3 or (args.size() == 3 and args[2] != "@s"):
        return _usage("gamemode")
    match args[1].to_lower():
        "criativo", "creative":
            return game.command_change_mode(Ids.MODE_CREATIVE)
        "sobrevivencia", "sobrevivência", "survival":
            return game.command_change_mode(Ids.MODE_SURVIVAL)
        "espectador", "spectator":
            return game.command_change_mode(Ids.MODE_SPECTATOR)
        _:
            return _usage("gamemode")


func _available(command: String) -> bool:
    if command == "jfr":
        return CommandJfr.available(game)
    if command == "fetchprofile":
        return is_instance_valid(game) and is_instance_valid(game.stats) and CommandFunction.can_run(game)
    if command == "reload":
        return CommandFunction.can_run(game)
    if command == "publish":
        return CommandPublish.available(game)
    return not game.solo_spectator or command in SPECTATOR_COMMANDS or (command in ["gamemode", "spectate"] and game.command_spectator)

func _valid_execute_tail(args: PackedStringArray, end: int) -> bool:
    return args.size() == end or (args.size() >= end + 2 and args[end] == "run")


func _native_execute_condition(args: PackedStringArray, depth: int) -> Dictionary:
    var kind := args[2]
    var ending: int = {"function": 4, "stopwatch": 5, "loaded": 6, "block": 7, "biome": 7}[kind]
    # Check the continuation before invoking a function that might have a side effect.
    if args[1] not in ["if", "unless"] or not _valid_execute_tail(args, ending):
        return {"error": _usage("execute")}
    var matched := false
    if kind == "function":
        if not CommandFunction.can_run(game):
            return {"error": tr("Comando indisponível. Use /help.")}
        if not CommandDataPack.routines_enabled(game.meta):
            return {"error": tr(CommandDataPack.DISABLED)}
        if not CommandFunction.has_function(args[3]):
            return {"error": tr("Função desconhecida. Veja /help function.")}
        var run_command := func(step: String) -> String: return _command(step, depth + 1)
        var outcome := CommandFunction.run_outcome(game, args[3], run_command, _execute_query)
        matched = outcome.has_return and outcome.success and outcome.value != 0
    elif kind == "stopwatch":
        var elapsed: Variant = CommandStopwatch.elapsed_seconds(game, args[3])
        if elapsed == null:
            return {"error": tr("Cronômetro %s não existe.") % args[3]}
        var bounds := _time_condition_range(args[4])
        if bounds.is_empty():
            return {"error": _usage("execute")}
        matched = float(elapsed) >= bounds[0] and float(elapsed) <= bounds[1]
    else:
        var at := _point(args, 3, game.player.global_position)
        if not at.is_finite() or absf(at.x) > 1000000.0 or absf(at.z) > 1000000.0 or at.y < 0.0 or at.y >= 128.0:
            return {"error": tr("Coordenadas inválidas para a condição.")}
        var cell := Vector3i(at.floor())
        var loaded: bool = game.world.is_simulation_active(cell.x, cell.z)
        if kind == "loaded":
            matched = loaded
        elif not loaded:
            return {"error": tr("A condição exige uma coluna carregada na área de simulação.")}
        elif kind == "block":
            var block := _item_id(args[6])
            if not BlockDB.is_valid(block) or (block == Ids.AIR and _registry_id(args[6]) not in ["air", "0"]):
                return {"error": _usage("execute")}
            matched = game.world.get_block(cell.x, cell.y, cell.z) == block
        else:
            var biome := CommandLocateBiome.resolve(args[6].to_lower())
            if biome < 0:
                return {"error": tr("Bioma desconhecido. Veja /help locate.")}
            matched = game.world.get_biome(cell.x, cell.z) == biome
    return {"tokens": [matched if args[1] == "if" else not matched, ending]}


func _time_condition_range(raw: String) -> PackedFloat64Array:
    if raw.length() > 48:
        return []
    var parts := raw.split("..", true)
    if parts.size() not in [1, 2] or raw == "..":
        return []
    for word: String in parts:
        if word.is_empty() and parts.size() == 2:
            continue
        if not word.is_valid_float() or not is_finite(float(word)) or absf(float(word)) > CommandStopwatch.MAX_VALUE:
            return []
    if parts.size() == 1:
        return PackedFloat64Array([float(parts[0]), float(parts[0])])
    var lo := -INF if parts[0].is_empty() else float(parts[0])
    var hi := INF if parts[1].is_empty() else float(parts[1])
    return PackedFloat64Array([lo, hi]) if lo <= hi else PackedFloat64Array()


func _daytime_ticks() -> int:
    return game.sky.daytime_ticks()


func _game_time_ticks() -> int:
    return posmod(floori(float(game.play_time) * 20.0), 2147483647)


# An empty result means unsupported syntax; a recognized failing query is {result:0, success:0}.
func _execute_query(args: PackedStringArray) -> Dictionary[String, int]:
    if args.is_empty():
        return {}
    var raw := args[0].to_lower().trim_prefix("minecraft:")
    var key := _canonical(raw)
    var value: Variant = null
    match key:
        "scoreboard":
            if args.size() != 5 or args[1] != "players" or args[2] != "get" or not _scoreboard.valid_holder(args[3]):
                return {}
            value = _scoreboard.query_score(args[3], args[4])
        "time":
            if args.size() != 3 or raw == "hora" or args[1].to_lower() != "query":
                return {}
            match args[2].to_lower():
                "daytime": value = _daytime_ticks()
                "day": value = game.sky.calendar_day
                "gametime": value = _game_time_ticks()
                _: return {}
        "experience":
            if game.experience == null or args.size() != 4 or args[1] != "query":
                return {}
            value = game.experience.query_value(args[2], args[3])
            if value == null:
                return {}
        _:
            return {}
    return {"result": int(value) if value != null else 0, "success": int(value != null)}


func _execute_store(args: PackedStringArray) -> String:
    if not game.started or game._leaving or game.player.spectator or game.stats.dead:
        return tr("Comando indisponível. Use /help.")
    if args.size() < 8 or args[2] not in ["result", "success"] or args[3] != "score" or args[6] != "run":
        return _usage("execute")
    var nested := args.slice(7)
    var usage := _usage("execute")
    if nested.size() == 2 and _canonical(nested[0]) == "function":
        var error: String = _scoreboard.store_error(args[4], args[5], usage)
        if not error.is_empty():
            return error
        var routine := CommandFunction.run_outcome(game, nested[1], _command, _execute_query)
        if not routine.has_return:
            return routine.text
        var value := routine.value if args[2] == "result" else int(routine.success)
        return _scoreboard.store_score(args[4], args[5], value, game.hud, usage)
    var outcome := _execute_query(nested)
    if outcome.is_empty():
        return tr("Armazene apenas consultas de placar, horário, experiência ou rotinas internas.")
    return _scoreboard.store_score(args[4], args[5], outcome[args[2]], game.hud, usage)


func _time(args: PackedStringArray, legacy: bool) -> String:
    if args.size() == 2:
        # /hora e /time no formato anterior aceitam horas, não ticks.
        var value := args[1].to_lower()
        if value == "dia":
            value = "12"
        elif value == "noite":
            value = "0"
        if value.is_valid_int() and int(value) >= 0 and int(value) < 24:
            game.sky.time_of_day = float(int(value)) / 24.0
            return tr("Hora ajustada para %s.") % game.sky.clock_text()
    if args.size() == 3 and not legacy:
        var action := args[1].to_lower()
        var value := args[2].to_lower()
        if action == "query":
            match value:
                "daytime":
                    return tr("Hora do mundo: %d ticks (%s).") % [_daytime_ticks(), game.sky.clock_text()]
                "day":
                    return tr("Dia do mundo: %d.") % int(game.sky.calendar_day)
                "gametime":
                    return tr("Tempo jogado neste mundo: %d ticks.") % _game_time_ticks()
                _:
                    return _usage("time")
        var presets := {"day": 1000, "noon": 6000, "night": 13000, "midnight": 18000}
        var ticks := int(presets[value]) if action == "set" and presets.has(value) else (int(value) if value.is_valid_int() else -1)
        if ticks >= 0 and ticks <= 2147483647:
            if action == "set":
                game.sky.set_calendar_ticks(ticks)
                return tr("Hora ajustada para %s.") % game.sky.clock_text()
            if action == "add":
                game.sky.add_time_ticks(ticks)
                return tr("Hora ajustada para %s.") % game.sky.clock_text()
    return _usage("time")


func _give(args: PackedStringArray) -> String:
    var start := 2 if args.size() > 1 and args[1] == "@s" else 1
    if args.size() < start + 1 or args.size() > start + 2:
        return _usage("give")
    var id := _item_id(args[start])
    if args.size() == start + 2 and not args[start + 1].is_valid_int():
        return tr("A quantidade deve ser um número inteiro.")
    var count := int(args[start + 1]) if args.size() == start + 2 else 1
    if not ItemDB.is_valid(id) or count < 1 or count > 64:
        return tr("Item inválido ou quantidade fora de 1 a 64.")
    var remaining: int = game.inventory.add_item(id, count)
    return tr("%d de %d adicionado(s): %s.") % [count - remaining, count, tr(ItemDB.item_name(id))]


func _item_id(raw: String) -> int:
    var token := raw.to_lower().trim_prefix("minecraft:").trim_prefix("cuboterra:")
    return int(token) if token.is_valid_int() else int(ITEM_IDS.get(token, 0))


func _registry_id(token: String) -> String:
    return token.to_lower().trim_prefix("minecraft:").trim_prefix("cuboterra:")


func _effect(args: PackedStringArray) -> String:
    if args.size() < 3 or args[2] != "@s":
        return _usage("effect")
    if args[1] == "clear":
        if args.size() > 4:
            return _usage("effect")
        var id := _registry_id(args[3]) if args.size() == 4 else ""
        if args.size() == 4 and id not in PlayerStats.EFFECTS:
            return tr("Efeito desconhecido. Use /help effect.")
        return tr("Efeitos removidos.") if game.stats.clear_effect(id) else tr("Nenhum efeito correspondente estava ativo.")
    if args[1] != "give" or args.size() < 4 or args.size() > 6:
        return _usage("effect")
    var id := _registry_id(args[3])
    if id not in PlayerStats.EFFECTS:
        return tr("Efeito desconhecido. Use /help effect.")
    if (args.size() >= 5 and not args[4].is_valid_int()) or (args.size() >= 6 and not args[5].is_valid_int()):
        return tr("Use 1 a 3600 segundos e amplificador de 0 a 4.")
    var seconds := int(args[4]) if args.size() >= 5 else 30
    var amplifier := int(args[5]) if args.size() >= 6 else 0
    if (seconds < PlayerStats.EFFECT_MIN_SECONDS or seconds > PlayerStats.EFFECT_MAX_SECONDS
            or amplifier < 0 or amplifier > PlayerStats.EFFECT_MAX_AMPLIFIER):
        return tr("Use 1 a 3600 segundos e amplificador de 0 a 4.")
    if not game.stats.give_effect(id, float(seconds), amplifier):
        return tr("Não foi possível aplicar o efeito.")
    var name_text := tr(EFFECT_NAMES.get(id, id))
    if id in PlayerStats.INSTANT_EFFECTS:
        return tr("Efeito aplicado: %s %d.") % [name_text, amplifier + 1]
    return tr("Efeito aplicado: %s %d por %d s.") % [name_text, amplifier + 1, seconds]


func _random(args: PackedStringArray) -> String:
    if args.size() != 3 or args[1] not in ["value", "roll"]:
        return _usage("random")
    var ends := args[2].split("..", true)
    if ends.size() > 2 or not ends[0].is_valid_int() or not ends[-1].is_valid_int():
        return _usage("random")
    var lower := int(ends[0])
    var upper := int(ends[-1])
    if lower < -RANDOM_BOUND or upper > RANDOM_BOUND or lower > upper:
        return tr("Use um intervalo crescente entre −%d e %d.") % [RANDOM_BOUND, RANDOM_BOUND]
    var result := _command_rng.randi_range(lower, upper)
    if args[1] == "roll":
        return tr("Você sorteou %d (%d–%d).") % [result, lower, upper]
    return tr("Valor aleatório: %d.") % result


func _damage(args: PackedStringArray) -> String:
    if args.size() < 3 or args.size() > 4 or args[1] != "@s" or not args[2].is_valid_float():
        return _usage("damage")
    if args.size() == 4 and _registry_id(args[3]) != "generic":
        return _usage("damage")
    if game.spectator:
        return tr("Comando indisponível. Use /help.")
    var amount := float(args[2])
    if not is_finite(amount) or amount <= 0.0 or amount > MAX_COMMAND_DAMAGE:
        return tr("O dano deve ser maior que 0 e no máximo %d.") % int(MAX_COMMAND_DAMAGE)
    var health_before: float = game.stats.health
    if not game.stats.damage(amount):
        return tr("Nenhum dano foi aplicado.")
    return tr("Dano recebido: %.2f.") % (health_before - float(game.stats.health))


func _kill(args: PackedStringArray) -> String:
    if args.size() > 2 or (args.size() == 2 and args[1] != "@s"):
        return _usage("kill")
    if game.spectator:
        return tr("Comando indisponível. Use /help.")
    return tr("Você morreu.") if game.stats.kill() else tr("Você já está morto.")


func _clear(args: PackedStringArray) -> String:
    var first := 2 if args.size() > 1 and args[1] == "@s" else 1
    if args.size() > first + 2:
        return _usage("clear")
    var item_id := -1 if args.size() == first else _item_id(args[first])
    if args.size() > first and not ItemDB.is_valid(item_id):
        return tr("Item inválido.")
    var limit := 2147483647
    if args.size() == first + 2:
        if not args[first + 1].is_valid_int() or int(args[first + 1]) < 0 or int(args[first + 1]) > limit:
            return _usage("clear")
        limit = int(args[first + 1])
    var slots: Array = game.inventory.slots
    var total := 0
    for i in range(slots.size()):
        var stack = slots[i]
        if stack == null or (item_id != -1 and stack.id != item_id):
            continue
        if limit == 0:
            total += stack.count
        else:
            var n: int = mini(stack.count, limit - total)
            total += n
            stack.count -= n
            if stack.count == 0:
                slots[i] = null
            if total == limit:
                break
    if limit == 0:
        return tr("Itens correspondentes: %d.") % total
    if total > 0:
        game.inventory.changed.emit()
    return tr("Itens removidos: %d.") % total


func _build(args: PackedStringArray, key: String) -> String:
    if not game.creative or game.hunger_games:
        return tr("Construção por comando só funciona no Criativo solo.")
    var item_at := 4 if key == "setblock" else 7
    if args.size() < item_at + 1 or args.size() > item_at + 2:
        return _usage(key)
    var mode := args[item_at + 1].to_lower() if args.size() == item_at + 2 else "keep"
    if mode != "keep" and (key != "fill" or mode != "outline"):
        return _usage(key)
    var id := _item_id(args[item_at])
    if id not in BUILD_BLOCKS:
        return tr("Use um bloco de construção simples: %s.") % "dirt, stone, cobblestone, oak_log, oak_planks, polished_stone, bricks, glass, concrete"
    var origin: Vector3 = game.player.global_position.floor()
    var a := _point(args, 1, origin)
    var b := _point(args, 4, origin) if key == "fill" else a
    if not _build_coordinate_valid(a) or not _build_coordinate_valid(b):
        return tr("Coordenadas fora do limite de construção.")
    var lower := Vector3i(a.min(b).floor())
    var upper := Vector3i(a.max(b).floor())
    var span := upper - lower + Vector3i.ONE
    if span.x * span.y * span.z > MAX_FILL_CELLS:
        return tr("O limite por comando é %d blocos.") % MAX_FILL_CELLS
    # Pré-valida todas as células que serão realmente escritas.
    var cells: Array[Vector3i] = []
    for x in range(lower.x, upper.x + 1):
        for z in range(lower.z, upper.z + 1):
            if not game.world.is_simulation_active(x, z) or lower.y <= game.world.column_top(x, z):
                return tr("Área não carregada, ocupada ou sem acesso ao céu.")
            for y in range(lower.y, upper.y + 1):
                if mode == "outline" and x > lower.x and x < upper.x and y > lower.y and y < upper.y and z > lower.z and z < upper.z:
                    continue
                var cell := Vector3i(x, y, z)
                if not _can_edit_air(cell):
                    return tr("Área não carregada, ocupada ou sem acesso ao céu.")
                cells.append(cell)
    var written: Array[Vector3i] = []
    for cell: Vector3i in cells:
        if not _can_edit_air(cell) or not game.world.set_block(cell.x, cell.y, cell.z, id):
            # A signal may modify the terrain between two writes. Do not
            # overwrite that new block or leave a partially filled region.
            for j in range(written.size() - 1, -1, -1):
                var undo := written[j]
                if game.world.get_block(undo.x, undo.y, undo.z) == id and not _edit_blocked(undo):
                    game.world.set_block(undo.x, undo.y, undo.z, Ids.AIR)
            return tr("A construção foi interrompida por uma alteração no terreno.")
        written.append(cell)
    return tr("Blocos colocados: %d.") % written.size()


func _can_edit_air(cell: Vector3i) -> bool:
    return not _edit_blocked(cell) and game.world.get_block(cell.x, cell.y, cell.z) == Ids.AIR


func _edit_blocked(cell: Vector3i) -> bool:
    return (not game.world.is_simulation_active(cell.x, cell.z)
        or game.world.mine_barriers.has(cell)
        or game.industrial_actor_blocked(cell)
        or (is_instance_valid(game.railway) and game.railway._tracks.has(cell))
        or (is_instance_valid(game.industry) and game.industry.kit_at(cell) != 0))


func _point(args: PackedStringArray, start: int, origin: Vector3) -> Vector3:
    return Vector3(Coordinates.axis(args[start], origin.x), Coordinates.axis(args[start + 1], origin.y), Coordinates.axis(args[start + 2], origin.z))


func _build_coordinate_valid(point: Vector3) -> bool:
    return point.is_finite() and absf(point.x) <= 1000000.0 and absf(point.z) <= 1000000.0 and point.y >= 1.0 and point.y < 127.0


func _teleport(args: PackedStringArray) -> String:
    var start := 2 if args.size() > 1 and args[1] == "@s" else 1
    if args.size() != start + 3:
        return _usage("teleport")
    var origin: Vector3 = game.player.global_position
    var p := _point(args, start, origin)
    if not p.is_finite() or absf(p.x) > 1000000.0 or absf(p.z) > 1000000.0 or p.y < 1.0 or p.y > 255.0:
        return tr("Coordenadas fora do limite de teleporte.")
    if game.world.get_block(floori(p.x), 1, floori(p.z)) < 0 or game.player.body.overlaps(game.world, p):
        return tr("Destino bloqueado ou fora da área carregada.")
    game.player.teleport(p)
    return tr("Teleportado para %.1f, %.1f, %.1f.") % [p.x, p.y, p.z]
