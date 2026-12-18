extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Scoreboard = preload("res://scripts/systems/command_scoreboard.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)

func _load(id: String) -> Node:
    if not root.get_node("Game").start_world(id):
        return null
    var deadline := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < deadline:
        await process_frame
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            current_scene.set_gameplay(false)
            return current_scene
    return null

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var id: String = root.get_node("SaveManager").create_world("QA Scoreboard", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _load(id)
    if game == null:
        quit(2)
        return
    var chat = game.chat
    _check("/scoreboard" in chat._command("help") and "/execute" in chat._command("help"), "help anuncia sistemas")
    chat.open("")
    chat.input.text = "/scoreboard objectives add runs dummy Tour"
    chat.input.text_submitted.emit(chat.input.text)
    chat._command("scoreboard objectives add gate trigger")
    chat._command("scoreboard objectives add runs trigger overwritten")
    var state: Dictionary = game.meta[Scoreboard.SAVE_KEY]
    _check(state.objectives.runs.title == "Tour" and state.objectives.runs.criteria == "dummy", "submissão real no chat; duplicata não altera o objetivo")
    chat._command("scoreboard players set @s runs -3")
    chat._command("scoreboard players add @s runs 10")
    chat._command("scoreboard players set #hidden runs 2")
    chat._command("scoreboard objectives setdisplay sidebar runs")
    var panel: Control = game.hud.get_node("CommandScoreboard")
    _check(panel.visible and "Tour" in panel.get_child(0).text and "7" in panel.get_child(0).text and "#hidden" not in panel.get_child(0).text,
        "painel real exibe resultado, esconde variável # e atualiza por evento")
    chat._command("scoreboard objectives modify runs displayname Cave Run")
    _check("Cave Run" in panel.get_child(0).text, "nome do painel atualizado")
    chat._command("scoreboard players operation @s runs /= #hidden runs")
    _check(state.objectives.runs.scores["@s"] == 3, "operação com dois titulares")
    chat._command("scoreboard players operation @s runs /= missing runs")
    _check(not state.objectives.runs.scores.has("missing") and state.objectives.runs.scores["@s"] == 3, "divisão inválida não muda placar")
    chat._command("scoreboard players set big runs 2147483647")
    chat._command("scoreboard players add big runs 1")
    _check(state.objectives.runs.scores.big == -2147483648, "overflow preserva 32 bits")
    chat._command("scoreboard players operation big runs >< #hidden runs")
    _check(state.objectives.runs.scores.big == 2 and state.objectives.runs.scores["#hidden"] == -2147483648, "troca altera ambos")
    chat._command("trigger gate")
    _check(not state.objectives.gate.scores.has("@s"), "trigger bloqueado antes de enable")
    chat._command("scoreboard players enable @s gate")
    chat._command("trigger gate set -5")
    chat._command("trigger gate add 99")
    _check(state.objectives.gate.scores["@s"] == -5 and not state.objectives.gate.enabled.has("@s"), "trigger só consome uma autorização")
    chat._command("scoreboard players enable @s gate")
    var apples: int = game.inventory.count_of(Ids.APPLE)
    chat._command("execute if score @s runs matches 3.. run give @s apple 2")
    chat._command("execute unless score @s runs = big runs run give @s apple 1")
    chat._command("execute if score @s runs <= big runs run give @s apple 1")
    chat._command("execute if score @s runs matches 5..1 run give @s apple 1")
    chat._command("execute if score @s runs matches 3 blabla give @s apple 1")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 3, "execute positivo, unless por comparação e rejeição sem dar item")
    chat._command("execute unless score @s typo matches 0 run give @s apple 1")
    chat._command("execute unless score @s runs = @s typo run give @s apple 1")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 3, "objetivo inexistente não passa em unless")
    var step := "execute if score @s runs matches 3 run "
    chat._command(step.repeat(5) + "give @s apple 1")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 3, "execução encadeada tem limite e respeita o comando final")
    game._lan_mode = true
    chat._command("scoreboard players set @s runs 99")
    chat._command(step + "give @s apple 1")
    game._lan_mode = false
    game.solo_spectator = true
    chat._command("trigger gate")
    game.solo_spectator = false
    _check(state.objectives.runs.scores["@s"] == 3 and state.objectives.gate.scores["@s"] == -5
        and game.inventory.count_of(Ids.APPLE) == apples + 3, "LAN e espectador sem bypass")
    chat._command("tag @s add orchard")
    chat._command("tag @s[tag=!orchard] add incorrect")
    chat._command("execute if entity @a[tag=orchard,tag=!incorrect] run give @s apple 1")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 4 and "orchard" in chat._command("tag @s list"), "tags e seletor condicional operam no jogador")
    chat._command("execute unless entity @a[type=player] run give @s apple 1")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 4, "filtro não suportado rejeitado sem executar")
    _check(game.save_game(), "save do mundo publica placar")
    root.get_node("Game").return_to_menu()
    await process_frame
    await process_frame
    game = await _load(id)
    if game == null:
        quit(2)
        return
    chat = game.chat
    state = game.meta[Scoreboard.SAVE_KEY]
    _check(state.objectives.runs.scores["@s"] == 3 and game.hud.get_node("CommandScoreboard").visible, "placar e sidebar reabrem")
    _check("orchard" in chat._command("tag @s list"), "tag reabre no mesmo mundo")
    chat._command("tag @s remove orchard")
    _check(not "orchard" in chat._command("tag @s list"), "tag removida do seletor")
    chat._command("trigger gate")
    _check(state.objectives.gate.scores["@s"] == -4, "autorização trigger também persiste")
    chat._command("scoreboard players reset big")
    _check(not state.objectives.runs.scores.has("big"), "reset remove titular")
    chat._command("scoreboard objectives remove runs")
    _check(not game.hud.get_node("CommandScoreboard").visible and not state.objectives.has("runs"), "remoção de objetivo desliga painel")
    for i in range(40):
        chat._command("scoreboard objectives add test%d dummy" % i)
    _check(state.objectives.size() == 32, "objetivos são limitados")
    for i in range(66):
        chat._command("scoreboard players set name%d test0 %d" % [i, i])
    _check(state.objectives.test0.scores.size() == 64, "titulares são limitados")
    chat._command("scoreboard players operation name0 test0 = absent test0")
    _check(state.objectives.test0.scores.size() == 64 and state.objectives.test0.scores.name0 == 0, "operação não materializa titular além do limite")
    print("SCOREBOARD COMMAND: %d/%d" % [checks - failures, checks])
    quit(int(failures != 0))
