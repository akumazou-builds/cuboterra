extends RefCounted
## A grade lógica de 32 px sustenta a geometria e as máscaras de recorte.
## O atlas de exibição pode trocar de densidade com o mundo aberto.

const Ids = preload("res://scripts/core/ids.gd")
const TILE_SIZE := 32
const SIZES := [16, 32, 64]
static var display_size := TILE_SIZE
static var _display: Image
const WINDMILL := 366
const WIND_GENERATOR := 367
const HYDRO_GENERATOR := 369
const ELECTRIC_LAMP := 370
const BROCACO_SEAL := 312
const BROTA_SEAL := 313
const VITRAL_SEAL := 314
const BARAO_SEAL := 315
const FERRUM_SEAL := 316
const ARDELUME_SEAL := 317
const ENERGY_OFF := 318
const ENERGY_ON := 319
const PHILOSOPHER_STONE := 320
const ARMOR_TRANSMUTED_FIRST := 321
const BREWING_STAND := 325
const POTION_HEAL := 326
const POTION_BREATH := 327
const POTION_WARD := 328
const ENCHANT_PROTECTION_BOOK := 329
const ENCHANT_RENEWAL_BOOK := 330
const ENCHANT_MINOR_PROTECTION_BOOK := 331
const ENCHANT_MINOR_RENEWAL_BOOK := 332
const INDUSTRIAL_PISTON := 333
const INDUSTRIAL_STICKY := 334
const INDUSTRIAL_BENCH := 335
const INDUSTRIAL_PRESS := 336
const INDUSTRIAL_CRUSHER := 337
const INDUSTRIAL_HOPPER := 338
const INDUSTRIAL_DISPENSER := 339
const INDUSTRIAL_SWITCH := 340
const INDUSTRIAL_REPEATER := 341
const INDUSTRIAL_INVERTER := 342
const INDUSTRIAL_PLATE := 343
const INDUSTRIAL_BUTTON := 344
const INDUSTRIAL_CABLE := 345
const INDUSTRIAL_HOIST := 346
const BOSS_EGG_FIRST := 347
const MINE_TRACK := 354
const MINECART := 355
const POWERED_TRACK := 356
const MILK := 357
const RailIcons = preload("res://scripts/voxel/rail_icons.gd")
const EGG_ROWS := [2,3,4,4,5,5,6,6,6,6,6,5,4,2]
const EGG_OUTLINE := Color("#422635")
const BossEggIcons = preload("res://scripts/voxel/boss_egg_icons.gd")
const ATLAS_SIZE := TILE_SIZE * 16

const AtlasData = preload("res://scripts/voxel/atlas_data.gd")
const BrotaSealIcon = preload("res://scripts/voxel/brota_seal_icon.gd")
const VitralSealIcon = preload("res://scripts/voxel/vitral_seal_icon.gd")
const BaraoSealIcon = preload("res://scripts/voxel/barao_seal_icon.gd")
const FerrumSealIcon = preload("res://scripts/voxel/ferrum_seal_icon.gd")
const ArdelumeSealIcon = preload("res://scripts/voxel/ardelume_seal_icon.gd")

# Blocos
const GRASS_TOP := 0
const GRASS_SIDE := 1
const DIRT := 2
const STONE := 3
const SAND := 4
const GRAVEL := 5
const SNOW := 6
const SNOW_SIDE := 7
const SANDSTONE_TOP := 8
const SANDSTONE_SIDE := 9
const COAL_ORE := 10
const IRON_ORE := 11
const GOLD_ORE := 12
const DIAMOND_ORE := 13
const COPPER_ORE := 14
const OAK_LOG_SIDE := 15
const OAK_LOG_TOP := 16
const PINE_LOG_SIDE := 17
const PINE_LOG_TOP := 18
const PLANKS := 19
const LEAVES := 20
const LEAVES_PINE := 21
const POLISHED := 22
const BRICKS := 23
const GLASS := 24
const WOOD_BLOCK := 25
const SAND_BLOCK := 26
const WATER := 27
const TORCH := 28
const BENCH_TOP := 29
const BENCH_SIDE := 30
const FURNACE_TOP := 31
const FURNACE_SIDE := 32
const CHEST_TOP := 33
const CHEST_SIDE := 34
const BEDROCK := 35
const FLOWER_RED := 36
const FLOWER_YELLOW := 37
const TALL_GRASS := 38
const DEAD_BUSH := 39
const BERRY_BUSH := 40
const DEBORITE_ORE := 41
const PLATINUM_ORE := 42
const MYCELIUM := 43
const MUSHROOM_RED := 44
const MUSHROOM_BROWN := 45
const MUSHROOM_STEM := 46
const MUSHROOM_CAP := 47
# Itens
const STICK := 48
const COAL := 49
const IRON_INGOT := 50
const GOLD_INGOT := 51
const COPPER_INGOT := 52
const DIAMOND := 53
const BRICK := 54
const APPLE := 55
const RAW_MEAT := 56
const COOKED_MEAT := 57
const BERRIES := 58
const PICK_WOOD := 59
const PICK_STONE := 60
const PICK_IRON := 61
const AXE_WOOD := 62
const AXE_STONE := 63
const AXE_IRON := 64
const SHOVEL_WOOD := 65
const SHOVEL_STONE := 66
const SHOVEL_IRON := 67
const SWORD_WOOD := 68
const SWORD_STONE := 69
const SWORD_IRON := 70
const DEBORITE := 71
const PLATINUM_INGOT := 72
const WOOL := 73
# Ícones de interface
const HEART_FULL := 80
const HEART_HALF := 81
const HEART_EMPTY := 82
const FOOD_FULL := 83
const FOOD_HALF := 84
const FOOD_EMPTY := 85
const BUBBLE := 86
const MOB_FACE := 96
const MOB_SKIN := 97
const MOB_COAT := 98
const MOB_CLOTH := 99
const MOB_BOOT := 100
const MOB_COAT_FRONT := 101
const PLAYER_FACE := 112
const PLAYER_SKIN := 113
const PLAYER_JACKET := 114
const PLAYER_JACKET_FRONT := 115
const PLAYER_DENIM := 116
const PLAYER_BOOT := 117
const PLAYER_HAIR := 118
const MAPLE_AMBER := 74
const MAPLE_SCARLET := 75
const LAVENDER := 76
const LONG_GRASS := 119
const LONG_GRASS_TOP := 120
const TULAMEENITE := 121
const ARMOR_FIRST := 128
const CHERRY_LOG := 184
const CHERRY_LEAVES := 185

