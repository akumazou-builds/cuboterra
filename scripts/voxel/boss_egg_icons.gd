extends RefCounted
## A mesma silhueta, contorno e sombra em grupos de 2×2 dos ovos antigos.
## As marcas são poucos pixels largos, legíveis até na barra rápida.
const SIZE := 32
const PIXEL := Vector2i(2, 2)
const SHELLS := ["ad805e", "89a16b", "8586b9", "698e89", "8c8990", "bb6449", "819799"]
const ACCENTS := ["f4cc83", "e3a099", "b6e0d5", "d6b978", "e0ad79", "ffc282", "efe0ac"]
const DEEP := ["7d5745", "516c50", "64658e", "456e69", "66636c", "903c34", "507578"]
const MARKS := [
    [".......", "...x...", "..xxx..", ".xxxxx.", "..x.x..", "...x...", "......."], # Brocaço: broca
    [".......", "..x.x..", "..xxx..", "...x...", "...x.x.", "..xxx..", "...x..."], # Brota: broto
    ["...x...", "..xox..", ".xooox.", "..xox..", "...x...", "..o.o..", "......."], # Vitral: losango
    [".......", ".x...x.", ".x.x.x.", ".xxxxx.", "..xxx..", ".ooooo.", "......."], # Barão: coroa e água
    [".......", "..xxx..", ".xxxxx.", "..xxx..", "...x...", "..xxx..", "......."], # Ferrúm: martelo
    [".......", "....x..", "..x.x..", "..xxx..", ".xxoxx.", "..xxx..", "......."], # Ardelume: brasa
    [".......", ".x.x.x.", ".xxxxx.", ".oxxxo.", "..xxx..", "..o.o..", "......."], # Odran: diadema
]


static func paint(image: Image, first_tile: int, rows: Array, outline: Color) -> void:
    var columns := image.get_width() >> 5
    if columns <= 0 or first_tile < 0 or first_tile + SHELLS.size() > columns * (image.get_height() >> 5):
        push_error("Atlas sem área para os ovos de invocação.")
        return
    for index in SHELLS.size():
        var tile := first_tile + index
        var origin := Vector2i((tile % columns) * SIZE, floori(float(tile) / float(columns)) * SIZE)
        var shell := Color(SHELLS[index])
        var accent := Color(ACCENTS[index])
        var shade := Color(DEEP[index])
        image.fill_rect(Rect2i(origin, Vector2i(SIZE, SIZE)), Color.TRANSPARENT)
        for y in range(1, 15):
            var width: int = rows[y - 1]
            for x in range(8 - width, 8 + width):
                var color := shell.lightened(.24) if x < 6 else shell.darkened(.22 if x > 9 else .0)
                if x == 8 - width or x == 7 + width or y in [1, 14]:
                    color = outline
                else:
                    var mark := ""
                    if x in range(4, 11) and y in range(4, 11):
                        var row: String = MARKS[index][y - 4]
                        mark = row[x - 4]
                    if mark == "x":
                        color = accent
                    elif mark == "o" or (y == 11 and x in [5, 9]) or (y == 12 and x == 7):
                        color = shade
                image.fill_rect(Rect2i(origin + Vector2i(x, y) * 2, PIXEL), color)
