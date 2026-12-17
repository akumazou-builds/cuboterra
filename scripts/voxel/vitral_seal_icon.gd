extends RefCounted
## Arte original do Selo do Prisma: prata facetada ao redor de uma cruz de cristal.

const SIZE := 32
const OUTLINE := Color("#26243a")
const SILVER_DARK := Color("#626883")
const SILVER := Color("#9baec6")
const SILVER_LIGHT := Color("#d6e6ee")
const LEAD := Color("#39324f")
const BLUE_DARK := Color("#3b527b")
const BLUE := Color("#587ca5")
const LILAC_DARK := Color("#514271")
const LILAC := Color("#7d62a0")
const LIGHT_BLUE := Color("#9ed8ee")
const LIGHT_LILAC := Color("#d4b6ec")
const WHITE := Color("#f4f2fc")


static func draw(image: Image, origin: Vector2i) -> void:
    image.fill_rect(Rect2i(origin, Vector2i(SIZE, SIZE)), Color.TRANSPARENT)
    for y in range(2, 30):
        for x in range(2, 30):
            # Coordenadas em meias unidades, mantendo a reflexão no centro de quatro pixels.
            var dx := absi(x * 2 - 31)
            var dy := absi(y * 2 - 31)
            var diagonal := dx + dy
            if diagonal > 36:
                continue
            var silver_edge := diagonal > 29 or maxi(dx, dy) > 23
            var even_quadrant := (x < 16) == (y < 16)
            var ink := BLUE_DARK if even_quadrant else LILAC_DARK
            if (even_quadrant and (x + 2 * y) % 13 == 5) or (not even_quadrant and (2 * x - y) % 15 == 2):
                ink = BLUE if even_quadrant else LILAC
            if dx < 4 or dy < 4 or dx == dy:
                ink = LEAD
            if silver_edge:
                if x + y < 29 or y < 8:
                    ink = SILVER_LIGHT if diagonal > 30 and diagonal <= 34 else SILVER
                else:
                    ink = SILVER if x < 9 or y < 17 else SILVER_DARK
            if diagonal >= 36 or maxi(dx, dy) >= 27:
                ink = OUTLINE

            var reach := maxi(dx, dy)
            var width := mini(dx, dy)
            if reach <= 19 and width <= _arm_width(reach):
                # Eixo horizontal frio e vertical lilás; cada braço tem uma dobra escura.
                var horizontal := dx >= dy
                var upper_face := y <= 15 if horizontal else x <= 15
                if horizontal:
                    ink = LIGHT_BLUE if upper_face else BLUE
                else:
                    ink = LIGHT_LILAC if upper_face else LILAC
                if reach == 19 and width <= 1:
                    ink = WHITE
            if diagonal <= 8:
                ink = WHITE if x + y < 33 else LIGHT_BLUE
            elif diagonal == 10 and reach <= 9:
                ink = LIGHT_LILAC

            image.set_pixelv(origin + Vector2i(x, y), ink)


static func _arm_width(reach: int) -> int:
    if reach >= 19:
        return 1
    if reach >= 15:
        return 5
    if reach >= 11:
        return 3
    return 1