const CUSTOM_ATLAS := "user://cuboterra_atlas.png"
static var _original: Image
static var _image: Image = null
static var _texture: ImageTexture = null
static var _icons: Dictionary = {}


# Células livres nos pacotes antigos. Respeita desenhos fornecidos pelo jogador.
static func _icons_013(image: Image, original := false) -> void:
    _phase3_tiles(image)
    var shells := {207:"74a348",208:"dedbd0",183:"d57d43",186:"c9853d",
        173:"eee2c5",174:"b77b58",175:"725242",176:"a35b32",177:"d6f3ff",
        178:"c49062",179:"b7a3a0",180:"ad6435",181:"ffc43e",182:"439789"}
    for tile: int in shells.keys()+[205,206,187,188,189,190,191]:
        var start := Vector2i((tile & 15)*32, (tile >> 4)*32)
        if original and tile in range(173,183):
            image.fill_rect(Rect2i(start,Vector2i(32,32)),Color.TRANSPARENT)
        if image.get_region(Rect2i(start, Vector2i(32,32))).get_used_rect().has_area():
            continue
        if tile==191:
            for y in range(1,15):
                var w := mini(6,16-y)
                for x in range(8-w,8+w):
                    var c := Color("98532b" if x%3==0 else "c47b36")
                    if x in [8-w,7+w] or y in [1,14]:
                        c = Color("343144")
                    elif x in [9-w,6+w] or y==2:
                        c = Color("adb3bc")
                    elif x in [7,8] or y in [6,7]:
                        c = Color("f7cc67")
                    image.fill_rect(Rect2i(start+Vector2i(x,y)*2,Vector2i(2,2)),c)
            continue
        if tile in [187,188,189,190]:
            _meal(image,start,tile)
            continue
        if tile not in [205,206]:
            var shell: Color = Color(shells[tile])
            var outline := EGG_OUTLINE
            for y in range(1,15):
                var width: int = EGG_ROWS[y-1]
                if tile == 186:
                    width = [1,1,4,6,6,5,5,5,5,4,4,3,2,1][y-1]
                for x in range(8-width,8+width):
                    var color := shell.lightened(.24) if x < 6 else shell.darkened(.22 if x > 9 else .0)
                    if x in [8-width,7+width] or y in [1,14]:
                        color = outline
                    elif tile == 186:
                        if y <= 5:
                            color = Color("#76422c")
                    elif (x in [4,5,9,10] and y in [7,8]) or (x in [7,8] and y == 10):
                        color = outline
                    elif tile in [173,174,175,176,178,179,180,181,182,177]:
                        if tile == 181 and y in [5,11,12]:
                            color = outline
                        elif tile == 177 and y == 9 and x in [7,8,9]:
                            color = Color("ed742d")
                        elif tile == 174 and ((x<7 and y<6) or (x>8 and y>10)):
                            color = Color("fff1cd")
                        elif tile == 175 and y in [4,5] and abs(2*x-15)>4:
                            color = Color("ebcd94")
                        elif tile in [176,178] and y<=6 and x in [6,7,8]:
                            color = Color("fff1cd" if tile==176 else "693d33")
                        elif tile == 180 and y<7 and (x+2*y)%4==0:
                            color = Color("ffe4ab")
                        elif tile == 179 and x in [6,9] and y<6:
                            color = Color("f9a7ad")
                        elif tile == 182 and y>10:
                            color = Color("a7daba")
                        elif tile == 173 and y in [6,7,8,9,10] and x in range(4,12):
                            color = Color("a57661")
                        elif tile in [174,175,176,178,179,180] and y in [10,11,12] and x in range(5,11):
                            color = Color("edb69a" if tile in [174,175,179] else "f7d299")
                    elif tile == 208 and y in [11,12] and x in [5,7,9]:
                        color = outline
                    elif tile == 183 and y >= 10:
                        color = Color("#ffe2af")
                    elif tile == 207 and y <= 4:
                        color = Color("#324e38")
                    image.fill_rect(Rect2i(start+Vector2i(x,y)*2,Vector2i(2,2)),color)
            continue
        for i in range(14):
            if tile == 205:
                var x := 4 + absi(2*i-13)*absi(2*i-13)/20.0
                image.fill_rect(Rect2i(start + Vector2i(24,2+i*2),Vector2i(1,2)), Color("#f3d59a"))
                image.fill_rect(Rect2i(start + Vector2i(int(x)*2-4,2+i*2),Vector2i(6,3)),Color("#502631"))
                image.fill_rect(Rect2i(start + Vector2i(int(x)*2-3,2+i*2),Vector2i(3,2)),Color("#59c3bc" if i in [6,7] else "#dc9248"))
            else:
                image.fill_rect(Rect2i(start+Vector2i(2+i*2,27-i*2),Vector2i(3,3)), Color("#c99056"))
                if i < 4:
                    image.fill_rect(Rect2i(start+Vector2i(1+i*2,23-i*2),Vector2i(3,6)),Color("#aa3635"))
                if i >= 10:
                    image.fill_rect(Rect2i(start+Vector2i(i*2,2),Vector2i(30-i*2,2*(i-9))),Color("#a8dada"))


