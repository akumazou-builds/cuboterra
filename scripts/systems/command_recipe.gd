extends RefCounted
## Local recipe bookmarks. No crafting, reward or quest permissions change.

const Ids = preload("res://scripts/core/ids.gd")
const Crafting = preload("res://scripts/systems/crafting_system.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const SAVE_KEY := "command_recipe_bookmarks_v1"
const USAGE := "/recipe <give|take> @s <id|*>"
const UNKNOWN := "Esse item não tem uma receita comum registrável. Use o ID do resultado ou um nome aceito em /give."

static var _by_output: Dictionary[int, Array] = _catalog()


static func can_use(game: Node) -> bool:
    return (is_instance_valid(game) and is_instance_valid(game.player) and not game._lan_mode
        and not game.hunger_games and not game.solo_spectator and not game.player.spectator)


static func apply(game: Node, args: PackedStringArray, resolve_item: Callable) -> String:
    if not can_use(game) or not game.started or game._leaving:
        return _tr("Comando indisponível. Use /help.")
    if args.size() != 4 or args[1] not in ["give", "take"] or args[2] != "@s":
        return _tr("Uso: %s") % USAGE

    var old := bookmarks(game.meta)
    var next := old.duplicate()
    var give := args[1] == "give"
    if args[3] == "*":
        next.clear()
        if give:
            next.assign(_by_output.keys())
            next.sort()
    else:
        if args[3].length() > 80:
            return _tr(UNKNOWN)
        var item_id: int = resolve_item.call(args[3])
        if not _by_output.has(item_id):
            return _tr(UNKNOWN)
        if give and not next.has(item_id):
            next.append(item_id)
            next.sort()
        elif not give:
            next.erase(item_id)

    var changed := absi(next.size() - old.size())
    if changed > 0:
        if next.is_empty():
            game.meta.erase(SAVE_KEY)
        else:
            game.meta[SAVE_KEY] = next
        if is_instance_valid(game.inv_ui):
            game.inv_ui.refresh_recipe_bookmarks()
    if give:
        return _tr("Resultados marcados no guia de receitas: %d.") % changed
    return _tr("Marcas removidas do guia de receitas: %d.") % changed


static func bookmarks(meta: Dictionary) -> Array[int]:
    var answer: Array[int] = []
    var raw: Variant = meta.get(SAVE_KEY)
    if not raw is Array or raw.size() > _by_output.size():
        return answer
    var seen: Dictionary[int, bool] = {}
    for value: Variant in raw:
        # JSON numbers can reopen as floats; reject fractional/oversized
        # values and never trust arbitrary saved recipes.
        if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
            continue
        var number := float(value)
        if not is_finite(number) or number < 1 or number > 65535 or floorf(number) != number:
            continue
        var id := int(number)
        if _by_output.has(id) and not seen.has(id):
            answer.append(id)
            seen[id] = true
    answer.sort()
    return answer


static func forms(marked: Array[int]) -> Array[Dictionary]:
    var answer: Array[Dictionary] = []
    for id in marked:
        if _by_output.has(id):
            answer.append_array(_by_output[id])
    return answer


static func _catalog() -> Dictionary[int, Array]:
    var result: Dictionary[int, Array] = {}
    # Native hand/bench recipes only. The stone is a ritual reward gate;
    # dynamic enchantments/transmutation and furnace fuel aren't static cards.
    for recipe: Dictionary in Crafting.RECIPES:
        var id: int = recipe.id
        if id == Ids.PHILOSOPHER_STONE or not ItemDB.is_valid(id):
            continue
        if not result.has(id):
            result[id] = []
        result[id].append(recipe)
    return result


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
