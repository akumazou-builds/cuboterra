extends SceneTree
## Cópias reais e reabertura do mesmo mundo descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Clone = preload("res://scripts/systems/command_clone.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _selection(game: Node, a: Vector3i, b: Vector3i, target: Vector3i, mode := "") -> String:
    var text := "clone %d %d %d %d %d %d %d %d %d %s" % [a.x, a.y, a.z, b.x, b.y, b.z, target.x, target.y, target.z, mode]
    return _apply(game, text)


func _apply(game: Node, text: String) -> String:
    return game.chat._command(text)


func _block(game: Node, cell: Vector3i) -> int:
    return game.world.get_block(cell.x, cell.y, cell.z)


func _put(game: Node, cell: Vector3i, block: int) -> bool:
    return game.world.set_block(cell.x, cell.y, cell.z, block)


func _open_world(id: String) -> Node:
    if not root.get_node("Game").start_world(id):
        return null
    var timeout := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < timeout:
        if (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
                and current_scene.get("started") and current_scene.get("world_id") == id):
            return current_scene
        await process_frame
    return null


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("QA safe clone", 1557406479, Ids.MODE_CREATIVE, 2, 3)
    var game := await _open_world(id)
    if game == null:
        quit(2)
        return
    game.set_gameplay(false)
    TranslationServer.set_locale("en")
    var player_cell := Vector3i(game.player.global_position.floor())
    var src := Vector3i(player_cell.x - 7, 103, player_cell.z - 3)
    var masked := Vector3i(player_cell.x + 4, 103, player_cell.z - 3)
    var filtered := masked + Vector3i(0, 0, 4)
    var other := filtered + Vector3i(0, 0, 4)
    _check(_put(game, src, Ids.STONE) and _put(game, src + Vector3i(2, 0, 0), Ids.PLANKS),
        "fonte simples com espaço de ar intermediário")
    var result := _selection(game, src + Vector3i(2, 0, 0), src, masked, "masked normal")
    _check(result == "Blocks cloned: 2." and _block(game, masked) == Ids.STONE
        and _block(game, masked + Vector3i.RIGHT) == Ids.AIR
        and _block(game, masked + Vector3i(2, 0, 0)) == Ids.PLANKS,
        "masked preserva orientação, ignora ar e aceita cantos invertidos")
    result = _selection(game, src, src + Vector3i(2, 0, 0), filtered, "filtered minecraft:oak_planks")
    _check(result == "Blocks cloned: 1." and _block(game, filtered) == Ids.AIR
        and _block(game, filtered + Vector3i(2, 0, 0)) == Ids.PLANKS,
        "filtered copia somente a ID selecionada e mantém o deslocamento")
    _check(_block(game, src) == Ids.STONE and _block(game, src + Vector3i(2, 0, 0)) == Ids.PLANKS,
        "a origem permanece intacta")
    var relative := other - player_cell
    result = _apply(game, "clone %d %d %d %d %d %d ~%d ~%d ~%d" %
        [src.x, src.y, src.z, src.x, src.y, src.z, relative.x, relative.y, relative.z])
    _check(result == "Blocks cloned: 1." and _block(game, other) == Ids.STONE,
        "coordenadas relativas de destino pelo parser real")

    var safe := src + Vector3i(0, 0, 7)
    _check(_put(game, safe + Vector3i(2, 0, 0), Ids.GLASS), "lote com a última célula ocupada")
    result = _selection(game, src, src + Vector3i(2, 0, 0), safe)
    _check("must be empty" in result and _block(game, safe) == Ids.AIR
        and _block(game, safe + Vector3i(2, 0, 0)) == Ids.GLASS,
        "preflight aborta sem escrever o primeiro bloco")
    var replacement := safe + Vector3i(3, 0, 0)
    _check(_put(game, replacement, Ids.GLASS) and _put(game, replacement + Vector3i.RIGHT, Ids.GLASS),
        "replace opera sobre blocos simples e preserva o terreno natural")
    result = _selection(game, src, src + Vector3i(2, 0, 0), replacement, "replace normal")
    _check(result == "Blocks cloned: 3." and _block(game, replacement) == Ids.STONE
        and _block(game, replacement + Vector3i.RIGHT) == Ids.AIR
        and _block(game, replacement + Vector3i(2, 0, 0)) == Ids.PLANKS,
        "replace copia os blocos e limpa com ar a célula vazia da origem")
    var protected_replace := replacement + Vector3i(0, 0, 4)
    _check(_put(game, protected_replace, Ids.GLASS) and _put(game, protected_replace + Vector3i(2, 0, 0), Ids.FURNACE),
        "destino de teste tem estação especial depois de célula editável")
    result = _selection(game, src, src + Vector3i(2, 0, 0), protected_replace, "replace")
    _check("special block" in result and _block(game, protected_replace) == Ids.GLASS
        and _block(game, protected_replace + Vector3i(2, 0, 0)) == Ids.FURNACE,
        "replace recusa estação especial sem escrever antes dela")
    var changed_replace := safe + Vector3i(0, 0, 10)
    _check(_put(game, changed_replace, Ids.GLASS), "destino de replace começa com vidro")
    var changed_last := changed_replace + Vector3i(2, 0, 0)
    game.world.block_changed.connect(func(cell: Vector3i, _old_id: int, new_id: int) -> void:
        if cell == changed_replace and new_id == Ids.STONE:
            _put(game, changed_last, Ids.GLASS)
    , CONNECT_ONE_SHOT)
    result = _selection(game, src, src + Vector3i(2, 0, 0), changed_replace, "replace")
    _check("interrupted" in result and _block(game, changed_replace) == Ids.GLASS
        and _block(game, changed_last) == Ids.GLASS,
        "replace restaura o bloco anterior e não sobrescreve o terceiro")
    var interrupted := safe + Vector3i(0, 0, -3)
    var last := interrupted + Vector3i(2, 0, 0)
    game.world.block_changed.connect(func(cell: Vector3i, _old_id: int, new_id: int) -> void:
        if cell == interrupted and new_id == Ids.STONE:
            _put(game, last, Ids.GLASS)
    , CONNECT_ONE_SHOT)
    result = _selection(game, src, src + Vector3i(2, 0, 0), interrupted)
    _check("interrupted" in result and _block(game, interrupted) == Ids.AIR and _block(game, last) == Ids.GLASS,
        "alteração síncrona no fim preservada; a escrita inicial da cópia é desfeita")
    _check("must not overlap" in _selection(game, src, src + Vector3i(2, 0, 0), src + Vector3i.RIGHT),
        "sobreposição não difunde nem apaga a origem")
    _check("at most 128" in _selection(game, src, src + Vector3i(128, 0, 0), safe), "volume limitado antes de carregar ou escrever")
    _check("outside the limits" in _selection(game, src, src + Vector3i(2, 0, 0), Vector3i(1000000, 103, 0)),
        "bounding box inteira respeita limites")
    _check("must be empty" in _selection(game, src, src, Vector3i(4000, 103, 4000)),
        "destino descarregado não abre chunks")
    _check("above the natural terrain" in _selection(game, Vector3i(src.x, 2, src.z), Vector3i(src.x, 2, src.z), safe),
        "origem subterrânea bloqueada")
    _check("Usage" in _selection(game, src, src, safe, "masked move"), "mover não apaga a origem nem é anunciado")

    var protected_cell := safe + Vector3i(1, 0, 3)
    game.world.set_mine_barrier(protected_cell, true)
    result = _selection(game, src, src + Vector3i(2, 0, 0), protected_cell - Vector3i.RIGHT)
    game.world.set_mine_barrier(protected_cell, false)
    _check("protected" in result and _block(game, protected_cell - Vector3i.RIGHT) == Ids.AIR,
        "barreira de encontro numa célula transparente também aborta o lote")
    var special := src + Vector3i(0, 0, 2)
    _check(_put(game, special, Ids.FURNACE), "estação especial preparada na origem")
    result = _selection(game, special, special, safe)
    _check("special block" in result and _block(game, safe) == Ids.AIR,
        "masked nunca clona fornalha nem seu estado")
    result = _selection(game, special, special, safe, "filtered stone")
    _check("No matching blocks" in result and _block(game, safe) == Ids.AIR,
        "filtered ignora estação fora do filtro sem clonar estado")
    _check("simple building block" in _selection(game, special, special, safe, "filtered furnace"),
        "filtered recusa estação como filtro")

    game.set_command_mode(false)
    _check("Creative" in _selection(game, src, src, safe), "Sobrevivência bloqueada")
    game.set_command_mode(true)
    game._lan_mode = true
    _check("single-player" in _selection(game, src, src, safe), "LAN bloqueada no helper")
    game._lan_mode = false

    var prompts := {"en": "Source and destination", "es": "El origen", "zh_CN": "来源区域", "pt_BR": "Origem e destino"}
    for locale: String in prompts:
        TranslationServer.set_locale(locale)
        _check(_selection(game, src, src, src).begins_with(prompts[locale]), "erro localizado em " + locale)

    _check(game.save_game(), "grava a cópia no mesmo save descartável")
    root.get_node("Game").return_to_menu()
    await scene_changed
    game = await _open_world(id)
    if game == null:
        quit(1)
        return
    _check(_block(game, masked) == Ids.STONE and _block(game, masked + Vector3i.RIGHT) == Ids.AIR
        and _block(game, masked + Vector3i(2, 0, 0)) == Ids.PLANKS
        and _block(game, filtered) == Ids.AIR and _block(game, filtered + Vector3i(2, 0, 0)) == Ids.PLANKS
        and _block(game, src) == Ids.STONE and _block(game, other) == Ids.STONE,
        "reabertura conserva origens e cópias seletivas")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("CLONE CHECKS ", checks - failures, "/", checks)
    quit(int(failures > 0))
