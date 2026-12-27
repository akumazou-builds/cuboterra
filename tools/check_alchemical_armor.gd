extends SceneTree
## Exercita as regras reais de bancada, equipamento e save de jogo. Não usa saves existentes.
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")

const DIAMOND_FIRST := Ids.ARMOR_FIRST + 3 * Ids.ARMOR_PIECES
const DEBORITE_FIRST := Ids.ARMOR_FIRST + 4 * Ids.ARMOR_PIECES
const TULA_FIRST := Ids.ARMOR_FIRST + 5 * Ids.ARMOR_PIECES
const TRANSMUTED_FIRST := Ids.TULAMEENITE_TRANSMUTED_FIRST

var checks := 0
var failures := 0
var output: Array = []


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    checks += 1
    failures += int(not ok)
    return ok


func _with_protection(piece_id: int, level: int, durability := -1):
    var piece := Stack.new(piece_id, 1, durability)
    for target_level in range(1, level + 1):
        var grid: Array = [null, null, null, null, null, Stack.new(Ids.ENCHANT_PROTECTION_BOOK), null, piece, null]
        var result = Craft.take_grid(grid, 3, null)
        if (result == null or result.id != piece_id or result.protection != target_level
                or result.durability != piece.durability or grid.count(null) != grid.size()):
            return null
        piece = result
    return piece


func _single_reduction(stack, piece: int) -> float:
    if stack == null:
        return -1.0
    var inv := Inventory.new()
    var slot := Inventory.ARMOR_START + piece
    if not inv.accepts_slot(slot, stack.id):
        return -1.0
    inv.slots[slot] = stack
    return inv.armor_reduction()


func _entire_reduction(first: int, level: int) -> float:
    var inv := Inventory.new()
    for piece in range(Ids.ARMOR_PIECES):
        var stack = _with_protection(first + piece, level)
        if stack == null:
            return -1.0
        inv.slots[Inventory.ARMOR_START + piece] = stack
    return inv.armor_reduction()


func _balance() -> bool:
    if not _check(is_equal_approx(_entire_reduction(TULA_FIRST, 0), 0.45)
            and is_equal_approx(_entire_reduction(DIAMOND_FIRST, 0), 0.48),
            "sem encantamentos, conjunto tulameenita 45% perde para diamante 48%"):
        return false
    for piece in range(Ids.ARMOR_PIECES):
        var tula = _with_protection(TULA_FIRST + piece, 3)
        var diamond = _with_protection(DIAMOND_FIRST + piece, 3)
        var tula_base := _single_reduction(Stack.new(TULA_FIRST + piece), piece)
        var diamond_base := _single_reduction(Stack.new(DIAMOND_FIRST + piece), piece)
        var tula_iii := _single_reduction(tula, piece)
        var diamond_iii := _single_reduction(diamond, piece)
        if not _check(tula_base < diamond_base and tula_iii > diamond_iii
                and is_equal_approx(tula_iii - tula_base, 0.015 * 3 * 1.30)
                and is_equal_approx(diamond_iii - diamond_base, 0.015 * 3),
                "peça %d: tulameenita perde sem encantamento e vence com Proteção III em Inventory" % piece):
            return false
    if not _check(is_equal_approx(_entire_reduction(TULA_FIRST, 3), 0.684)
            and is_equal_approx(_entire_reduction(DIAMOND_FIRST, 3), 0.66),
            "com os livros reais de Proteção III, conjunto tulameenita 68,4% vence diamante 66%"):
        return false
    var transmuted_base := _entire_reduction(TRANSMUTED_FIRST, 0)
    var transmuted_iv := _entire_reduction(TRANSMUTED_FIRST, 4)
    if not _check(transmuted_base < _entire_reduction(DEBORITE_FIRST, 0)
            and transmuted_base < transmuted_iv and transmuted_iv < _entire_reduction(DEBORITE_FIRST, 4)
            and _entire_reduction(DEBORITE_FIRST,4) < 1.0,
            "deborita vence a transmutada sem e com Proteção IV, sem anular o dano"):
        return false
    var only := _single_reduction(_with_protection(TRANSMUTED_FIRST + 1, 4), 1)
    return _check(only > 0.0 and only < transmuted_iv and is_zero_approx(
        _single_reduction(Stack.new(TRANSMUTED_FIRST + 1, 1, 0, 4), 1)),
        "equipamento incompleto reduz apenas pela peça íntegra; quebrada não protege")


func _inputs(piece, width: int, catalyst = null) -> Array:
    var slots: Array = []
    slots.resize(width * width)
    slots[0] = piece
    slots[width] = Stack.new(Ids.COAL, 3)
    slots[slots.size() - 1] = Stack.new(Ids.PHILOSOPHER_STONE) if catalyst == null else catalyst
    return slots


func _fingerprint(slots: Array) -> Array:
    var packed: Array = []
    for stack in slots:
        packed.append(Inventory.pack_slot(stack))
    return packed


