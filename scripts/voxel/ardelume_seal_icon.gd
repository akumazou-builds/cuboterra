extends RefCounted
## Arte original da Brasa: cauda rubra em volta de um único carvão âmbar.

const SIZE := 32
const LEFT := [19, 18, 16, 14, 12, 10, 8, 7, 6, 5, 4, 4, 3, 3, 3, 3, 4, 4, 4, 5, 5, 6, 6, 8, 9, 11, 13, 15]
const RIGHT := [24, 25, 26, 27, 27, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 27, 27, 26, 25, 24, 24, 23, 22, 20, 18]
const INK := Color("#241c24")
const SOOT := Color("#322630")
const COAL := Color("#4c363f")
const COAL_SHADE := Color("#3b2b38")
const EDGE := Color("#70484a")
const RED := Color("#c65742")
const RED_DARK := Color("#8e3e39")
const ORANGE := Color("#e78b57")
const AMBER := Color("#f7bb6e")
const SUN := Color("#ffdb93")
const CURL := [
    Vector2(22, 6), Vector2(24, 8), Vector2(23, 10), Vector2(20, 11),
    Vector2(15, 10), Vector2(11, 11), Vector2(8, 14), Vector2(7, 17),
    Vector2(8, 20), Vector2(11, 23), Vector2(15, 24), Vector2(18, 23),
    Vector2(21, 20), Vector2(22, 17),
]


static func draw(image: Image, origin: Vector2i) -> void:
    image.fill_rect(Rect2i(origin, Vector2i(SIZE, SIZE)), Color.TRANSPARENT)
    for row in LEFT.size():
        var y := row + 2
        var l: int = LEFT[row]
        var r: int = RIGHT[row]
        for x in range(l, r + 1):
            var fringe := mini(x - l, r - x)
            var ink := COAL if 2 * x + y < 42 else COAL_SHADE
            if y - x in [8, 9, 10] and fringe > 3:
                ink = SOOT
            if fringe == 0 or not _inside(x, y - 1) or not _inside(x, y + 1):
                ink = INK
            elif fringe < 3:
                ink = EDGE if x < 17 and y < 24 else SOOT
            else:
                var line := _distance(Vector2(x, y))
                if line < 3.50:
                    ink = RED if line < 1.95 else RED_DARK
                    if line < 0.82 and (x + y < 31 or y in [23, 24]):
                        ink = ORANGE
                var coal := absi(x * 2 - 31) + absi(y * 2 - 35)
                if coal <= 13:
                    ink = RED_DARK if coal >= 11 else (AMBER if x + y < 34 else ORANGE)
                    if coal <= 4:
                        ink = SUN
            image.set_pixelv(origin + Vector2i(x, y), ink)


static func _inside(x: int, y: int) -> bool:
    var row := y - 2
    return row >= 0 and row < LEFT.size() and x >= LEFT[row] and x <= RIGHT[row]


static func _distance(p: Vector2) -> float:
    var best := INF
    for i in range(1, CURL.size()):
        var closest := Geometry2D.get_closest_point_to_segment(p, CURL[i - 1], CURL[i])
        best = minf(best, p.distance_squared_to(closest))
    return best
