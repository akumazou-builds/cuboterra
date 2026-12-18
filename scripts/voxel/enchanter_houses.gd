extends RefCounted
## Plantas originais dos especialistas. Mesmos blocos para o chunk e o horizonte.
## Coordenadas do lote: chão y=-1, frente +Z. O chamador transforma a orientação.

const Ids = preload("res://scripts/core/ids.gd")

const IVORY := Ids.PLASTER
const SANDSTONE := Ids.SANDSTONE
const AMBER := Ids.COLOR_STONE + 1
const VIOLET := Ids.COLOR_STONE + 7
const GRAPHITE := Ids.COLOR_STONE + 4
const WINDOW_BLUE := Ids.COLOR_GLASS + 9
const WINDOW_VIOLET := Ids.COLOR_GLASS + 7
const WINDOW_MINT := Ids.COLOR_GLASS + 6


static func build(kind: String, variant: int, put: Callable, bed: Callable) -> void:
    var style := posmod(variant, 3)
    match kind.to_lower():
        "cleric", "clérigo", "clerigo":
            match style:
                0: _chapel(put)
                1: _cloister(put)
                2: _sanctuary(put)
        "mage", "mago":
            match style:
                0: _observatory(put)
                1: _library(put)
                2: _greenhouse(put)
        _:
            return
    for z in range(3, 6):
        put.call(0, -1, z, Ids.POLISHED_STONE)
        put.call(0, 0, z, Ids.AIR)
        put.call(0, 1, z, Ids.AIR)
    bed.call(-2, 0, 2, 1)
    bed.call(2, 0, 1, -1)
    bed.call(2, 0, -1, -1)


static func _deck(put: Callable, area: Rect2i, y: int, id: int) -> void:
    for z in range(area.position.y, area.end.y):
        for x in range(area.position.x, area.end.x):
            put.call(x, y, z, id)


static func _rim(put: Callable, area: Rect2i, y: int, id: int) -> void:
    if area.size.x == 1 or area.size.y == 1:
        _deck(put, area, y, id)
        return
    for x in range(area.position.x, area.end.x):
        put.call(x, y, area.position.y, id)
        put.call(x, y, area.end.y - 1, id)
    for z in range(area.position.y + 1, area.end.y - 1):
        put.call(area.position.x, y, z, id)
        put.call(area.end.x - 1, y, z, id)


static func _walls(put: Callable, area: Rect2i, top: int, masonry: int, sill: int, window: int) -> void:
    for y in range(top):
        _rim(put, area, y, sill if y == 0 else masonry)
    for x in [area.position.x, area.end.x - 1]:
        for z in range(area.position.y + 2, area.end.y - 1, 3):
            put.call(x, 1, z, window)
            if top >= 4:
                put.call(x, 2, z, window)
    for x in [-2, 2]:
        put.call(x, 1, area.end.y - 1, window)
        if top >= 4:
            put.call(x, 2, area.end.y - 1, window)


static func _chapel(put: Callable) -> void:
    var nave := Rect2i(-3, -4, 7, 9)
    _deck(put, nave, -1, SANDSTONE)
    _walls(put, nave, 4, IVORY, SANDSTONE, WINDOW_BLUE)
    for x in range(-4, 5):
        var y := 8 - absi(x)
        _deck(put, Rect2i(x, -5, 1, 11), y, Ids.ROOF_TILE)
        if absi(x) < 4:
            for gable in range(4, y):
                put.call(x, gable, 4, IVORY)
                put.call(x, gable, -4, IVORY)
    for x in [-1, 1]:
        for y in range(3):
            put.call(x, y, 5, SANDSTONE)
    _deck(put, Rect2i(-1, 5, 3, 1), 3, SANDSTONE)
    put.call(0, 2, 4, Ids.LANTERN)
    var belfry := Rect2i(-1, -4, 3, 3)
    _deck(put, belfry, 8, SANDSTONE)
    for y in range(6, 11):
        for x in [-1, 1]:
            for z in [-4, -2]:
                put.call(x, y, z, IVORY if y != 10 else AMBER)
    _deck(put, belfry, 11, Ids.ROOF_TILE)
    put.call(0, 12, -3, SANDSTONE)
    put.call(0, 13, -3, AMBER)
    put.call(0, 10, -3, Ids.LANTERN)


static func _cloister(put: Callable) -> void:
    var court := Rect2i(-4, -4, 9, 9)
    _deck(put, court, -1, Ids.POLISHED_STONE)
    _deck(put, Rect2i(-1, -2, 3, 5), -1, Ids.GRASS)
    for side in [-1, 1]:
        var gallery := Rect2i(-4 if side < 0 else 2, -4, 3, 9)
        for y in range(3):
            _deck(put, Rect2i(4 * side, -4, 1, 9), y, IVORY)
        _deck(put, gallery, 3, SANDSTONE)
        _deck(put, Rect2i(3 * side, -4, 1, 9), 4, Ids.ROOF_TILE)
        for z in [-3, 0, 4]:
            for y in range(3):
                put.call(2 * side, y, z, IVORY)
        for z in [-2, 1, 3]:
            put.call(4 * side, 1, z, WINDOW_BLUE)
        put.call(3 * side, 2, 4, Ids.LANTERN)
    _deck(put, Rect2i(-4, -4, 9, 1), 3, SANDSTONE)
    _deck(put, Rect2i(-3, -4, 7, 1), 4, AMBER)
    for x in range(-4, 5):
        put.call(x, 0, -4, IVORY)
        put.call(x, 1, -4, WINDOW_BLUE if x in [-2, 2] else IVORY)
        put.call(x, 2, -4, IVORY)
    _deck(put, Rect2i(-2, 4, 5, 1), 3, SANDSTONE)
    put.call(0, 4, 4, AMBER)
    put.call(0, 5, 4, AMBER)
    put.call(-1, 3, 2, SANDSTONE)
    put.call(1, 3, 1, SANDSTONE)
    put.call(1, 3, -1, SANDSTONE)
    put.call(-1, 0, -2, Ids.FLOWER_YELLOW)
    put.call(1, 0, -2, Ids.FLOWER_YELLOW)


