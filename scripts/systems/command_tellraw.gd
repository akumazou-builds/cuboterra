extends RefCounted
## Bounded local /tellraw: literal components only. Nothing here interprets
## style, click events, selectors inside text, or formatting in chat/HUD.

const Title = preload("res://scripts/systems/command_title.gd")
const USAGE := '/tellraw <@s|@p|@a> <"texto"|{"text":"texto"}>'
const MAX_LITERAL_INPUT := 180
const BAD_TARGET := "O alvo de /tellraw precisa ser @s, @p ou @a no modo solo."
const BAD_TEXT := "O texto de /tellraw é inválido ou vazio. Use uma string entre aspas ou um campo text."
const RICH_TEXT := "O /tellraw aceita só texto literal; componentes ricos e eventos de clique não são aceitos."


static func apply(line: String) -> Dictionary:
    var source := line.strip_edges()
    var end := _word_end(source, 0)
    if source.left(end).to_lower().trim_prefix("minecraft:") != "tellraw":
        return _error("Uso: %s", USAGE)
    var start := _skip_space(source, end)
    end = _word_end(source, start)
    if start == end:
        return _error("Uso: %s", USAGE)
    if source.substr(start, end - start) not in ["@s", "@p", "@a"]:
        return _error(BAD_TARGET)
    var token := source.substr(_skip_space(source, end))
    if token.is_empty():
        return _error("Uso: %s", USAGE)
    if token.length() > MAX_LITERAL_INPUT:
        return _error(BAD_TEXT)
    var value: Variant = _component(token)
    if value is bool:
        return _error(RICH_TEXT)
    if not (value is String) or value.strip_edges().is_empty():
        return _error(BAD_TEXT)
    for i in value.length():
        var code: int = value.unicode_at(i)
        if (code < 32 and code not in [9, 10]) or (code >= 127 and code <= 159):
            return _error(BAD_TEXT)
    return {"text": value, "literal": true}


static func _error(key: String, argument: String = "") -> Dictionary:
    var message := String(TranslationServer.translate(key))
    if not argument.is_empty():
        message = message % argument
    return {"text": message, "literal": false}


static func _component(token: String) -> Variant:
    # null = malformed; false = unsupported compound/array. Decode the
    # literal with the same quote rules as /title only after checking bounds.
    if token[0] in ['"', "'"]:
        return Title._quoted(token) if _quote_end(token, 0) == token.length() else null
    if token[0] == "[":
        return false
    if token[0] != "{" or not token.ends_with("}"):
        return null
    var i := _skip_space(token, 1)
    var end := i
    var key := ""
    if token[i] in ['"', "'"]:
        end = _quote_end(token, i)
        if end < 0:
            return null
        key = Title._quoted(token.substr(i, end - i))
    elif token.substr(i, 4) == "text":
        end = i + 4
        key = "text"
    if key != "text":
        return false
    i = _skip_space(token, end)
    if i >= token.length() or token[i] != ":":
        return null
    i = _skip_space(token, i + 1)
    if i >= token.length() or token[i] not in ['"', "'"]:
        return null
    end = _quote_end(token, i)
    if end < 0:
        return null
    var next := _skip_space(token, end)
    if next < token.length() and token[next] == ",":
        return false
    if next != token.length() - 1 or token[next] != "}":
        return null
    return Title._quoted(token.substr(i, end - i))


static func _skip_space(s: String, start: int) -> int:
    var i := start
    while i < s.length() and s[i] in [" ", "\t", "\r", "\n"]:
        i += 1
    return i


static func _word_end(s: String, start: int) -> int:
    var i := start
    while i < s.length() and s[i] not in [" ", "\t", "\r", "\n"]:
        i += 1
    return i


static func _quote_end(s: String, start: int) -> int:
    var quote := s[start]
    var i := start + 1
    while i < s.length():
        var c := s[i]
        if c == quote:
            return i + 1
        if c.unicode_at(0) < 32:
            return -1
        if c == "\\":
            i += 1
            if i >= s.length():
                return -1
            var escaped := s[i]
            if quote == "'":
                if escaped not in ["'", "\\"]:
                    return -1
            elif escaped == "u":
                var code := _hex4(s, i + 1)
                if code < 0 or (code < 32 and code not in [9, 10]) or (code >= 127 and code <= 159):
                    return -1
                i += 4
                # Godot's JSON decoder can replace invalid NUL/Unicode with
                # a glyph. Require a correct surrogate pair before decoding.
                if code >= 0xd800 and code <= 0xdbff:
                    if s.substr(i + 1, 2) != "\\u":
                        return -1
                    var low := _hex4(s, i + 3)
                    if low < 0xdc00 or low > 0xdfff:
                        return -1
                    i += 6
                elif code >= 0xdc00 and code <= 0xdfff:
                    return -1
            elif escaped not in ['"', "\\", "/", "n", "t"]:
                return -1
        i += 1
    return -1



static func _hex4(s: String, start: int) -> int:
    if start + 4 > s.length():
        return -1
    var code := 0
    for i in range(start, start + 4):
        var digit := "0123456789abcdef".find(s[i].to_lower())
        if digit < 0:
            return -1
        code = code * 16 + digit
    return code
