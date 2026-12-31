extends RefCounted
## Identificadores globais: blocos (0..255), itens (>= 256) e biomas.

# --- Blocos ---
const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const SAND := 4
const GRAVEL := 5
const SNOW := 6
const SANDSTONE := 7
const COAL_ORE := 8
const IRON_ORE := 9
const GOLD_ORE := 10
const DIAMOND_ORE := 11
const COPPER_ORE := 12
const LOG_OAK := 13
const LOG_PINE := 14
const PLANKS := 15
const LEAVES := 16
const LEAVES_PINE := 17
const POLISHED_STONE := 18
const BRICKS := 19
const GLASS := 20
const WOOD_BLOCK := 21
const SAND_BLOCK := 22
const WATER := 23
const TORCH := 24
const WORKBENCH := 25
const FURNACE := 26
const CHEST := 27
const BEDROCK := 28
const FLOWER_RED := 29
const FLOWER_YELLOW := 30
const TALL_GRASS := 31
const DEAD_BUSH := 32
const BERRY_BUSH := 33
const DEBORITE_ORE := 46
const PLATINUM_ORE := 47
const MYCELIUM := 48
const MUSHROOM_RED := 49
const MUSHROOM_BROWN := 50
const MUSHROOM_STEM := 51
const MUSHROOM_CAP := 52
const LONG_GRASS := 53
const LONG_GRASS_TOP := 54
const CHERRY_LOG := 55
const CHERRY_LEAVES := 56
const CEMENT := 57
const CONCRETE := 58
const HIVE := 59
const NATURAL_HIVE := 60
const FULL_HIVE := 61
const PLASTER := 62
const BEIGE_PLASTER := 63
const TIMBER := 64
const COBBLE := 65
const ROOF_TILE := 66
const THATCH := 67
const LANTERN := 68
const BARREL := 69
const HAY := 70
const WHEAT := 71
const FENCE := 72
const SHUTTER := 73
const CRATE := 74
const TABLE := 75
const CHAIR := 76
const BED := 77
const SIGN := 78
const POT := 79
const DOOR := 80
const STAIRS := 81
const SLAB := 82
const GATE := 83
const TRAPDOOR := 84
const BENCH := 85
const BLOCK_COUNT := 86
# Estados persistidos apenas na grade, sem itens extras.
const DOOR_OPEN := 86
const DOOR_TOP := 87
const DOOR_TOP_OPEN := 88
const GATE_OPEN := 89
const TRAPDOOR_OPEN := 90
# Apenas PETAL aparece no inventário. A grade codifica a quantidade no byte antigo.
const PETAL := 91
const MAX_PETALS := 7
const PETAL_FIRST := PETAL
const PETAL_LAST := PETAL + MAX_PETALS - 1
const DOOR_X := 98
const DOOR_X_OPEN := 99
const DOOR_X_TOP := 100
const DOOR_X_TOP_OPEN := 101
const FALLEN_NUT := 102
# A direção aponta da cabeceira para o pé da cama.
const BED_END := 103
const BED_DIR := [Vector3i.RIGHT,Vector3i.LEFT,Vector3i.BACK,Vector3i.FORWARD]
const LAST_STATE := BED_END + 3
const GLASS_BOTTLE := 338
const HONEY_BOTTLE := 339
const HONEYCOMB := 340
const SHEARS := 341
const CUT_FIRST := 342
const ROAST_FIRST := 350
const MEAT_NAMES := ["ovelha", "vaca", "boi", "cavalo", "coelho", "veado", "abelha", "Ness"]
# Índices por Animal.Kind. Pônei e cavalo compartilham a mesma carne.
const CUT_BY_KIND := [0, 1, 2, 3, -1, 3, 4, 5, 6, 7, -1, -1]

static func is_petal(id: int) -> bool:
    return id >= PETAL_FIRST and id <= PETAL_LAST


static func petal_count(id: int) -> int:
    return id - PETAL + 1 if is_petal(id) else 0


static func add_petal(id: int) -> int:
    if id == AIR:
        return PETAL
    if is_petal(id) and petal_count(id) < MAX_PETALS:
        return id + 1
    return id


static func is_layer(id: int) -> bool:
    return is_snow_layer(id) or is_petal(id)


static func layer_height(id: int) -> float:
    if is_petal(id):
        return 0.0
    return snow_height(id)