static func _phase3_tiles(image: Image) -> void:
    var books := ["934039","508486","d49b46","495373","709052","b76045"]
    for tile in [78,79,95,110]:
        var base := Vector2i((tile & 15)*32,(tile >> 4)*32)
        if image.get_region(Rect2i(base,Vector2i(32,32))).get_used_rect().has_area():
            continue
        for y in range(16):
            for x in range(16):
                var ink := Color("40271f")
                if tile == 78:
                    if x not in [0,7,8,15] and y not in [0,15]:
                        ink = Color("8f502f" if x in [1,6,9,14] or y in [1,7,14] else ("b57640" if x%3 else "a86838"))
                    if x in [6,9] and y in [8,9]:
                        ink = Color("ffca62")
                elif tile == 79:
                    if y in [0,7,14,15] or x in [0,15]:
                        ink = Color("be834b" if y in [0,7,14] else "74412a")
                    elif x%5 != 0 and y%7 >= 1+(x+(1 if y>7 else 0))%3:
                        ink = Color(books[(x + (3 if y>7 else 0))%6])
                        if y%7 == 5:
                            ink = ink.lightened(.32)
                else:
                    if y < 2 or y > 14 or x < 2 or x > 13:
                        continue
                    var edge := 2 + (y >> 3)
                    if x < edge or x > 15-edge:
                        continue
                    ink = Color("394455")
                    if x > edge and x < 15-edge and y in range(3,14):
                        ink = Color("647386" if y < 6 else ("deebef" if x < 6 else "95aaba"))
                        if tile == 110 and y < 6:
                            ink = Color("6eddfa" if y == 3 else "2676c4")
                    if y == 7 or (x in [3,12] and y in [5,6]):
                        ink = Color("536279")
                image.fill_rect(Rect2i(base+Vector2i(x,y)*2,Vector2i(2,2)),ink)


static func _meal(image: Image, start: Vector2i, tile: int) -> void:
    var edge := Color("512b28")
    for y in range(3,14):
        var width: int = [2,4,5,6,7,7,7,7,6,5,4][y-3]
        if tile != 187:
            width = [0,0,3,6,7,7,7,6,6,5,4][y-3]
        for x in range(8-width,8+width):
            var c := Color("dc8238") if y<11 else Color("ab5028")
            if tile==187 and (x+y)%5<2 and y<10:
                c = Color("ffda84")
            if tile!=187 and y<10:
                c = Color("f7c75b")
                if y>=6 and y<=8 and x>2 and x<13:
                    c = Color(["bd3826","88345e","99512e"][tile-188])
                    if (3*x+y)%5==1:
                        c = Color("ffb050" if tile!=190 else "add161")
            if tile==190 and y>=10:
                c = Color("589495" if y==10 else "326070")
            if x in [8-width,7+width] or y==13 or y==(3 if tile==187 else 5):
                c = edge
            image.fill_rect(Rect2i(start+Vector2i(x,y)*2,Vector2i(2,2)),c)


