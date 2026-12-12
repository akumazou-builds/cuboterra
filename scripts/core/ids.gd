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
const BLOCK_COUNT := 62
const GLASS_BOTTLE := 338
const HONEY_BOTTLE := 339
const HONEYCOMB := 340
const SHEARS := 341

static func is_hive(id: int) -> bool:
    return id in [HIVE,NATURAL_HIVE,FULL_HIVE]

# IDs internos persistidos como bytes no chunk. A fonte mantém seu ID original.
const FLOW_FIRST := 34
const FLOW_LAST := 40
const FLOW_FALLING := 41
const SNOW_LAYER_FIRST := 42
const SNOW_LAYER_LAST := 45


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
const ARMOR_MATERIALS: Array[int] = [COAL, IRON_INGOT, GOLD_INGOT, DIAMOND, DEBORITE_INGOT, TULAMEENITE_INGOT]
const ARMOR_PIECES: int = 4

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
const BIOME_NAMES := ["Planície", "Floresta", "Floresta densa", "Deserto", "Montanhas", "Região nevada", "Savana", "Bosque de fungos", "Bosque de cerejeiras"]

# --- Interface / modos ---
const MODE_SURVIVAL := 0
const MODE_CREATIVE := 1
const MODE_HG := 2
const MODE_NAMES := ["Sobrevivência", "Criativo", "Hunger Games"]
const DIFFICULTY_NAMES := ["Pacífico", "Fácil", "Normal", "Difícil"]


## O catálogo usa diretamente todas as chaves cadastradas nas duas bases.
static func creative_catalog(block_ids: Array, item_ids: Array) -> Array:
    var result: Array = []
    for id: int in block_ids:
        if id != FULL_HIVE and id != AIR and id != LONG_GRASS_TOP and not is_flowing_water(id):
            result.append(id)
    result.append_array(item_ids)
    result.sort()
    return result