static func is_hive(id: int) -> bool:
    return id in [HIVE,NATURAL_HIVE,FULL_HIVE]

# IDs internos persistidos como bytes no chunk. A fonte mantém seu ID original.
const FLOW_FIRST := 34
const FLOW_LAST := 40
const FLOW_FALLING := 41
const SNOW_LAYER_FIRST := 42
const SNOW_LAYER_LAST := 45
# O byte das quatro camadas (meio bloco) é livre no volume profundo.
# Neve só se deposita em Y 1..127. CBT1 e CBT2 não têm subsolo negativo.
const DEEP_LAVA := SNOW_LAYER_LAST


static func is_lava(id: int, y: int) -> bool:
    return id == DEEP_LAVA and y < 0


static func lava_emitter(pos: Vector3i) -> bool:
    return pos.y < 0 and (pos.x & 3) == 1 and (pos.z & 3) == 1


static func is_grass_plant(id: int) -> bool:
    return id == TALL_GRASS or id == LONG_GRASS or id == LONG_GRASS_TOP


static func is_snow_layer(id: int) -> bool:
    return id >= SNOW_LAYER_FIRST and id <= SNOW_LAYER_LAST


static func snow_height(id: int) -> float:
    return float(id - SNOW_LAYER_FIRST + 1) * 0.125 if is_snow_layer(id) else 0.0


static func water_height(id: int) -> float:
    if id == FLOW_FALLING:
        return 1.0
    if id == WATER:
        return 0.9375
    return float(8 - water_distance(id)) * 0.125 if is_flowing_water(id) else 0.0


static func is_flowing_water(id: int) -> bool:
    return id >= FLOW_FIRST and id <= FLOW_FALLING


static func is_water(id: int) -> bool:
    return id == WATER or is_flowing_water(id)


static func water_distance(id: int) -> int:
    if id == WATER or id == FLOW_FALLING:
        return 0
    return id - FLOW_FIRST + 1

# --- Itens (>= 256) ---
const THREAD := 358
const PAINTING := 359
const BRUSH := 360
const BOW := 361
const ARROW := 362
const ZOMBIE_EGG := 363
const SKELETON_EGG := 364
const SQUIRREL_EGG := 365
const NUT := 366
const BREAD := 367
const APPLE_PIE := 368
const BERRY_TART := 369
const MUSHROOM_STEW := 370
const SHIELD := 371
const BUCKET := 372
const WATER_BUCKET := 373
const CABINET := 107
const BOOKCASE := 108
# Oito variantes por família. Os três outros sentidos são estados internos.
const BUILD_MATERIALS := [PLANKS, BRICKS, POLISHED_STONE, COBBLE, ROOF_TILE, TIMBER, BEIGE_PLASTER, CONCRETE]
const BUILD_NAMES := ["tábuas", "tijolos", "pedra lisa", "pedregulho", "telhas", "madeira estrutural", "reboco bege", "concreto"]
const SLABS := 109
const STEPS := 117
const PILLARS := 125
const RAILS := 133
const FLOORS := 141
const TURNED := 149
const LAST_TURNED := 175
const COLOR_WOOL := 176
const COLOR_GLASS := 186
const COLOR_STONE := 196
const BIRCH := 206
const WALNUT := 207
const BLUE_FLOWER := 208
const WHITE_FLOWER := 209
const BOARDS := 210
const PANELS := 214
const ORIENTABLE_WOOD := [LOG_OAK,LOG_PINE,CHERRY_LOG,BIRCH,WALNUT,TIMBER,PLANKS,WOOD_BLOCK,BOARDS,BOARDS+1,BOARDS+2,BOARDS+3]
# Dois últimos IDs do CBT1; só o estado desligado existe como item.
const ENERGY_MODULE := 254
const ENERGY_LIT := 255
const DYE := 374
const BOATS := 384
const MILK := 388
const BROCACO_SEAL := 389
const BROTA_SEAL := 390
const VITRAL_SEAL := 391
const BARAO_SEAL := 392
const FERRUM_SEAL := 393
const ARDELUME_SEAL := 394
const PHILOSOPHER_STONE := 395
const TULAMEENITE_TRANSMUTED_FIRST := 396
const BREWING_STAND := 400
const POTION_HEAL := 401
const POTION_BREATH := 402
const POTION_WARD := 403
const ENCHANT_PROTECTION_BOOK := 404
const ENCHANT_RENEWAL_BOOK := 405
const ENCHANT_MINOR_PROTECTION_BOOK := 406
const ENCHANT_MINOR_RENEWAL_BOOK := 407
const INDUSTRIAL_PISTON := 408
const INDUSTRIAL_STICKY := 409
const INDUSTRIAL_BENCH := 410
const INDUSTRIAL_PRESS := 411
const INDUSTRIAL_CRUSHER := 412
const INDUSTRIAL_HOPPER := 413
const INDUSTRIAL_DISPENSER := 414
const INDUSTRIAL_SWITCH := 415
const INDUSTRIAL_REPEATER := 416
const INDUSTRIAL_INVERTER := 417
const INDUSTRIAL_PLATE := 418
const INDUSTRIAL_BUTTON := 419
const INDUSTRIAL_CABLE := 420
const INDUSTRIAL_HOIST := 421
# Itens de inventário, nunca blocos do chunk.
const MINE_TRACK := 429
const MINECART := 430
const POWERED_TRACK := 431
const LEATHER := 432
const WATER_EGG_FIRST := 433
const WATER_SPECIES := ["tartaruga","peixe-palhaço","salmão","carpa","betta"]
const GAS_BALLOON := 438
const WINDMILL := 439
const WIND_GENERATOR := 440
# 441 reserved; existing WINDMILL sail is shared.
const HYDRO_GENERATOR := 442
const ELECTRIC_LAMP := 443
const BOSS_EGG_FIRST := 422
const BOSS_EGG_NAMES := ["Brocaço", "Dona Brota", "Vitral", "Barão das Comportas", "Ferrúm", "Ardelume", "Odran"]