# Mantém o formato dos pacotes de entrada. Só a textura em memória ganha linhas.
static func _expanded(base: Image) -> Image:
    var out := Image.create(512,1024,false,Image.FORMAT_RGBA8)
    out.blit_rect(base,Rect2i(0,0,512,512),Vector2i.ZERO)
    for y in range(4,29):
        for x in range(7,25):
            var neck := y < 12
            if neck and (x < 12 or x > 19):
                continue
            var ink := Color("faf4de" if y > 14 else "b6dce3")
            if x in [7,24] or y == 28 or (neck and x in [12,19]):
                ink = Color("557183")
            if y < 8:
                ink = Color("966036")
            out.set_pixel((MILK & 15)*32+x,(MILK >> 4)*32+y,ink)
    for tile: int in [111,125,126,127] + range(256,312):
        var dst := Vector2i((tile & 15)*32,(tile >> 4)*32)
        if tile < 256 and base.get_region(Rect2i(dst,Vector2i(32,32))).get_used_rect().has_area():
            continue
        var wood := tile >= 296
        var variant: int = (tile-296)%4 if wood else (tile-256)%10
        var tone := Color(Ids.WOOD_TONES[variant]) if wood else Color(Ids.PAINTS[maxi(0,variant)])
        var source := PLANKS
        if tile == 111 or tile == 125:
            source = OAK_LOG_SIDE
            tone = Color("e0d8c0" if tile == 111 else "523529")
        elif tile == 126 or tile == 127:
            source = FLOWER_RED
            tone = Color("608afe" if tile == 126 else "fff5de")
        elif tile >= 308:
            source = 171
        elif tile >= 304:
            source = 123
        elif tile >= 300:
            source = 253
        elif tile < 266:
            source = WOOL
        elif tile < 276:
            source = GLASS
        elif tile < 286:
            source = STONE
        var src := Vector2i((source & 15)*32,(source >> 4)*32)
        for y in range(32):
            for x in range(32):
                var c := base.get_pixelv(src+Vector2i(x,y))
                var pixel := tone * (.64 + c.v*.57)
                pixel.a = c.a
                if tile == 126 or tile == 127:
                    if c.g > c.r:
                        pixel = c
                elif tile == 111 and (x+3*y)%21 < 6 and y%9 < 2:
                    pixel = Color("453833")
                elif tile >= 266 and tile < 276:
                    pixel.a = .42 + c.a*.44
                    if c.a > .6:
                        pixel = pixel.lightened(.26)
                elif tile >= 286 and tile < 296:
                    var dx := absi(x-16)
                    if y < 7 or y > 26 or dx > mini(13, 3 + y - 7):
                        continue
                    pixel = tone.lightened(.24) if x+y < 27 else tone
                    if y >= 23 or dx >= 12:
                        pixel = tone.darkened(.35)
                elif tile >= 300 and tile < 308:
                    if x in [1,2,29,30] or y in [2,29] or (variant == 1 and absi(x-y)<2) or (variant == 2 and x%8==0) or (variant == 3 and y in [8,23]):
                        pixel = tone.darkened(.45)
                    if x in [24,25,26] and y in [16,17,18]:
                        pixel = Color("ffcc65")
                out.set_pixelv(dst+Vector2i(x,y),pixel)
    _brocaco_seal(out)
    BrotaSealIcon.draw(out, Vector2i((BROTA_SEAL & 15) * TILE_SIZE, (BROTA_SEAL >> 4) * TILE_SIZE))
    VitralSealIcon.draw(out, Vector2i((VITRAL_SEAL & 15) * TILE_SIZE, (VITRAL_SEAL >> 4) * TILE_SIZE))
    BaraoSealIcon.draw(out, Vector2i((BARAO_SEAL & 15) * TILE_SIZE, (BARAO_SEAL >> 4) * TILE_SIZE))
    FerrumSealIcon.draw(out, Vector2i((FERRUM_SEAL & 15) * TILE_SIZE, (FERRUM_SEAL >> 4) * TILE_SIZE))
    ArdelumeSealIcon.draw(out, Vector2i((ARDELUME_SEAL & 15) * TILE_SIZE, (ARDELUME_SEAL >> 4) * TILE_SIZE))
    _energy_tile(out, ENERGY_OFF, false)
    _energy_tile(out, ENERGY_ON, true)
    _philosopher_stone(out)
    _transmuted_armor(out)
    _brewing_tiles(out)
    _enchant_books(out)
    _industrial_tiles(out)
    BossEggIcons.paint(out, BOSS_EGG_FIRST, EGG_ROWS, EGG_OUTLINE)
    RailIcons.paint(out, MINE_TRACK)
    _windmill(out,TILE_SIZE)
    return out


static func _energy_tile(image: Image, tile: int, powered: bool) -> void:
    # Gerador do atlas expandido: ardósia rebocada, contatos de cobre e louça com visor.
    var p := Vector2i((tile & 15) * TILE_SIZE, (tile >> 4) * TILE_SIZE)
    image.fill_rect(Rect2i(p, Vector2i(32, 32)), Color("34373d"))
    image.fill_rect(Rect2i(p + Vector2i(2, 2), Vector2i(28, 28)), Color("5a5c61"))
    image.fill_rect(Rect2i(p + Vector2i(2, 2), Vector2i(28, 2)), Color("74777a"))
    image.fill_rect(Rect2i(p + Vector2i(2, 28), Vector2i(28, 2)), Color("48494f"))
    for stone: Vector2i in [Vector2i(4, 8), Vector2i(23, 6), Vector2i(6, 24), Vector2i(24, 23)]:
        image.fill_rect(Rect2i(p + stone, Vector2i(4, 2)), Color("505258"))
    for side: int in [4, 22]:
        image.fill_rect(Rect2i(p + Vector2i(side, 13), Vector2i(6, 8)), Color("54362b"))
        image.fill_rect(Rect2i(p + Vector2i(side, 13), Vector2i(6, 3)), Color("a76643"))
    image.fill_rect(Rect2i(p + Vector2i(7, 7), Vector2i(18, 18)), Color("4b352d"))
    image.fill_rect(Rect2i(p + Vector2i(8, 8), Vector2i(16, 16)), Color("b4704d"))
    image.fill_rect(Rect2i(p + Vector2i(8, 8), Vector2i(16, 2)), Color("deaa71"))
    image.fill_rect(Rect2i(p + Vector2i(8, 22), Vector2i(16, 2)), Color("794b38"))
    image.fill_rect(Rect2i(p + Vector2i(11, 11), Vector2i(10, 10)), Color("232c31"))
    image.fill_rect(Rect2i(p + Vector2i(12, 12), Vector2i(8, 8)), Color("f4b34b" if powered else "39525b"))
    if powered:
        image.fill_rect(Rect2i(p + Vector2i(14, 13), Vector2i(4, 6)), Color("ffee9c"))
        image.fill_rect(Rect2i(p + Vector2i(13, 15), Vector2i(6, 2)), Color("ffee9c"))
    else:
        image.fill_rect(Rect2i(p + Vector2i(13, 15), Vector2i(6, 2)), Color("68818a"))


static func _philosopher_stone(image: Image) -> void:
    # Pedra magenta lapidada com aro alquímico de ouro: deixa o fundo transparente.
    var p := Vector2i((PHILOSOPHER_STONE & 15) * TILE_SIZE, (PHILOSOPHER_STONE >> 4) * TILE_SIZE)
    var widths := [2, 4, 5, 6, 6, 6, 6, 6, 5, 4, 3, 2]
    for j in range(widths.size()):
        var y := j + 2
        var half_width: int = widths[j]
        for x in range(8 - half_width, 8 + half_width):
            var ink := Color("a12b65")
            var left := 8 - half_width
            var right := 7 + half_width
            if x == left or x == right or j == 0 or j == widths.size() - 1:
                ink = Color("562738")
            elif x == left + 1 or x == right - 1 or j == 1 or j == widths.size() - 2:
                ink = Color("ffd583" if x < 8 and y < 9 else "bf784b")
            elif x + y < 15:
                ink = Color("ea689e")
            elif x - y > 2 or y > 9:
                ink = Color("6d204a")
            if (x == 7 and y in [5, 6, 7, 8, 9]) or (x in [5, 6, 8, 9] and y == 7):
                ink = Color("ffd0b8" if x == 7 and y == 7 else "f38db5")
            image.fill_rect(Rect2i(p + Vector2i(x, y) * 2, Vector2i(2, 2)), ink)