func _reject(grid: Array, width: int, cursor, label: String) -> bool:
    var before := _fingerprint(grid)
    var cursor_before: Variant = Inventory.pack_slot(cursor)
    return _check(Craft.take_grid(grid, width, cursor) == null and _fingerprint(grid) == before
        and Inventory.pack_slot(cursor) == cursor_before, label)


func _combine_book(piece, book_id: int):
    var grid := [null, piece, Stack.new(book_id), null]
    return Craft.take_grid(grid, 2, null)


func _book_tiers() -> bool:
    var base := TULA_FIRST + 1
    var maximum := ItemDB.max_durability(base)
    var original := Stack.new(base, 1, floori(float(maximum) * 0.25))
    var legacy_grid := [original, null, Stack.new(Ids.PROTECTION_RUNE), null]
    if not _reject(legacy_grid, 2, null, "runa 324 legada não aplica encantamento"):
        return false
    for recipe: Dictionary in Craft.RECIPES:
        if recipe.get("id") == Ids.PROTECTION_RUNE or recipe.get("need", {}).has(Ids.PROTECTION_RUNE):
            return _check(false, "runa legada não tem receita estática nem serve de ingrediente")
    if not _check(Ids.PROTECTION_RUNE not in ItemDB.creative_list(), "runa legada permanece fora da paleta e de receitas"):
        return false
    var one = _combine_book(original.clone(), Ids.ENCHANT_MINOR_PROTECTION_BOOK)
    var two = _combine_book(one, Ids.ENCHANT_MINOR_PROTECTION_BOOK) if one != null else null
    if not _check(two != null and two.protection == 2 and two.durability == original.durability,
            "Proteção Menor chega a II sem reparar a peça"):
        return false
    if not _reject([two, null, Stack.new(Ids.ENCHANT_MINOR_PROTECTION_BOOK), null], 2, null,
            "Proteção Menor não passa de II nem consome o livro"):
        return false
    var three = _combine_book(two, Ids.ENCHANT_PROTECTION_BOOK)
    var four = _combine_book(three, Ids.ENCHANT_PROTECTION_BOOK) if three != null else null
    if not _check(four != null and four.protection == 4 and four.durability == original.durability,
            "Proteção superior avança de II até IV com desgaste intacto"):
        return false
    if not _reject([four, null, Stack.new(Ids.ENCHANT_PROTECTION_BOOK), null], 2, null,
            "Proteção superior não passa de IV"):
        return false
    var mended = _combine_book(four.clone(), Ids.ENCHANT_MINOR_RENEWAL_BOOK)
    var restored = _combine_book(mended, Ids.ENCHANT_RENEWAL_BOOK) if mended != null else null
    return _check(mended != null and restored != null and restored.protection == 4
        and mended.durability == original.durability + ceili(0.15 * maximum)
        and restored.durability == original.durability + ceili(0.15 * maximum) + ceili(0.35 * maximum),
        "Renovação Menor repõe 15% e superior 35% sem reduzir Proteção IV")


func _invalid_recipes() -> bool:
    var valid = _with_protection(TULA_FIRST, 3)
    var double_ingredient := _inputs(valid, 3)
    double_ingredient[1] = Stack.new(Ids.COAL)
    var missing := _inputs(valid, 3)
    missing[3] = null
    return (_reject(_inputs(_with_protection(DIAMOND_FIRST + 1, 3), 3), 3, null, "diamante não transmuta e nada se consome")
        and _reject(_inputs(Stack.new(TRANSMUTED_FIRST + 1), 3), 3, null, "peça transmutada não retransmuta")
        and _reject(_inputs(valid, 2), 2, null, "grade de inventário 2x2 não transmuta")
        and _reject(_inputs(valid, 3), 3, Stack.new(Ids.DIRT, 5), "cursor incompatível preserva os ingredientes e o cursor")
        and _reject(_inputs(valid, 3), 3, Stack.new(TRANSMUTED_FIRST), "cursor com peça sem espaço preserva os ingredientes")
        and _reject(double_ingredient, 3, null, "quarto espaço ocupado rejeita uma combinação inexata")
        and _reject(missing, 3, null, "sem carvão não transmuta")
        and _reject(_inputs(Stack.new(TULA_FIRST, 1, 0, 3), 3), 3, null,
            "durabilidade zero não ressuscita a peça na bancada"))


