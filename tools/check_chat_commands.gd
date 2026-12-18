extends SceneTree
## Verifica comandos reais em um mundo descartável. Nunca usa saves pessoais.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var id: String = root.get_node("SaveManager").create_world("QA chat commands", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var timeout := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < timeout:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            break
        await process_frame
    var game := current_scene
    if not is_instance_valid(game) or game.scene_file_path != "res://scenes/game_world.tscn" or not game.get("started"):
        quit(2)
        return
    var chat = game.chat
    game.set_gameplay(false)
    _check("/time" in chat._command("help") and "/give" in chat._command("help"), "help lista apenas comandos reais")
    _check("/tp" in chat._command("help teleport") and "/tp" in chat._command("ajuda tp"), "help por comando e alias histórico")
    chat.open("/wea")
    var tab := InputEventKey.new()
    tab.pressed = true
    tab.physical_keycode = KEY_TAB
    _check(chat.handle_key(tab) and chat.input.text == "/weather ", "Tab completa um prefixo inequívoco")
    chat._submit("/help")
    _check(chat.visible and chat._log.text.contains("/weather"), "ajuda longa continua visível no chat rolável")
    chat.close()

    chat._command("gamemode creative @s")
    _check(game.creative and game.player.creative and game.meta.mode == Ids.MODE_CREATIVE, "gamemode creative altera estado real")
    chat._command("modo sobrevivência")
    _check(not game.creative and not game.player.creative, "modo sobrevivência antigo preservado")
    chat._command("gamemode creative @a")
    _check(not game.creative, "gamemode rejeita seletores não suportados")
    chat._command("difficulty hard")
    _check(game.difficulty == 4 and chat._command("difficulty").contains(String(TranslationServer.translate("Difícil"))), "difficulty inglês altera e consulta dificuldade")
    chat._command("dificuldade pacífico")
    _check(game.difficulty == 0, "dificuldade antiga preservada")

    chat._command("time set noon")
    _check(is_equal_approx(game.sky.time_of_day, 0.5) and "6000" in chat._command("time query daytime"), "time set noon e query no relógio mundial")
    chat._command("time add 6000")
    _check(is_equal_approx(game.sky.time_of_day, 0.75), "time add modifica ticks do relógio")
    chat._command("hora noite")
    _check(is_zero_approx(game.sky.time_of_day), "hora noite antiga preservada")
    chat._command("time set -1")
    _check(is_zero_approx(game.sky.time_of_day), "tempo inválido não altera o estado")
    chat._command("weather thunder")
    _check(game.weather.kind == game.weather.Kind.STORM, "weather thunder ajusta tempestade real")
    chat._command("clima limpo")
    _check(game.weather.kind == game.weather.Kind.CLEAR, "clima limpo antigo preservado")

    var apples: int = game.inventory.count_of(Ids.APPLE)
    chat._command("give @s minecraft:apple 3")
    chat._command("dar %d 2" % Ids.APPLE)
    chat._command("give @a apple 2")
    chat._command("give @s apple 65")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 5, "give aceita nome/ID e rejeita alvo ou quantidade inválidos")

    var origin: Vector3 = game.player.global_position
    chat._command("tp @s ~ ~20 ~")
    _check(game.player.global_position.is_equal_approx(origin + Vector3.UP * 20), "teleporte relativo respeita o ponto atual")
    var destination: Vector3 = game.player.global_position
    chat._command("teleport 900000 80 900000")
    chat._command("tp @s ~1x ~ ~")
    _check(game.player.global_position.is_equal_approx(destination), "teleporte rejeita área descarregada ou número inválido")
    _check("1557406479" in chat._command("seed") and "1" in chat._command("list"), "seed e jogadores do mundo local")
    _check("hello world" in chat._command("say hello world") and "waves" in chat._command("me waves"), "say e me retornam mensagens locais")
    _check(chat._command("vila") == chat._command("locate structure village"), "locate compartilha a descoberta da vila inicial")

    game.solo_spectator = true
    chat._command("give @s apple 2")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 5 and not "/give" in chat._command("help"), "espectador solo não ganha privilégios")
    game.solo_spectator = false
    game.hunger_games = true
    game.spectator = false
    chat._command("gamemode creative")
    _check(not game.creative, "Hunger Games vivo bloqueia os comandos")
    game.hunger_games = false
    game._lan_mode = true
    chat._command("give @s apple 2")
    _check(game.inventory.count_of(Ids.APPLE) == apples + 5, "LAN permanece sem comandos de mundo")
    game._lan_mode = false

    var count_before: int = game.inventory.count_of(Ids.APPLE)
    _check(str(count_before) in chat._command("clear @s apple 0") and game.inventory.count_of(Ids.APPLE) == count_before, "clear com zero só consulta")
    chat._command("clear @s apple 2")
    _check(game.inventory.count_of(Ids.APPLE) == count_before - 2, "clear filtra o tipo e remove quantidade limitada")
    _check(game.inventory.slots.size() == game.inventory.EQUIPPED_SIZE, "clear preserva os espaços do inventário")

    var x := floori(origin.x) + 3
    var z := floori(origin.z)
    var y := maxi(game.world.column_top(x, z), game.world.column_top(x + 1, z)) + 4
    var one := "setblock %d %d %d stone" % [x, y, z]
    chat._command(one)
    _check(game.world.get_block(x, y, z) == Ids.AIR, "construção por comando bloqueada no Sobrevivência")
    chat._command("gamemode creative")
    chat._command(one + " keep")
    _check(game.world.get_block(x, y, z) == Ids.STONE, "setblock constrói no ar carregado")
    chat._command("setblock %d %d %d glass" % [x, y, z])
    _check(game.world.get_block(x, y, z) == Ids.STONE, "setblock não substitui blocos existentes")
    chat._command("fill %d %d %d %d %d %d glass" % [x + 1, y, z, x, y, z])
    _check(game.world.get_block(x + 1, y, z) == Ids.AIR, "fill inválido não edita parcialmente")
    chat._command("fill %d %d %d %d %d %d glass" % [x + 1, y + 1, z, x, y + 1, z])
    _check(game.world.get_block(x, y + 1, z) == Ids.GLASS and game.world.get_block(x + 1, y + 1, z) == Ids.GLASS, "fill aceita cantos invertidos e coloca todo o lote")
    chat._command("setblock %d %d %d furnace" % [x, y + 2, z])
    _check(game.world.get_block(x, y + 2, z) == Ids.AIR, "construção não cria estações por fora do ciclo normal")
    var guard := Vector3i(x, y + 2, z)
    game.world.set_mine_barrier(guard, true)
    chat._command("fill %d %d %d %d %d %d glass" % [x, y + 2, z, x + 1, y + 2, z])
    game.world.set_mine_barrier(guard, false)
    _check(game.world.get_block(x, y + 2, z) == Ids.AIR and game.world.get_block(x + 1, y + 2, z) == Ids.AIR,
        "barreira de encontro bloqueia o lote inteiro")
    chat._command("fill 0 120 0 10 121 10 stone")
    _check(game.world.get_block(0, 120, 0) == Ids.AIR, "volume acima de 128 não é aplicado")
    _check(game.world.get_block(x, y + 2, z) == Ids.AIR and game.world.get_block(50000, 90, 50000) == -1,
        "a checagem não carrega terreno extra")
    chat._command("setblock 50000 90 50000 stone")
    _check(game.world.get_block(50000, 90, 50000) == -1, "setblock rejeita área descarregada")
    var p := Vector3i(game.player.global_position.floor())
    chat._command("setblock %d %d %d glass" % [p.x, p.y, p.z])
    _check(game.world.get_block(p.x, p.y, p.z) == Ids.AIR, "setblock não coloca bloco no corpo do jogador")
    chat._command("gamemode survival")

    _check("/enchant" in chat._command("help") and "/effect" in chat._command("help"), "encantamento e efeito têm ajuda real")
    var held: int = game.interaction.active_slot()
    var armour := Stack.new(Ids.ARMOR_FIRST, 1, 7)
    game.inventory.slots[held] = armour
    chat._command("enchant @s minecraft:protection 3")
    _check(armour.protection == 3 and armour.durability == 7 and game.inventory.slots[held] == armour, "enchant altera a armadura em uso sem recriar a pilha")
    chat._command("enchant @s protection 1")
    chat._command("enchant @s protection 5")
    chat._command("enchant @s sharpness 4")
    chat._command("enchant @a protection 4")
    _check(armour.protection == 3, "enchant não reduz nem aplica nível, alvo ou tipo inválido")
    game.inventory.slots[held] = Stack.new(Ids.APPLE, 1)
    chat._command("enchant @s protection 1")
    _check(game.inventory.slots[held].protection == 0, "enchant não encanta itens incompatíveis")

    chat._command("effect give @s minecraft:speed 30 1")
    _check(game.stats.effect_level("speed") == 1, "effect give aplica amplificador ao estado real")
    chat._command("effect give @a slowness 10 0")
    chat._command("effect give @s slowness 3601 0")
    chat._command("effect give @s slowness 10 5")
    _check(game.stats.effect_level("slowness") == -1, "effect rejeita alvo, tempo e amplificador fora do limite")
    chat._command("effect give @s water_breathing")
    chat._command("effect clear @s minecraft:speed")
    _check(game.stats.effect_level("speed") == -1 and game.stats.effect_level("water_breathing") == 0, "effect clear remove só o efeito escolhido")
    chat._command("effect clear @s")
    _check(game.stats.effect_level("water_breathing") == -1, "effect clear sem nome limpa os efeitos de comando")
    game.stats.health = 8.0
    chat._command("effect give @s instant_health")
    _check(game.stats.health > 8.0 and game.stats.effect_level("instant_health") == -1, "effect instant_health cura imediatamente sem efeito persistente")
    game.solo_spectator = true
    chat._command("effect give @s speed")
    game.solo_spectator = false
    _check(game.stats.effect_level("speed") == -1, "effect respeita restrição do espectador solo")

    TranslationServer.set_locale("en")
    var oracle := RandomNumberGenerator.new()
    oracle.seed = 58231
    chat._command_rng.seed = 58231
    var exact := true
    for i in 24:
        exact = exact and chat._command("random value -3..6") == "Random value: %d." % oracle.randi_range(-3, 6)
    _check(exact, "random usa todo o intervalo inteiro inclusivo do gerador isolado")
    _check(chat._command("random roll -2..-2") == "You rolled -2 (-2–-2)."
        and chat._command("random value 8") == "Random value: 8.", "random aceita negativos e intervalos de um único valor")
    _check("ascending range" in chat._command("random roll 8..2")
        and "ascending range" in chat._command("random roll -1000001..1")
        and "Usage:" in chat._command("random value ..2")
        and "Usage:" in chat._command("random reset *"), "random rejeita intervalo inválido e sequências que não existem")
    game.solo_spectator = true
    _check(chat._command("random value 5") == "Random value: 5." and "usage" not in chat._command("damage @s 5").to_lower(),
        "espectador sorteia, mas não recebe comandos de dano")
    game.solo_spectator = false

    game.stats.health = 20.0
    game.stats.invuln = 0.0
    chat._command("effect give @s resistance")
    var damage_result: String = chat._command("damage @s 2.5 minecraft:generic")
    _check(is_equal_approx(game.stats.health, 18.0) and damage_result == "Damage taken: 2.00.", "damage usa resistência e informa dano real")
    chat._command("damage @s 2.5")
    chat._command("damage @a 2.5")
    chat._command("damage @s 1001")
    chat._command("damage @s 1 attack")
    _check(is_equal_approx(game.stats.health, 18.0), "damage respeita invulnerabilidade e rejeita argumentos não suportados")
    chat._command("effect clear @s")
    game.stats.hunger = 10.0
    game.stats.exhaustion = 1.0
    var fed: String = chat._command("effect give @s saturation 30 1")
    _check(game.stats.hunger > 10.0 and game.stats.exhaustion < 1.0 and not " for " in fed, "saturation alimenta já, sem anunciar temporizador")
    chat._command("effect give @s slow_falling 4 0")
    _check(game.stats.effect_level("slow_falling") == 0 and "slow_falling" in chat._command("help effect"), "slow_falling aceita o ID real e aparece na ajuda")
    chat._command("effect clear @s")

    for locale in ["en", "es", "zh_CN", "pt_BR"]:
        TranslationServer.set_locale(locale)
        var expected := {"en": "Seed:", "es": "Semilla:", "zh_CN": "种子：", "pt_BR": "Semente:"}
        _check(chat._command("seed").begins_with(expected[locale]), "resposta do chat em " + locale)
        var prefixes := {"en": "Applied effect:", "es": "Efecto aplicado:", "zh_CN": "已施加效果：", "pt_BR": "Efeito aplicado:"}
        _check(chat._command("effect give @s speed").begins_with(prefixes[locale]), "resposta do efeito em " + locale)
        chat._command("effect clear @s")
        var random_prefixes := {"en": "Random value:", "es": "Valor aleatorio:", "zh_CN": "随机值：", "pt_BR": "Valor aleatório:"}
        _check(chat._command("random value 4").begins_with(random_prefixes[locale]), "resposta do sorteio em " + locale)
    game._lan_mode = true
    chat._command("kill @s")
    _check(not game.stats.dead, "kill continua bloqueado em LAN")
    game._lan_mode = false
    chat._command("gamemode creative")
    chat._command("effect give @s resistance 30 4")
    game.stats.invuln = 10.0
    chat._command("kill @a")
    _check(not game.stats.dead and game.creative, "kill rejeita seletor não suportado")
    var deaths_before: int = int(game.action_stats.get("Mortes", 0))
    chat.open("/kill @s")
    chat._submit("/kill @s")
    _check(game.stats.dead and game.stats.health == 0.0 and game._death.visible and not chat.visible
        and int(game.action_stats.get("Mortes", 0)) == deaths_before + 1
        and game.stats.effect_level("resistance") == -1, "kill ignora resistência/Criativo e dispara morte real uma vez")
    chat._command("kill")
    _check(int(game.action_stats.get("Mortes", 0)) == deaths_before + 1, "kill repetido não conta outra morte")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("CHAT COMMANDS ", checks - failures, "/", checks)
    quit(int(failures > 0))