static func _transmuted_armor(image: Image) -> void:
    # Quatro silhuetas, grafite com placas violetas e inlay de ouro envelhecido.
    var shapes := [
        ["....ooooooo.....", "...ogggggggo....", "..oggggvgGggo...", "..oggffvfgGgo...", "..oggaavagggo...", "..odooooooogo...", "..odooooooogo...", "..odggggggdgo...", "..odgoooogdgo...", "...oo....ooo...."],
        ["..ooo.....ooo...", ".ogggooooooggo..", "ogofvggggvfoggo.", "ogggfvvvvfggggo.", ".odoofGGfooogo..", "..odggooggdoo...", "..odaggggado....", "..odgvvvvddo....", "..odddggdddo....", "...oooooooo....."],
        ["...oooooooo.....", "..oggaaaaggdo...", "..oggggggggdo...", "..oggvvggvgdo...", "..ogfvfofvgdo...", "..odggdodggdo...", "..odavdodvado...", "..odggdodggdo...", "..odggd.dggdo...", "...oooo.oooo...."],
        ["...oooo.oooo....", "..ogggo.ogggo...", "..ogvgo.ogvgo...", "..ogvgo.ogvgo...", "..oddgo.oggdo...", "..odago.ogado...", "..ogggo.oggdo...", ".ogggdo.oggddo..", ".offddo.oddfoo..", ".oooooo.oooooo.."],
    ]
    var inks := {
        "o": Color("242333"), "d": Color("41394e"), "g": Color("66607a"),
        "v": Color("a17cb3"), "f": Color("aaa0bd"), "a": Color("c39465"), "G": Color("f4cb83"),
    }
    for piece in range(shapes.size()):
        var tile := ARMOR_TRANSMUTED_FIRST + piece
        var p := Vector2i((tile & 15) * TILE_SIZE, (tile >> 4) * TILE_SIZE)
        var shape: Array = shapes[piece]
        for y in range(shape.size()):
            var row: String = shape[y]
            for x in range(row.length()):
                if row[x] != ".":
                    image.fill_rect(Rect2i(p + Vector2i(x, y + 3) * 2, Vector2i(2, 2)), inks[row[x]])


static func _brewing_tiles(image: Image) -> void:
    var p := Vector2i((BREWING_STAND & 15) * TILE_SIZE, (BREWING_STAND >> 4) * TILE_SIZE)
    var stand := [".......gg.......", ".......ga.......", "....o..ga..o....", "...ozooagoozo...", "...ozwogaozwo...", "...ozwogaowzo...", "....oooagooo....", ".....ooagoo.....", "......ogao......", "..oooooooooooo..", "..ogagagagagao..", "..oogggggggooo..", "...go......og..."]
    var ink := {"o": Color("362937"), "g": Color("765442"), "a": Color("dba66b"), "z": Color("61abb2"), "w": Color("c9e7da")}
    for y in range(stand.size()):
        for x in range(stand[y].length()):
            var pixel: String = stand[y][x]
            if pixel != ".":
                image.fill_rect(Rect2i(p + Vector2i(x, y + 2) * 2, Vector2i(2, 2)), ink[pixel])
    var bottle := ["......oooo......", "......occo......", "......oooo......", "......owzo......", "......owzo......", ".....oozzoo.....", "....owzzzzoo....", "...owzzzzzzoo...", "...owlllllloo...", "...ollllllloo...", "...ollllllloo...", "...odllllldoo...", "....odddddoo....", ".....oooooo....."]
    var symbols := [
        [Vector2i(7, 10), Vector2i(8, 10), Vector2i(9, 10), Vector2i(8, 9), Vector2i(8, 11)],
        [Vector2i(7, 8), Vector2i(8, 8), Vector2i(6, 9), Vector2i(9, 9), Vector2i(7, 10), Vector2i(8, 10), Vector2i(6, 11)],
        [Vector2i(6, 9), Vector2i(7, 9), Vector2i(8, 9), Vector2i(9, 9), Vector2i(6, 10), Vector2i(9, 10), Vector2i(7, 11), Vector2i(8, 11)],
    ]
    for i in range(3):
        var tile := POTION_HEAL + i
        p = Vector2i((tile & 15) * TILE_SIZE, (tile >> 4) * TILE_SIZE)
        var liquid: Color = [Color("c4506a"), Color("4187aa"), Color("b88b43")][i]
        var colors := {"o": Color("34273e"), "c": Color("b87b52"), "z": Color("83a5b1"), "w": Color("e4ebdf"),
            "l": liquid, "d": liquid.darkened(0.27)}
        for y in range(bottle.size()):
            for x in range(bottle[y].length()):
                var pixel: String = bottle[y][x]
                if pixel != ".":
                    image.fill_rect(Rect2i(p + Vector2i(x, y + 1) * 2, Vector2i(2, 2)), colors[pixel])
        for mark: Vector2i in symbols[i]:
            image.fill_rect(Rect2i(p + (mark + Vector2i(0, 1)) * 2, Vector2i(2, 2)), Color("fff1c7"))


