extends RefCounted
## Coordenadas absolutas ou relativas à posição atual. NAN sinaliza entrada inválida.


static func axis(token: String, origin: float) -> float:
    if token == "~":
        return origin
    if token.begins_with("~"):
        var offset := token.substr(1)
        return origin + float(offset) if offset.is_valid_float() else NAN
    return float(token) if token.is_valid_float() else NAN


static func block_axis(token: String, origin: float) -> float:
    if token.begins_with("~"):
        return axis(token, origin)
    return float(token) if token.is_valid_int() else NAN