func _craft_all() -> bool:
    var catalyst := Stack.new(Ids.PHILOSOPHER_STONE)
    var catalyst_before: Variant = Inventory.pack_slot(catalyst)
    var inv := Inventory.new()
    for piece in range(Ids.ARMOR_PIECES):
        var base := TULA_FIRST + piece
        var base_dur := ItemDB.max_durability(base)
        var damaged := roundi(float(base_dur) * (0.29 + float(piece) * 0.16))
        var level := piece + 1
        var original = _with_protection(base, level, damaged)
        if not _check(original != null, "livros reais formaram Proteção %d na peça danificada" % level):
            return false
        var grid := _inputs(original, 3, catalyst)
        # Quebra o alinhamento da receita entre as peças sem alterar o conjunto de ingredientes.
        if piece % 2 != 0:
            grid[1] = grid[3]
            grid[3] = null
        var wanted := TRANSMUTED_FIRST + piece
        var preview: Dictionary = Craft.match_grid(grid, 3)
        if not _check(preview.get("id") == wanted and preview.get("n") == 1,
                "prévia de bancada associa item transmutado %d à própria peça" % wanted):
            return false
        var recipe_book := Craft.available_recipes(grid).filter(func(recipe: Dictionary) -> bool:
            return recipe.get("id") == wanted and recipe.get("transmutation", false))
        if not _check(recipe_book.size() == 1 and recipe_book[0].get("catalyst") == Ids.PHILOSOPHER_STONE,
                "livro anuncia a receita de %d e distingue o catalisador reutilizável" % wanted):
            return false
        var result = Craft.take_grid(grid, 3, null)
        var max_dur := ItemDB.max_durability(wanted)
        var expected_dur := floori(float(damaged) * float(max_dur) / float(base_dur))
        if not _check(result != null and result.id == wanted and result.count == 1
                and result.protection == level and result.durability == expected_dur
                and max_dur == [980, 1127, 1078, 931][piece],
                "transformação %d mantém Proteção %d e proporção de desgaste" % [wanted, level]):
            return false
        var coal_slot: int = 1 if piece % 2 != 0 else 3
        if not _check(grid[0] == null and grid[coal_slot] != null and grid[coal_slot].id == Ids.COAL
                and grid[coal_slot].count == 2 and is_same(grid[8], catalyst)
                and Inventory.pack_slot(catalyst) == catalyst_before,
                "consome exatamente uma peça e um carvão; a mesma Pedra Filosofal continua"):
            return false
        var compatible := inv.accepts_slot(Inventory.ARMOR_START + piece, wanted)
        for other in range(Ids.ARMOR_PIECES):
            if other != piece:
                compatible = compatible and not inv.accepts_slot(Inventory.ARMOR_START + other, wanted)
        if not _check(compatible and ItemDB.armor_piece(wanted) == piece,
                "resultado %d só equipa no slot original" % wanted):
            return false
        output.append(result)
    return true


func _loaded() -> bool:
    return (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
        and bool(current_scene.get("started")))


func _menu_open() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main_menu.tscn"


func _wait(predicate: Callable, timeout_ms := 12000) -> bool:
    var end := Time.get_ticks_msec() + timeout_ms
    while Time.get_ticks_msec() < end:
        if predicate.call():
            return true
        await physics_frame
    return predicate.call()


func _save_reopen() -> bool:
    var manager: Node = root.get_node("Game")
    var saves: Node = root.get_node("SaveManager")
    var id: String = saves.create_world("QA Armadura Alquímica", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if not _check(not id.is_empty() and manager.start_world(id) and await _wait(_loaded),
            "mundo novo Pacífico inicia pelo Game real"):
        return false
    var inv: Inventory = current_scene.get("inventory")
    inv.slots[0] = Stack.new(Ids.PHILOSOPHER_STONE)
    for piece in range(output.size()):
        inv.slots[Inventory.ARMOR_START + piece] = output[piece]
    inv.changed.emit()
    var expected := inv.serialize()
    var reduction := inv.armor_reduction()
    current_scene.call("_leave_to_menu")
    if not _check(await _wait(_menu_open) and manager.start_world(id) and await _wait(_loaded),
            "saída do jogo grava mundo e o mesmo ID reabre do disco"):
        return false
    inv = current_scene.get("inventory")
    if not _check(inv.serialize() == expected and inv.count_of(Ids.PHILOSOPHER_STONE) == 1
            and is_equal_approx(inv.armor_reduction(), reduction),
            "quatro peças no mesmo encaixe, IDs, Proteção e desgaste voltam do save"):
        return false
    current_scene.call("_leave_to_menu")
    return _check(await _wait(_menu_open), "mundo fecha normalmente após a verificação")


func _run() -> void:
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var userdata := ProjectSettings.globalize_path("user://").simplify_path()
    if not disposable.begins_with("/tmp/") or not userdata.begins_with(disposable + "/"):
        printerr("Use XDG_DATA_HOME descartável dentro de /tmp.")
        quit(2)
        return
    var catalog := ItemDB.creative_list()
    var ok := _check(TRANSMUTED_FIRST == 396 and [396, 397, 398, 399].all(
        func(id: int) -> bool: return id in catalog and not Craft.RECIPES.any(
            func(recipe: Dictionary) -> bool: return recipe["id"] == id)),
        "IDs 396–399 no Criativo, sem receitas estáticas concorrendo com a transmutação")
    if ok:
        ok = _balance() and _book_tiers() and _invalid_recipes() and _craft_all() and await _save_reopen()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.35, true, false, true).timeout
    print("Armadura alquímica: %d verificações, %d falhas" % [checks, failures])
    quit(int(not ok))
