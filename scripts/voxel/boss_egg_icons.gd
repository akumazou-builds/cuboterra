extends RefCounted
## Original 32 px spawn eggs. Palette order matches the contiguous item atlas slots.
const SIZE := 32
const PALETTES := [
    [0x291e18, 0x78523b, 0xd89956, 0xffdc8b], # Brocaço
    [0x193025, 0x437547, 0xa3bd61, 0xe4db8d], # Dona Brota
    [0x261a42, 0x765eaf, 0x64e3df, 0xffaccf], # Vitral
    [0x3a182c, 0x94375a, 0xde738c, 0xffcc65], # Barão
    [0x24272e, 0x656c78, 0xc0cad4, 0xffac60], # Ferrum
    [0x3c161b, 0xaa3824, 0xff812d, 0xffeb8c], # Ardelume
    [0x14263c, 0x3d6996, 0x81caf0, 0xe7f7ff], # Odran
]


static func paint(image: Image, first_tile: int) -> void:
    var columns := image.get_width() >> 5
    if columns <= 0 or first_tile < 0 or first_tile + PALETTES.size() > columns * (image.get_height() >> 5):
        push_error("Atlas sem área para os ovos de invocação.")
        return
    for i in PALETTES.size():
        var tile := first_tile + i
        var origin := Vector2i((tile % columns) * SIZE, floori(float(tile) / float(columns)) * SIZE)
        var palette: Array = PALETTES[i]
        var outline := Color.hex((palette[0] << 8) | 255)
        var shell := Color.hex((palette[1] << 8) | 255)
        var fleck := Color.hex((palette[2] << 8) | 255)
        var gleam := Color.hex((palette[3] << 8) | 255)
        image.fill_rect(Rect2i(origin, Vector2i(SIZE, SIZE)), Color.TRANSPARENT)
        for y in range(2, 30):
            for x in range(4, 28):
                if not _inside(x, y):
                    continue
                var color: Color = outline
                if _inside(x - 1, y) and _inside(x + 1, y) and _inside(x, y - 1) and _inside(x, y + 1):
                    color = shell.lerp(outline, 0.32) if x > 20 or y > 25 else shell
                    if x < 12 and y < 19:
                        color = color.lerp(fleck, 0.32)
                    var grid := (x >> 2) + 11 * (y >> 2)
                    var h := (grid * 173 + i * 93 + grid * grid * 29) % 101
                    var u := (x + i) & 3
                    var v := (y + (i >> 1)) & 3
                    if h < 44 and (u + v < 4 if i % 2 == 0 else u == 1 or v == 2):
                        color = gleam if h < 12 and u == 1 else fleck
                    if y >= 6 and y <= 8 and x + y == 17:
                        color = gleam
                image.set_pixelv(origin + Vector2i(x, y), color)


static func _inside(x: int, y: int) -> bool:
    var yy := float(y) - 16.0
    var width := 10.0 + yy * 0.18
    return pow((float(x) - 15.5) / width, 2.0) + pow(yy / 14.0, 2.0) <= 1.0