static func _enchant_books(image: Image) -> void:
    var stamps := [
        ["ohoohoo", "occccco", ".occco.", ".occco.", "..oco..", "...o..."],
        ["....hoo", "...hcco", "..hccco", ".hccco.", "hccoo..", "hoo...."],
        [".ooo.", "occco", ".oco.", "..o.."],
        ["...cc", "..cco", ".cco.", "oo..."],
    ]
    for i in range(stamps.size()):
        var tile := ENCHANT_PROTECTION_BOOK + i
        var p := Vector2i((tile & 15) * TILE_SIZE, (tile >> 4) * TILE_SIZE)
        var leather: Color = [Color("426e9a"), Color("4c7a58"), Color("795744"), Color("777449")][i]
        var badge: Color = [Color("9ed7eb"), Color("a5dd88"), Color("bdc5c7"), Color("ced292")][i]
        var margin := 2 if i >= 2 else 0
        image.fill_rect(Rect2i(p + Vector2i(4 + margin, 4 + margin), Vector2i(24 - 2 * margin, 24 - 2 * margin)), Color("36283d"))
        image.fill_rect(Rect2i(p + Vector2i(6 + margin, 20), Vector2i(20 - 2 * margin, 6 - margin)), Color("ead8b2"))
        image.fill_rect(Rect2i(p + Vector2i(6 + margin, 24 - margin), Vector2i(20 - 2 * margin, 2)), Color("c2ab91"))
        image.fill_rect(Rect2i(p + Vector2i(6 + margin, 4 + margin), Vector2i(20 - 2 * margin, 18 - margin)), leather)
        image.fill_rect(Rect2i(p + Vector2i(6 + margin, 4 + margin), Vector2i(20 - 2 * margin, 2)), leather.lightened(0.25))
        image.fill_rect(Rect2i(p + Vector2i(7 + margin, 5 + margin), Vector2i(3, 19 - 2 * margin)), leather.darkened(0.33))
        var shades := {"o": leather.darkened(0.38), "c": badge, "h": Color("fff0bd")}
        var stamp: Array = stamps[i]
        for y in range(stamp.size()):
            for x in range(stamp[y].length()):
                var pixel: String = stamp[y][x]
                if pixel != ".":
                    image.fill_rect(Rect2i(p + Vector2i(12 + margin + x * 2, 8 + margin + y * 2), Vector2i(2, 2)), shades[pixel])


static func _industrial_tiles(image: Image) -> void:
    # Kits com perfis próprios: cabeça móvel, travessa, fuso, rolos, tremonha e boca.
    var piston := ["....oooooooo....", "...ohhhhhhhho...", "...oiiiiiiiio...", "....oooiiooo....",
        "......ohio......", "......oioo......", "...oooiiiooo....", "..ohbbbbbbhho...",
        "..oicccccciio...", "..oicceeeciio...", "..ommmmmmmmmo...", "...ooooooooo...."]
    var sticky := ["....oooooooo....", "...oGGgGGgGgo...", "...oggggggggo...", "....oooiiooo....",
        "......ohio......", "......oioo......", "...oooiiiooo....", "..ohbbbbbbhho...",
        "..oicccccciio...", "..oicceeeciio...", "..ommmmmmmmmo...", "...ooooooooo...."]
    var bench := [".......oo.......", "......ohio......", ".....oehio......", ".....oeeio......",
        "..oooiiiioooo...", ".ohhhhhhhhhhho..", ".obccccccccbbo..", ".ommmmmmmmmmmo..",
        "..oio...omio....", "..oio...omio....", "..oiooooomio....", "..oooooooooo...."]
    var press := ["...oooooooooo...", "..ohhhhhhhhhho..", "..oibbbbbbciio..", "..oioohiooomio..",
        "..oio.oio..mio..", "..oio.oho..mio..", "..oioohho..mio..", "..oioiiio..mio..",
        "..oioooo...mio..", "..obiibbbiiiio..", "..oimmmmmmmioo..", "...oooooooooo..."]
    var crusher := ["..oooooooooooo..", ".oiihhhhhhhhiio.", ".oicohiooihocio.", ".oioohhbbhhooio.",
        ".oihbbhbbhbbhio.", ".oihbbhbbhbbhio.", ".oiooiiooiiooio.", ".oicoooooooooio.",
        "..oibbccccccico.", "...oohhhhhhooo..", "....ommmmmo.....", ".....ooooo......"]
    var hopper := ["...oooooooooo...", "..ohhhhhhhhhho..", "..oimmmmmmmhio..", "..ohmmmmmmihio..",
        "...oimmmmihoo...", "....oiimihoo....", ".....oihhoo.....", "......ohio......",
        "......oiio......", "......oeeo......", "......oooo......"]
    var dispenser := ["...ooooooooo....", "..obhhhhhhibo...", ".ohbbbbbbbiioo..", ".oicmmmmmciiio..",
        ".oicommmociiio..", ".oicommmociiio..", ".oicmmmmmciiio..", ".oicccceeciiio..",
        ".ohbcccccehhio..", "..oimmmmmmmioo..", "...ooooooooo...."]
    var lever := ["..........ooo...", ".........occo...", "........ocbo....", ".......ocbo.....",
        "......ocbo......", ".....ohho.......", "....ohiooo......", "...obbbboooo....",
        "..ohhhhhhhhho...", "..oieeeiiiioo...", "...ooooooooo...."]
    var repeater := ["....oo....oo....", "...oeeo..oeeo...", "...oeeo..oeeo...", "...oiio..oiio...",
        "..obbbboobbbbo..", ".ohhhhhhhhhhho..", ".oicccccccciio..", ".oiccbbeecciio..",
        ".oimmmmmmmmiio..", "..ooooooooooo..."]
    var inverter := ["......oooo......", ".....obbbbo.....", ".....obccbo.....", ".....occcco.....",
        "......oiio......", "......oiio......", ".....ohihho.....", "...oobbiboooo...",
        "..ohhhhhhhhho...", "..oiciemcccio...", "...ooooooooo...."]
    var plate := ["................", "................", "...oooooooooo...", "..ohhhhhhhhhho..",
        ".ohiiiiiiiiiho..", ".ohhhhhhhhhhho..", ".omoboiobomomo..", ".omoboiobomomo..",
        ".oimmmmmmmmmio..", "..ooooooooooo..."]
    var button := ["................", "................", "....ooooooo.....", "...ooiiiiioo....",
        "..oiobbbbboio...", "..oiohbbbcoio...", "..oiohbbccoio...", "..oioooooooio...",
        "..ommmmmmmmmo...", "...ooooooooo...."]
    var cable := ["...oooooooooo...", "..obbbbbbbbbbo..", ".obbooooooobbo..", ".obo......obbo..",
        ".obo.oooo.obbo..", ".obo.obbo.obbo..", ".obooobbo.obbo..", "..obbbboo.obbo..",
        "...oooo...oboo..", "..........ohio..", "..........oooo.."]
    var hoist := ["...oooooooooo...", "..ohhhhhhhhho...", "..oiimmoooiio...", "..oio..obo.iio..",
        "..oio..obo..io..", "..oio..oho..io..", "..oio.oiho..io..", "..oio.ohoo..io..",
        "..oio..oo...io..", "..ohhhhhhhhhho..", "..obcbcbcbcbbo..", "...oooooooooo..."]
    var shapes := [piston, sticky, bench, press, crusher, hopper, dispenser, lever, repeater, inverter, plate, button, cable, hoist]
    var inks := {"o": Color("292632"), "i": Color("606977"), "h": Color("a9aeb6"),
        "m": Color("343844"), "c": Color("875c45"), "b": Color("c68d62"),
        "g": Color("6a984a"), "G": Color("b1c970"), "e": Color("83d2c0")}
    for i in range(shapes.size()):
        var tile := INDUSTRIAL_PISTON + i
        var start := Vector2i((tile & 15) * TILE_SIZE, (tile >> 4) * TILE_SIZE)
        var shape: Array = shapes[i]
        for y in range(shape.size()):
            var row: String = shape[y]
            for x in range(row.length()):
                if row[x] != ".":
                    image.fill_rect(Rect2i(start + Vector2i(x, y + 2) * 2, Vector2i(2, 2)), inks[row[x]])


