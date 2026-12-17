extends RefCounted
## Arte original da Maré: duas ondas sob a roda de um portão ameado.

const SIZE := 32
const OUTLINE := Color("#242e36")
const COPPER_SHADE := Color("#825a45")
const COPPER := Color("#b48057")
const COPPER_LIGHT := Color("#dfae7a")
const OXIDE := Color("#5c8f80")
const PANEL := Color("#20464b")
const PANEL_LIGHT := Color("#2d5a5c")
const WHEEL_DARK := Color("#19373b")
const FOAM := Color("#a9d9bf")
const WAVE := Color("#58a79f")
const WAVE_SHADE := Color("#407e7d")
const SWELL := [1, 1, 0, 0, -1, -1, 0, 0, 1, 1, 2, 2]

static func draw(image: Image, origin: Vector2i) -> void:
    image.fill_rect(Rect2i(origin, Vector2i(SIZE, SIZE)), Color.TRANSPARENT)
    for y in range(2, 30):
        for x in range(2, 30):
            if not _inside(x, y):
                continue
            var ink := PANEL if x not in [9, 10, 15, 21, 22] else PANEL_LIGHT
            if not _inside(x - 1, y) or not _inside(x + 1, y) or not _inside(x, y - 1) or not _inside(x, y + 1):
                ink = OUTLINE
            elif y <= 5 or y >= 27 or x in [4, 5, 26, 27]:
                ink = COPPER if x < 17 else COPPER_SHADE
                if (x + 2 * y) % 11 < 3:
                    ink = OXIDE
            if y == 7 and x in [6, 7, 24, 25]:
                ink = COPPER_LIGHT if x < 16 else COPPER
            if y == 25 and x in [6, 25]:
                ink = COPPER
            ink = _wheel(x, y, ink)
            if x >= 6 and x <= 25:
                var first := 20 + int(SWELL[(x - 6) % SWELL.size()])
                var second := 24 + int(SWELL[(x - 1) % SWELL.size()])
                if y == first:
                    ink = FOAM if (x - 6) % 8 < 4 else WAVE
                elif y == first + 1:
                    ink = WAVE
                elif y == second:
                    ink = WAVE if x % 6 < 4 else FOAM
                elif y == second + 1:
                    ink = WAVE_SHADE
            image.set_pixelv(origin + Vector2i(x, y), ink)


static func _inside(x: int, y: int) -> bool:
    if x < 3 or x > 28 or y < 3 or y > 28:
        return false
    if y <= 4 and (x in [3, 28] or (x >= 9 and x <= 12) or (x >= 19 and x <= 22)):
        return false
    if y in [27, 28] and (x < y - 23 or x > 54 - y):
        return false
    return true


static func _wheel(x: int, y: int, under: Color) -> Color:
    var dx := 2 * x - 31
    var dy := 2 * y - 25
    var radius := dx * dx + dy * dy
    if radius >= 232:
        return under
    if radius >= 193:
        return WHEEL_DARK
    if radius >= 115:
        if (absi(dx) <= 3 and dy > 3) or (absi(dy) <= 3 and dx > 3):
            return OXIDE
        return COPPER_LIGHT if dx + dy < 0 else COPPER
    if radius <= 17:
        return COPPER_LIGHT
    if absi(dx) <= 2 or absi(dy) <= 2:
        return COPPER_SHADE if dx + dy > 0 else COPPER
    return WHEEL_DARK