static func _sanctuary(put: Callable) -> void:
    _deck(put, Rect2i(-5, -4, 11, 10), -1, SANDSTONE)
    var hall := Rect2i(-4, -3, 9, 7)
    _walls(put, hall, 3, IVORY, SANDSTONE, WINDOW_BLUE)
    for x in [-4, -2, 2, 4]:
        for y in range(3):
            put.call(x, y, 4, IVORY if y == 1 else SANDSTONE)
    _deck(put, Rect2i(-5, -4, 11, 10), 3, AMBER)
    _deck(put, Rect2i(-4, -3, 9, 8), 4, SANDSTONE)
    _deck(put, Rect2i(-2, -3, 5, 8), 5, IVORY)
    _deck(put, Rect2i(-1, -3, 3, 8), 6, Ids.ROOF_TILE)
    for x in [-3, 3]:
        put.call(x, 0, 5, Ids.POT)
    put.call(0, 2, 4, Ids.LANTERN)
    put.call(0, 0, -2, Ids.TABLE)


static func _observatory(put: Callable) -> void:
    var base := Rect2i(-4, -4, 9, 9)
    _deck(put, base, -1, Ids.POLISHED_STONE)
    _walls(put, base, 4, GRAPHITE, Ids.COBBLE, WINDOW_VIOLET)
    _deck(put, Rect2i(-5, -5, 11, 10), 4, GRAPHITE)
    # Tambor quadrado chanfrado; as camadas da coroa diminuem em dois e quatro.
    for y in range(5, 10):
        var radius := 3 if y <= 8 else 2
        for z in range(-radius, radius + 1):
            for x in range(-radius, radius + 1):
                var sum := absi(x) + absi(z)
                if (maxi(absi(x), absi(z)) == radius and sum <= radius * 2 - 1) or sum == radius * 2 - 1:
                    put.call(x, y, z - 1, WINDOW_VIOLET if y in [6, 7] and (z == 0 or x == 0) else VIOLET)
    _deck(put, Rect2i(-2, -3, 5, 5), 9, VIOLET)
    _deck(put, Rect2i(-1, -2, 3, 3), 10, GRAPHITE)
    put.call(0, 11, -1, WINDOW_BLUE)
    put.call(-2, 2, 4, Ids.LANTERN)
    put.call(2, 2, 4, Ids.LANTERN)


static func _library(put: Callable) -> void:
    var base := Rect2i(-4, -4, 9, 9)
    _deck(put, base, -1, Ids.PLANKS)
    _walls(put, base, 4, Ids.TIMBER, GRAPHITE, WINDOW_VIOLET)
    _deck(put, Rect2i(-5, -5, 11, 10), 4, GRAPHITE)
    var wing := Rect2i(-4, -4, 5, 6)
    _rim(put, wing, 5, VIOLET)
    _deck(put, wing, 6, GRAPHITE)
    var attic := Rect2i(-4, -4, 3, 4)
    _rim(put, attic, 7, Ids.TIMBER)
    _deck(put, attic, 8, VIOLET)
    for z in [-2, -1, 0]:
        put.call(-3, 0, z, Ids.BOOKCASE)
        put.call(-3, 1, z, Ids.BOOKCASE)
    for x in [1, 2, 3]:
        put.call(x, 1, -4, WINDOW_VIOLET)
    put.call(-2, 5, 1, WINDOW_BLUE)
    put.call(2, 0, -2, Ids.TABLE)
    put.call(0, 2, 4, Ids.LANTERN)


static func _greenhouse(put: Callable) -> void:
    var base := Rect2i(-5, -4, 11, 9)
    _deck(put, base, -1, Ids.POLISHED_STONE)
    _rim(put, base, 0, GRAPHITE)
    for y in range(1, 4):
        _rim(put, base, y, WINDOW_MINT if y == 2 else WINDOW_BLUE)
        for x in [-5, 5]:
            for z in [-4, 0, 4]:
                put.call(x, y, z, VIOLET)
    for x in range(-5, 6):
        var rise := 2 if absi(x) <= 1 else (1 if absi(x) <= 3 else 0)
        var span := Rect2i(x, -4 + rise, 1, 9 - 2 * rise)
        for y in range(4, 5 + rise):
            if y < 4 + rise:
                _rim(put, span, y, WINDOW_BLUE)
            else:
                _deck(put, span, y, WINDOW_MINT)
        for z in [span.position.y, span.end.y - 1]:
            put.call(x, 4 + rise, z, VIOLET)
    for z in range(-2, 3):
        put.call(0, 7, z, WINDOW_VIOLET)
    for x in [-4, 4]:
        for z in [-2, 0, 2]:
            put.call(x, 0, z, Ids.POT)
            put.call(x, 1, z, Ids.BLUE_FLOWER)