static func _brocaco_seal(image: Image) -> void:
    # Bronze partido e suporte de pedra em arte original de 32 px.
    var origin := Vector2i((BROCACO_SEAL & 15) * TILE_SIZE, (BROCACO_SEAL >> 4) * TILE_SIZE)
    for y in range(2, 30):
        for x in range(2, 30):
            var r := Vector2i(x - 16, y - 16)
            var roundness := r.length_squared()
            if roundness > 188:
                continue
            var ink := Color("#473337") if roundness > 147 else Color("#6d5150")
            if y in [8, 9] and x in range(12, 20):
                ink = Color("#f2c67b")
            if y in range(10, 22) and absi(r.x) <= mini(8, (y - 8) / 2 + 2):
                ink = Color("#f2c67b" if x < 15 else "#c88b46")
                if x == 17 + (y - 10) / 4 - (2 if y > 15 else 0):
                    ink = Color("#5f3843")
            if y in [22, 23] and x in range(8, 25):
                ink = Color("#f2c67b" if y == 22 else "#a97242")
            if y in [24, 25] and x in [15, 16]:
                ink = Color("#e7aa58")
            image.set_pixelv(origin + Vector2i(x, y), ink)


static func _windmill(image: Image, pixels: int) -> void:
    var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/windmill.json"))
    var start := Vector2i(WINDMILL % 16,WINDMILL >> 4)*pixels
    for y in pixels:
        var row: String = data.icon[y*32/pixels]
        for x in pixels:
            var key := row[x*32/pixels]
            image.set_pixelv(start+Vector2i(x,y),Color.TRANSPARENT if key=="." else Color(data.palette[key]))


static func _energy_items(image: Image, pixels: int) -> void:
    var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/energy_items.json"))
    for index in data.icons.size():
        if index == 1: # Tile 368 reserved, the existing mill sail is reused.
            continue
        var tile: int = WIND_GENERATOR + index
        var start := Vector2i(tile % 16, tile >> 4) * pixels
        for y in pixels:
            var row: String = data.icons[index][y * 16 / pixels]
            for x in pixels:
                var key := row[x * 16 / pixels]
                image.set_pixelv(start + Vector2i(x, y), Color.TRANSPARENT if key == "." else Color(data.palette[key]))


static func _stock(pixels: int) -> Image:
    var front: String = AtlasData.PNG_64 if pixels == 64 else (AtlasData.PNG_16 if pixels == 16 else AtlasData.PNG_B64)
    var back: String = AtlasData.EXTRA_64 if pixels == 64 else (AtlasData.EXTRA_16 if pixels == 16 else AtlasData.EXTRA_32)
    var width := pixels * 16
    var result := Image.create(width, 2 * width, false, Image.FORMAT_RGBA8)
    for i in 2:
        var page := Image.new()
        var bytes := Marshalls.base64_to_raw(front if i == 0 else back)
        if page.load_png_from_buffer(bytes) != OK or page.get_size() != Vector2i(width,width):
            push_error("Atlas inválido %d px, página %d" % [pixels,i])
            continue
        page.convert(Image.FORMAT_RGBA8)
        result.blit_rect(page,Rect2i(0,0,width,width),Vector2i(0,i*width))
    _windmill(result,pixels)
    _energy_items(result,pixels)
    return result


