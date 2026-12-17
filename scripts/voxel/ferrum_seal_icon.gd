extends RefCounted
## Selo da Magnetita: pedra chanfrada, friso ferrugem e três marcas de impacto.

const SIZE := 32
const LEFT := [15, 14, 12, 12, 10, 10, 8, 8, 7, 6, 5, 4, 4, 3, 3, 3, 3, 4, 4, 4, 5, 6, 7, 8, 9, 11, 13, 15]
const RIGHT := [21, 24, 25, 25, 25, 22, 22, 23, 24, 25, 27, 27, 28, 29, 29, 28, 28, 27, 26, 26, 25, 25, 24, 23, 23, 22, 20, 16]
const OUTLINE := Color("#201b25")
const SLAG := Color("#35303b")
const STONE := Color("#49434c")
const STONE_LIT := Color("#5a5159")
const RUST_DARK := Color("#673f38")
const RUST := Color("#a15d3c")
const RUST_LIGHT := Color("#bd774b")
const NOTCH := Color("#5a3534")
const COPPER := Color("#c17a4c")
const BRONZE := Color("#dc9f61")
const HIT := Color("#f1c88d")
const MARK := ["...2...", "..121..", ".13331.", "1234321", ".13331.", "..121..", "...1..."]
const CENTERS := [Vector2i(16, 10), Vector2i(11, 20), Vector2i(21, 20)]


static func draw(image: Image, origin: Vector2i) -> void:
    image.fill_rect(Rect2i(origin, Vector2i(SIZE, SIZE)), Color.TRANSPARENT)
    for row in LEFT.size():
        var y := row + 2
        var l: int = LEFT[row]
        var r: int = RIGHT[row]
        for x in range(l, r + 1):
            var lip := mini(x - l, r - x)
            var ink := STONE if x * 2 + y < 43 else SLAG
            if (x + y in [23, 24, 40] or x * 2 - y in [6, 7]) and lip >= 4:
                ink = STONE_LIT if x < 15 else STONE
            if lip == 0 or not _inside(x, y - 1) or not _inside(x, y + 1):
                ink = OUTLINE
            elif lip < 3 or row in [2, 24, 25]:
                ink = RUST if x < 16 else RUST_DARK
                if (x + y) % 6 < 2 and x < 16:
                    ink = RUST_LIGHT
            elif y >= 24 and x + y >= 39:
                ink = RUST_DARK if x + y > 46 else SLAG
            image.set_pixelv(origin + Vector2i(x, y), ink)
    for at: Vector2i in CENTERS:
        _stamp(image, origin + at - Vector2i(3, 3))


static func _inside(x: int, y: int) -> bool:
    var row := y - 2
    return row >= 0 and row < LEFT.size() and x >= LEFT[row] and x <= RIGHT[row]


static func _stamp(image: Image, origin: Vector2i) -> void:
    for y in MARK.size():
        var row: String = MARK[y]
        for x in row.length():
            var symbol := row[x]
            if symbol == ".":
                continue
            var ink := NOTCH
            match symbol:
                "2": ink = COPPER
                "3": ink = BRONZE
                "4": ink = HIT
            image.set_pixelv(origin + Vector2i(x, y), ink)
