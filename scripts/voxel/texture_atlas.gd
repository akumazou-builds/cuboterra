extends RefCounted
## Atlas de texturas 512x512 (tiles de 32x32) decodificado do PNG embutido em atlas_data.gd.

const TILE_SIZE := 32
const ATLAS_SIZE := TILE_SIZE * 16

const AtlasData = preload("res://scripts/voxel/atlas_data.gd")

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
static func _icons_013(image: Image) -> void:
    for tile in [205,206,207,208,183,186]:
        var start := Vector2i((tile & 15)*32, (tile >> 4)*32)
        if image.get_region(Rect2i(start, Vector2i(32,32))).get_used_rect().has_area():
            continue
        if tile not in [205,206]:
            var shell: Color = {207:Color("#74a348"),208:Color("#dedbd0"),183:Color("#d57d43"),186:Color("#c9853d")}[tile]
            var outline := Color("#422635")
            for y in range(1,15):
                var width: int = [2,3,4,4,5,5,6,6,6,6,6,5,4,2][y-1]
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


static func get_image() -> Image:
    if _image == null:
        var img := Image.new()
        var err: int = img.load_png_from_buffer(Marshalls.base64_to_raw(AtlasData.PNG_B64))
        if err != OK:
            push_error("Atlas: falha ao decodificar o PNG embutido (erro %d)." % err)
            var data := PackedByteArray()
            data.resize(ATLAS_SIZE * ATLAS_SIZE * 4)
            data.fill(180)
            img = Image.new()
            img.set_data(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8, data)
        if img.get_format() != Image.FORMAT_RGBA8:
            img.convert(Image.FORMAT_RGBA8)
        _icons_013(img)
        _original = img
        _image = img
        if FileAccess.file_exists(CUSTOM_ATLAS):
            var custom: Image = Image.load_from_file(CUSTOM_ATLAS)
            if custom != null and custom.get_size() == Vector2i(ATLAS_SIZE,ATLAS_SIZE):
                custom.convert(Image.FORMAT_RGBA8)
                _icons_013(custom)
                _image = custom
    return _image


# Geração única por imagem. O nível zero permanece idêntico para os ícones.
static func _filtered(image: Image) -> Image:
    if not image.has_mipmaps():
        image.generate_mipmaps()
    return image


static func get_texture() -> ImageTexture:
    if _texture == null:
        _texture = ImageTexture.create_from_image(_filtered(get_image()))
    return _texture


static func import_pack(path: String) -> bool:
    var candidate: Image = Image.load_from_file(path)
    if candidate == null or candidate.get_size() != Vector2i(ATLAS_SIZE, ATLAS_SIZE):
        return false
    candidate.convert(Image.FORMAT_RGBA8)
    if candidate.save_png(CUSTOM_ATLAS) != OK:
        return false
    var atlas: ImageTexture = get_texture()
    _icons_013(candidate)
    _image = candidate
    atlas.update(_filtered(candidate))
    return true


static func reset_pack() -> void:
    var atlas: ImageTexture = get_texture()
    if FileAccess.file_exists(CUSTOM_ATLAS):
        DirAccess.remove_absolute(CUSTOM_ATLAS)
    _image = _original
    atlas.update(_filtered(_original))


## Retorna a textura de um tile (para ícones de interface).
static func icon(tile: int) -> AtlasTexture:
    if _icons.has(tile):
        return _icons[tile]
    var a := AtlasTexture.new()
    a.atlas = get_texture()
    a.region = Rect2(float((tile & 15) * TILE_SIZE), float((tile >> 4) * TILE_SIZE), TILE_SIZE, TILE_SIZE)
    _icons[tile] = a
    return a