static func get_image() -> Image:
    if _image == null:
        var img := _stock(TILE_SIZE)
        _original = img
        _image = img
        if FileAccess.file_exists(CUSTOM_ATLAS):
            var custom: Image = Image.load_from_file(CUSTOM_ATLAS)
            if custom != null and custom.get_size() == Vector2i(ATLAS_SIZE,ATLAS_SIZE):
                custom.convert(Image.FORMAT_RGBA8)
                _icons_013(custom)
                _image = _expanded(custom)
    return _image


# Geração única por imagem. O nível zero permanece idêntico para os ícones.
static func _filtered(image: Image) -> Image:
    if not image.has_mipmaps():
        image.generate_mipmaps()
    return image


static func _region(tile: int) -> Rect2i:
    return Rect2i((tile & 15)*display_size, (tile >> 4)*display_size, display_size, display_size)


static func _display_image() -> Image:
    var base := get_image()
    if display_size == TILE_SIZE:
        return _filtered(base)
    if base == _original:
        return _filtered(_stock(display_size))
    var result := base.get_region(Rect2i(Vector2i.ZERO,base.get_size()))
    var width := 16 * display_size
    result.resize(width,width*2,Image.INTERPOLATE_NEAREST if display_size > TILE_SIZE else Image.INTERPOLATE_BILINEAR)
    return _filtered(result)


static func _refresh_texture() -> void:
    _display = _display_image()
    if _texture == null:
        _texture = ImageTexture.create_from_image(_display)
    else:
        # As malhas já carregadas e os painéis abertos mantêm a mesma referência.
        _texture.set_image(_display)
        for tile: int in _icons:
            _icons[tile].region = _region(tile)
        for index: int in _pieces:
            _pieces[index].set_image(_piece_image(index,_piece_tiles[index]))


static func select_size(pixels: int) -> void:
    var requested: int = pixels if pixels in SIZES else TILE_SIZE
    if display_size == requested:
        return
    display_size = requested
    if _texture != null:
        _refresh_texture()


static func display_image() -> Image:
    if _texture == null:
        _refresh_texture()
    return _display


static func get_texture() -> ImageTexture:
    if _texture == null:
        _refresh_texture()
    return _texture


## Uma célula inteiramente opaca continua opaca até o último mip usado pelo terreno.
## Ler o atlas ativo na thread principal, inclusive quando há um pacote personalizado.
static func opaque_tiles() -> PackedByteArray:
    var image := get_image()
    var tiles := PackedByteArray()
    tiles.resize((image.get_width() / TILE_SIZE) * (image.get_height() / TILE_SIZE))
    for tile in tiles.size():
        var cell := Rect2i((tile % 16) * TILE_SIZE, (tile / 16) * TILE_SIZE, TILE_SIZE, TILE_SIZE)
        tiles[tile] = int(image.get_region(cell).detect_alpha() == Image.ALPHA_NONE)
    return tiles


static func import_pack(path: String) -> bool:
    var candidate: Image = Image.load_from_file(path)
    if candidate == null or candidate.get_size() != Vector2i(ATLAS_SIZE, ATLAS_SIZE):
        return false
    candidate.convert(Image.FORMAT_RGBA8)
    if candidate.save_png(CUSTOM_ATLAS) != OK:
        return false
    get_image()
    _icons_013(candidate)
    _image = _expanded(candidate)
    _refresh_texture()
    return true


static func reset_pack() -> void:
    if FileAccess.file_exists(CUSTOM_ATLAS):
        DirAccess.remove_absolute(CUSTOM_ATLAS)
    _image = _original
    _refresh_texture()


# Silhuetas recortadas da textura do material, compartilhadas entre os slots.
static var _pieces := {}
static var _piece_tiles := {}


static func piece_icon(index: int, tile: int) -> Texture2D:
    if not _pieces.has(index):
        get_texture()
        _piece_tiles[index] = tile
        _pieces[index] = ImageTexture.create_from_image(_piece_image(index,tile))
    return _pieces[index]


static func _piece_image(index: int, tile: int) -> Image:
    var image := Image.create(display_size,display_size,false,Image.FORMAT_RGBA8)
    var origin := _region(tile).position
    var shapes := [
        [Rect2i(1,10,30,15)],
        [Rect2i(1,15,30,14),Rect2i(1,2,15,13)],
        [Rect2i(3,1,26,5),Rect2i(8,6,16,20),Rect2i(3,26,26,5)],
        [Rect2i(3,1,6,30),Rect2i(23,1,6,30),Rect2i(1,6,30,5),Rect2i(1,19,30,5)],
        [Rect2i(1,17,30,6),Rect2i(4,14,27,3),Rect2i(7,11,24,3)]
    ]
    for rect: Rect2i in shapes[index >> 3]:
        var start := rect.position * display_size / TILE_SIZE
        var end := rect.end * display_size / TILE_SIZE
        image.blit_rect(_display,Rect2i(origin+start,end-start),start)
    return image


## Retorna a textura de um tile (para ícones de interface).
static func icon(tile: int) -> AtlasTexture:
    if _icons.has(tile):
        return _icons[tile]
    var a := AtlasTexture.new()
    a.atlas = get_texture()
    a.region = _region(tile)
    _icons[tile] = a
    return a