static func boss_egg(id: int) -> bool:
    return id >= BOSS_EGG_FIRST and id < BOSS_EGG_FIRST + BOSS_EGG_NAMES.size()
const COLORS := ["vermelho", "amarelo", "azul", "branco", "preto", "laranja", "verde", "violeta", "rosa", "azul-claro"]
const PAINTS := ["c7443f","eab731","3158b8","eeeae2","393746","df702a","44965a","8443b6","e783a5","63bddc"]
const WOODS := ["pinheiro", "cerejeira", "bétula", "nogueira"]
const WOOD_TONES := ["976442","d38b78","e5c586","654032"]
const PANEL_BASE := [DOOR,DOOR_OPEN,DOOR_TOP,DOOR_TOP_OPEN,DOOR_X,DOOR_X_OPEN,DOOR_X_TOP,DOOR_X_TOP_OPEN,TRAPDOOR,TRAPDOOR_OPEN]


static func panel_base(id: int) -> int:
    return PANEL_BASE[(id-PANELS)%10] if id >= PANELS and id < PANELS+40 else id


static func decor_item(id: int) -> bool:
    return (id >= COLOR_WOOL and id < PANELS) or (id >= PANELS and id < PANELS+40 and (id-PANELS)%10 in [0,8])


static func is_energy_module(id: int) -> bool:
    return id == ENERGY_MODULE or id == ENERGY_LIT


## Kits de inventário; a oficina instala seu próprio suporte na grade CBT1.
static func industrial_kind(item: int) -> String:
    match item:
        INDUSTRIAL_PISTON: return "piston"
        INDUSTRIAL_STICKY: return "sticky"
        INDUSTRIAL_BENCH: return "bench"
        INDUSTRIAL_PRESS: return "press"
        INDUSTRIAL_CRUSHER: return "crusher"
        INDUSTRIAL_HOPPER: return "hopper"
        INDUSTRIAL_DISPENSER: return "dispenser"
        INDUSTRIAL_SWITCH: return "switch"
        INDUSTRIAL_REPEATER: return "repeater"
        INDUSTRIAL_INVERTER: return "inverter"
        INDUSTRIAL_PLATE: return "plate"
        INDUSTRIAL_BUTTON: return "button"
        INDUSTRIAL_CABLE: return "cable"
        INDUSTRIAL_HOIST: return "hoist"
    return ""


static func boat_item(id: int) -> bool:
    return id == BOAT or (id >= BOATS and id < BOATS+4)

const UPHILL := [Vector3i.FORWARD, Vector3i.RIGHT, Vector3i.BACK, Vector3i.LEFT]


