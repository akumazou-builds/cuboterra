extends RefCounted
## Arte original do selo, em pixels inteiros. Escreve só um quadrado de 32×32.

const SIZE := 32
const HALVES := [5, 7, 9, 10, 11, 12, 12, 13, 13, 13, 13, 13, 13, 13, 13, 13,
    13, 12, 12, 11, 11, 10, 9, 8, 7, 6, 4, 2]
const OUTLINE := Color("#252a27")
const BRONZE_DARK := Color("#694b37")
const BRONZE := Color("#a07950")
const EDGE_LIGHT := Color("#d7ad72")
const FIELD_SHADE := Color("#203e35")
const FIELD := Color("#315749")
const FIELD_LIGHT := Color("#3c6652")
const SPROUT := [Color("#1d332b"), Color("#729653"), Color("#bdd779"), Color("#e2eb9a")]
const ROOT := [Color("#523c31"), Color("#bd8958"), Color("#efc487")]

# Cada coluna representa um pixel: . fundo, L borda, M folha, V veia, C brilho.
const LEAVES := [
    "...............LLLL....",
    "............LLLMMVL....",
    "..LLLLL...LLMMVVVVL....",
    ".LMMMVML.LMMVVVCML.....",
    "..LMMVVMLMMVVCMML......",
    "...LMMVVCMVVCMML.......",
    "....LLMMVCVCMLL........",
    "......LLVVCML..........",
    ".........VVL...........",
    ".........CVL...........",
    ".........CVL...........",
    ".........CVL...........",
]
# r sombra, R bronze, B ouro. As raízes convergem no caule, não são outro ícone.
const ROOTS := [
    ".......rrrBRrr........",
    ".....rrRBBBRRRrr......",
    "....rRBBrrrRRBRRr.....",
    "...rRRrrrRBRrrrRRr....",
    "..rRRr..rBRr...rBRr...",
    "..rRr..rBRr.....rBR...",
    "..rr..rRRr........r...",
    "......rRr.............",
    ".......r..............",
]


static func draw(image: Image, origin: Vector2i) -> void:
    var cell := Rect2i(origin, Vector2i(SIZE, SIZE))
    image.fill_rect(cell, Color.TRANSPARENT)
    for row in HALVES.size():
        var half: int = HALVES[row]
        var y := row + 2
        var above: int = HALVES[row - 1] if row > 0 else 0
        var below: int = HALVES[row + 1] if row + 1 < HALVES.size() else 0
        for x in range(16 - half, 16 + half):
            var side := absi(2 * x - 31)
            var ink := FIELD_SHADE if y >= 20 else FIELD
            if y < 19 and (x + y in [14, 15, 23] or x - y == 9):
                ink = FIELD_LIGHT
            # Erosão da silhueta mantém as escadas e distingue contorno de friso metálico.
            if side >= (half - 1) * 2 or side >= mini(above, below) * 2:
                ink = OUTLINE
            elif side >= (half - 3) * 2 or row in [1, 2, 25, 26]:
                ink = BRONZE_DARK if x - y > 5 or y > 20 else BRONZE
                if (x < 12 or y < 9) and side >= (half - 2) * 2:
                    ink = EDGE_LIGHT
            image.set_pixelv(origin + Vector2i(x, y), ink)
    _stamp(image, origin + Vector2i(5, 7), LEAVES, ".LMVC",
        [Color.TRANSPARENT, SPROUT[0], SPROUT[1], SPROUT[2], SPROUT[3]])
    _stamp(image, origin + Vector2i(5, 18), ROOTS, ".rRB",
        [Color.TRANSPARENT, ROOT[0], ROOT[1], ROOT[2]])


static func _stamp(image: Image, origin: Vector2i, rows: Array, alphabet: String, colors: Array) -> void:
    for y in rows.size():
        var row: String = rows[y]
        for x in row.length():
            var index := alphabet.find(row[x])
            if index > 0:
                image.set_pixelv(origin + Vector2i(x, y), colors[index])
