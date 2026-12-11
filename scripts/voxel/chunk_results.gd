extends RefCounted
## Fila de resultados compartilhada entre threads de trabalho e a thread principal.

var _mutex := Mutex.new()
var _items: Array = []
## Verdadeiro quando o mundo foi descartado: os jobs pendentes devem sair imediatamente.
var cancelled: bool = false


func push(item: Dictionary) -> void:
    _mutex.lock()
    _items.append(item)
    _mutex.unlock()


func take_all() -> Array:
    _mutex.lock()
    var out: Array = _items
    _items = []
    _mutex.unlock()
    return out
