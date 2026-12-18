extends RefCounted
## Solo player tags can be used in an execute entity condition.
const SAVE_KEY := "command_player_tags"
const MAX_TAGS := 64
var _meta: Dictionary
var _values := PackedStringArray()


func setup(meta: Dictionary) -> void:
    _meta = meta
    var data: Variant = meta.get(SAVE_KEY)
    if not data is Array:
        return
    for value: Variant in data:
        if value is String and _valid(value) and value not in _values:
            _values.append(value)
            if _values.size() == MAX_TAGS:
                break


static func _valid(value: String) -> bool:
    if value.is_empty() or value.length() > 32:
        return false
    for letter in value:
        if not letter in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.+":
            return false
    return true


func _target(selector: String) -> Array:
    if selector.length() < 2 or selector.left(2) not in ["@s", "@p", "@a"]:
        return []
    if selector.length() == 2:
        return [true]
    if selector[2] != "[" or not selector.ends_with("]"):
        return []
    var constraints := selector.substr(3, selector.length() - 4).split(",")
    if constraints.size() > 8:
        return []
    var matches := true
    for constraint in constraints:
        if not constraint.begins_with("tag="):
            return []
        var tag := constraint.substr(4)
        var negated := tag.begins_with("!")
        if negated:
            tag = tag.substr(1)
        if not tag.is_empty() and not _valid(tag):
            return []
        var has_tag := _values.is_empty() if tag.is_empty() else tag in _values
        if has_tag == negated:
            matches = false
    return [matches]


func command(args: PackedStringArray, usage: String) -> String:
    if args.size() not in [3, 4]:
        return usage
    var target := _target(args[1])
    if target.is_empty():
        return usage
    if not target[0]:
        return tr("Nenhum jogador corresponde ao seletor.")
    if args[2] == "list" and args.size() == 3:
        return tr("Nenhuma tag registrada.") if _values.is_empty() else tr("Tags: %s.") % ", ".join(_values)
    if args.size() != 4 or not _valid(args[3]):
        return usage
    var tag := args[3]
    match args[2]:
        "add":
            if tag in _values:
                return tr("Tag já atribuída: %s.") % tag
            if _values.size() >= MAX_TAGS:
                return tr("Limite de tags atingido.")
            _values.append(tag)
        "remove":
            var i := _values.find(tag)
            if i < 0:
                return tr("Tag não encontrada: %s.") % tag
            _values.remove_at(i)
        _:
            return usage
    _meta[SAVE_KEY] = Array(_values)
    return tr("Tags atualizadas: %s.") % tag


func predicate(args: PackedStringArray) -> Array:
    if args.size() < 4 or args[1] not in ["if", "unless"] or args[2] != "entity":
        return []
    var target := _target(args[3])
    if target.is_empty():
        return []
    return [target[0] if args[1] == "if" else not target[0], 4]