static func is_stair(id: int) -> bool:
    return id == STAIRS or (id >= STEPS and id < PILLARS) or (id >= TURNED and id <= LAST_TURNED)


static func stair_direction(id: int) -> Vector3i:
    return UPHILL[1 + (id - TURNED) % 3] if id >= TURNED else Vector3i.FORWARD


static func turn_stair(id: int, turn: int) -> int:
    if turn == 0:
        return id
    var family := 0 if id == STAIRS else id - STEPS + 1
    return TURNED + family * 3 + turn - 1


static func is_slab(id: int) -> bool:
    return id == SLAB or (id >= SLABS and id < STEPS)

const STICK := 256
const COAL := 257
const IRON_INGOT := 258
const GOLD_INGOT := 259
const COPPER_INGOT := 260
const DIAMOND := 261
const BRICK := 262
const APPLE := 263
const RAW_MEAT := 264
const COOKED_MEAT := 265
const BERRIES := 266
const PICK_WOOD := 267
const PICK_STONE := 268
const PICK_IRON := 269
const AXE_WOOD := 270
const AXE_STONE := 271
const AXE_IRON := 272
const SHOVEL_WOOD := 273
const SHOVEL_STONE := 274
const SHOVEL_IRON := 275
const SWORD_WOOD := 276
const SWORD_STONE := 277
const SWORD_IRON := 278
const DEBORITE := 279
const PLATINUM_INGOT := 280
const WOOL := 281
const TULAMEENITE_INGOT := 282
const ARMOR_FIRST := 283
const EXTRA_TOOL_FIRST := 307
const DEBORITE_INGOT := 323
const PROTECTION_RUNE := 324
const SADDLE := 325
const BOAT := 326
const HG_BOOK := 327
const EGG_FIRST := 328
const EGG_COUNT := 10
const ARMOR_MATERIALS: Array[int] = [LEATHER, IRON_INGOT, GOLD_INGOT, DIAMOND, DEBORITE_INGOT, TULAMEENITE_INGOT]
const ARMOR_PIECES: int = 4
const TULAMEENITE_ARMOR_FIRST := ARMOR_FIRST + 5 * ARMOR_PIECES

# --- Biomas ---
const BIOME_PLAINS := 0
const BIOME_FOREST := 1
const BIOME_DENSE_FOREST := 2
const BIOME_DESERT := 3
const BIOME_MOUNTAINS := 4
const BIOME_SNOWY := 5
const BIOME_SAVANNA := 6
const BIOME_FUNGI := 7
const BIOME_CHERRY := 8
const BIOME_MEADOW := 9
const BIOME_SWAMP := 10
const BIOME_AUTUMN := 11
const BIOME_LAVENDER := 12
const BIOME_NAMES := ["Planície", "Floresta", "Floresta densa", "Deserto", "Montanhas", "Região nevada", "Savana", "Bosque de fungos", "Bosque de cerejeiras", "Pradaria florida", "Pântano", "Floresta de outono", "Campos de lavanda"]

# --- Interface / modos ---
const MODE_SURVIVAL := 0
const MODE_CREATIVE := 1
const MODE_HG := 2
const MODE_SPECTATOR := 3
const MODE_NAMES := ["Sobrevivência", "Criativo", "Hunger Games", "Espectador"]
const DIFFICULTY_NAMES := ["Pacífico", "Fácil", "Normal", "Complicado", "Difícil"]


static func world_difficulty(data: Dictionary) -> int:
    var level: int = clampi(int(data.get("difficulty",2)),0,4)
    return 4 if level==3 and not data.has("difficulty_v2") else level


## O catálogo usa diretamente todas as chaves cadastradas nas duas bases.
static func creative_catalog(block_ids: Array, item_ids: Array) -> Array:
    var result: Array = []
    for id: int in block_ids:
        if (id < BLOCK_COUNT or id == PETAL or id == ENERGY_MODULE or (id >= CABINET and id < TURNED) or decor_item(id)) and id != FULL_HIVE and id != AIR and id != LONG_GRASS_TOP and not is_flowing_water(id):
            result.append(id)
    for id: int in item_ids:
        if id != PROTECTION_RUNE: # Saves antigos ainda podem conter a runa.
            result.append(id)
    result.sort()
    return result
