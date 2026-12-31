extends RefCounted
## Banco de dados de itens. Ids < 256 são blocos (block_database.gd); ids >= 256 são itens.

const Ids = preload("res://scripts/core/ids.gd")
const BlockDB = preload("res://scripts/voxel/block_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

const KIND_MATERIAL := 0
const KIND_TOOL := 1
const KIND_FOOD := 2
const KIND_ARMOR := 3
const ARMOR_NAMES := ["Capacete", "Peitoral", "Calças", "Botas"]
const ARMOR_SUFFIXES := ["de couro", "de ferro", "de ouro", "de diamante", "de deborita", "de tulameenita", "de tulameenita transmutada"]
const TRANSMUTED_MATERIAL := 6
const ARMOR_PROTECTION := [0.12, 0.32, 0.25, 0.48, 0.72, 0.45, 0.65]
const ARMOR_WEIGHTS := [0.20, 0.35, 0.30, 0.15]
const ARMOR_DURABILITY := [62, 180, 103, 440, 1120, 570, 980]
const ARMOR_COLORS: Array[Color] = [Color("#98552c"), Color("#adb9bc"), Color("#d7a747"), Color("#6acfc8"), Color("#75559f"), Color("#ad827d"), Color("#60596f")]

static var ITEMS: Dictionary = _build_items()


static func _mat(n: String, tile: int) -> Dictionary:
    return {"n": n, "tile": tile, "stack": 64, "kind": KIND_MATERIAL, "tool": 0, "tier": 0, "speed": 1.0, "dur": 0, "dmg": 1.0, "food": 0.0}


static func _tool(n: String, tile: int, tool: int, tier: int, speed: float, dur: int, dmg: float) -> Dictionary:
    var d: Dictionary = _mat(n, tile)
    d["stack"] = 1
    d["kind"] = KIND_TOOL
    d["tool"] = tool
    d["tier"] = tier
    d["speed"] = speed
    d["dur"] = dur
    d["dmg"] = dmg
    return d


static func _food(n: String, tile: int, points: float) -> Dictionary:
    var d: Dictionary = _mat(n, tile)
    d["kind"] = KIND_FOOD
    d["food"] = points
    return d


static func _armor_item(material: int, piece: int, tile: int) -> Dictionary:
    var item := _mat("%s %s" % [ARMOR_NAMES[piece], ARMOR_SUFFIXES[material]], tile)
    item["kind"] = KIND_ARMOR
    item["stack"] = 1
    item["dur"] = roundi(float(ARMOR_DURABILITY[material]) * (0.8 + ARMOR_WEIGHTS[piece]))
    return item


static func _build_items() -> Dictionary:
    var d: Dictionary = {}
    d[Ids.BROCACO_SEAL] = _mat("Selo do Sino Partido", Atlas.BROCACO_SEAL)
    d[Ids.BROCACO_SEAL].stack = 1
    d[Ids.BROTA_SEAL] = _mat("Selo da Raiz Desperta", Atlas.BROTA_SEAL)
    d[Ids.BROTA_SEAL].stack = 1
    d[Ids.VITRAL_SEAL] = _mat("Selo do Prisma", Atlas.VITRAL_SEAL)
    d[Ids.VITRAL_SEAL].stack = 1
    d[Ids.BARAO_SEAL] = _mat("Selo da Maré", Atlas.BARAO_SEAL)
    d[Ids.BARAO_SEAL].stack = 1
    d[Ids.FERRUM_SEAL] = _mat("Selo da Magnetita", Atlas.FERRUM_SEAL)
    d[Ids.FERRUM_SEAL].stack = 1
    d[Ids.ARDELUME_SEAL] = _mat("Selo da Brasa", Atlas.ARDELUME_SEAL)
    d[Ids.ARDELUME_SEAL].stack = 1
    d[Ids.PHILOSOPHER_STONE] = _mat("Pedra Filosofal", Atlas.PHILOSOPHER_STONE)
    d[Ids.PHILOSOPHER_STONE].stack = 1
    d[Ids.BREWING_STAND] = _mat("Bancada de Poções", Atlas.BREWING_STAND)
    d[Ids.POTION_HEAL] = _mat("Poção de Cura", Atlas.POTION_HEAL)
    d[Ids.POTION_BREATH] = _mat("Poção de Fôlego", Atlas.POTION_BREATH)
    d[Ids.POTION_WARD] = _mat("Poção de Resistência", Atlas.POTION_WARD)
    for potion: int in [Ids.POTION_HEAL, Ids.POTION_BREATH, Ids.POTION_WARD]:
        d[potion].stack = 16
    d[Ids.ENCHANT_PROTECTION_BOOK] = _mat("Livro de Proteção", Atlas.ENCHANT_PROTECTION_BOOK)
    d[Ids.ENCHANT_PROTECTION_BOOK].stack = 1
    d[Ids.ENCHANT_RENEWAL_BOOK] = _mat("Livro de Renovação", Atlas.ENCHANT_RENEWAL_BOOK)
    d[Ids.ENCHANT_RENEWAL_BOOK].stack = 1
    d[Ids.ENCHANT_MINOR_PROTECTION_BOOK] = _mat("Livro de Proteção Menor", Atlas.ENCHANT_MINOR_PROTECTION_BOOK)
    d[Ids.ENCHANT_MINOR_PROTECTION_BOOK].stack = 1
    d[Ids.ENCHANT_MINOR_RENEWAL_BOOK] = _mat("Livro de Renovação Menor", Atlas.ENCHANT_MINOR_RENEWAL_BOOK)
    d[Ids.ENCHANT_MINOR_RENEWAL_BOOK].stack = 1
    var machine_names := ["Pistão", "Pistão aderente", "Bancada industrial", "Prensa", "Triturador",
        "Funil", "Dispensador", "Alavanca", "Repetidor", "Inversor", "Placa de pressão", "Botão", "Fio elétrico", "Guincho mecânico"]
    for i in range(machine_names.size()):
        var id := Ids.INDUSTRIAL_PISTON + i
        d[id] = _mat(machine_names[i], Atlas.INDUSTRIAL_PISTON + i)
        d[id].stack = 16
    d[Ids.INDUSTRIAL_HOIST].stack = 4
    d[Ids.GLASS_BOTTLE] = _mat("Frasco de vidro",230)
    d[Ids.HONEY_BOTTLE] = _food("Frasco de mel",231,6.0)
    d[Ids.HONEY_BOTTLE]["stack"] = 16
    d[Ids.HONEYCOMB] = _mat("Favo de mel",232)
    d[Ids.SHEARS] = _mat("Tesoura",233)
    d[Ids.SHEARS]["stack"] = 1
    d[Ids.THREAD] = _mat("Linha", 202)
    d[Ids.PAINTING] = _mat("Quadro", 203)
    d[Ids.BUCKET] = _mat("Balde de ferro",95)
    d[Ids.BUCKET].stack = 1
    d[Ids.WATER_BUCKET] = _mat("Balde de água",110)
    d[Ids.WATER_BUCKET].stack = 1
    d[Ids.SHIELD] = _tool("Escudo de carvalho",191,0,0,1.0,160,1.0)
    d[Ids.BOW] = _tool("Arco de freixo", 205, 0, 0, 1.0, 128, 1.0)
    d[Ids.ARROW] = _mat("Flecha", 206)
    d[Ids.ZOMBIE_EGG] = _mat("Ovo de zumbi",207)
    d[Ids.SKELETON_EGG] = _mat("Ovo de esqueleto",208)
    d[Ids.SQUIRREL_EGG] = _mat("Ovo de esquilo",183)
    d[Ids.BREAD] = _food("Pão camponês",187,5.0)
    d[Ids.APPLE_PIE] = _food("Torta de maçã",188,9.0)
    d[Ids.BERRY_TART] = _food("Tortinha silvestre",189,7.0)
    d[Ids.MUSHROOM_STEW] = _food("Ensopado de cogumelos",190,8.0)
    d[Ids.NUT] = _mat("Noz",186)
    d[Ids.BRUSH] = _mat("Pincel", 204)
    d[Ids.STICK] = _mat("Graveto", Atlas.STICK)
    d[Ids.COAL] = _mat("Carvão", Atlas.COAL)
    d[Ids.IRON_INGOT] = _mat("Lingote de ferro", Atlas.IRON_INGOT)
    d[Ids.GOLD_INGOT] = _mat("Lingote de ouro", Atlas.GOLD_INGOT)
    d[Ids.COPPER_INGOT] = _mat("Lingote de cobre", Atlas.COPPER_INGOT)
    d[Ids.DEBORITE] = _mat("Deborita", Atlas.DEBORITE)
    d[Ids.PLATINUM_INGOT] = _mat("Lingote de platina", Atlas.PLATINUM_INGOT)
    for i in range(10):
        d[Ids.DYE+i] = _mat("Pigmento " + Ids.COLORS[i],286+i)
    for i in range(4):
        d[Ids.BOATS+i] = _mat("Barco de " + Ids.WOODS[i],308+i)
    d[Ids.MILK] = _food("Frasco de leite",Atlas.MILK,4.0)
    d[Ids.MILK].stack = 16
    d[Ids.LEATHER] = _mat("Couro",358)
    for i in Ids.WATER_SPECIES.size():
        d[Ids.WATER_EGG_FIRST+i] = _mat("Ovo de " + Ids.WATER_SPECIES[i],359+i)
    d[Ids.GAS_BALLOON] = _mat("Balão a gás",364)
    d[Ids.GAS_BALLOON].stack = 8
    d[Ids.WINDMILL] = _mat("Pá de moinho", Atlas.WINDMILL)
    d[Ids.WINDMILL].stack = 8
    d[Ids.WIND_GENERATOR] = _mat("Gerador eólico", Atlas.WIND_GENERATOR)
    d[Ids.HYDRO_GENERATOR] = _mat("Gerador hidrelétrico", Atlas.HYDRO_GENERATOR)
    d[Ids.ELECTRIC_LAMP] = _mat("Lâmpada elétrica", Atlas.ELECTRIC_LAMP)
    d[Ids.WOOL] = _mat("Lã", Atlas.WOOL)
    d[Ids.DIAMOND] = _mat("Diamante", Atlas.DIAMOND)
    d[Ids.BRICK] = _mat("Tijolo", Atlas.BRICK)
    d[Ids.APPLE] = _food("Maçã", Atlas.APPLE, 4.0)
    for i in range(Ids.MEAT_NAMES.size()):
        var animal: String = Ids.MEAT_NAMES[i]
        d[Ids.CUT_FIRST+i] = _food("Carne crua de " + animal, 87+i, [3,3,3,3,2,3,1,4][i])
        d[Ids.ROAST_FIRST+i] = _food("Carne assada de " + animal, 102+i, [7,8,8,7,5,8,3,10][i])
    d[Ids.RAW_MEAT] = _food("Carne crua", Atlas.RAW_MEAT, 3.0)
    d[Ids.COOKED_MEAT] = _food("Carne assada", Atlas.COOKED_MEAT, 8.0)
    d[Ids.BERRIES] = _food("Frutas silvestres", Atlas.BERRIES, 2.0)
    d[Ids.TULAMEENITE_INGOT] = _mat("Lingote fundido de tulameenita", Atlas.TULAMEENITE)
    for material in range(Ids.ARMOR_MATERIALS.size()):
        for piece in range(Ids.ARMOR_PIECES):
            var index: int = material * Ids.ARMOR_PIECES + piece
            d[Ids.ARMOR_FIRST + index] = _armor_item(material, piece, Atlas.ARMOR_FIRST + index)
    for piece in range(Ids.ARMOR_PIECES):
        d[Ids.TULAMEENITE_TRANSMUTED_FIRST + piece] = _armor_item(TRANSMUTED_MATERIAL, piece, Atlas.ARMOR_TRANSMUTED_FIRST + piece)
    var pk: int = BlockDB.TOOL_PICKAXE
    var ax: int = BlockDB.TOOL_AXE
    var sh: int = BlockDB.TOOL_SHOVEL
    var sw: int = BlockDB.TOOL_SWORD
    d[Ids.PICK_WOOD] = _tool("Picareta de madeira", Atlas.PICK_WOOD, pk, 1, 2.0, 59, 2.0)
    d[Ids.PICK_STONE] = _tool("Picareta de pedra", Atlas.PICK_STONE, pk, 2, 4.0, 131, 3.0)
    d[Ids.PICK_IRON] = _tool("Picareta de ferro", Atlas.PICK_IRON, pk, 3, 6.0, 250, 4.0)
    d[Ids.AXE_WOOD] = _tool("Machado de madeira", Atlas.AXE_WOOD, ax, 1, 2.0, 59, 3.0)
    d[Ids.AXE_STONE] = _tool("Machado de pedra", Atlas.AXE_STONE, ax, 2, 4.0, 131, 4.0)
    d[Ids.AXE_IRON] = _tool("Machado de ferro", Atlas.AXE_IRON, ax, 3, 6.0, 250, 5.0)
    d[Ids.SHOVEL_WOOD] = _tool("Pá de madeira", Atlas.SHOVEL_WOOD, sh, 1, 2.0, 59, 1.5)
    d[Ids.SHOVEL_STONE] = _tool("Pá de pedra", Atlas.SHOVEL_STONE, sh, 2, 4.0, 131, 2.5)
    d[Ids.SHOVEL_IRON] = _tool("Pá de ferro", Atlas.SHOVEL_IRON, sh, 3, 6.0, 250, 3.5)
    d[Ids.SWORD_WOOD] = _tool("Espada de madeira", Atlas.SWORD_WOOD, sw, 1, 1.5, 59, 4.0)
    d[Ids.SWORD_STONE] = _tool("Espada de pedra", Atlas.SWORD_STONE, sw, 2, 1.5, 131, 5.0)
    d[Ids.SWORD_IRON] = _tool("Espada de ferro", Atlas.SWORD_IRON, sw, 3, 1.5, 250, 6.0)
    var extras: Array[String] = ["ouro", "diamante", "tulameenita", "deborita"]
    var bases: Array[int] = [pk, ax, sh, sw]
    var names: Array[String] = ["Picareta","Machado","Pá","Espada"]
    var damage: Array = [[3.1,4.1,2.2,4.5], [5.0,6.7,4.1,7.0], [4.4,5.8,3.5,6.6], [6.7,8.0,5.0,9.0]]
    for material in range(extras.size()):
        for kind in range(4):
            var index: int = material * 4 + kind
            d[Ids.EXTRA_TOOL_FIRST + index] = _tool("%s de %s" % [names[kind],extras[material]], 152 + index,
                bases[kind], [3,4,4,5][material], [7.0,8.0,7.5,10.0][material], [90,510,620,840][material], damage[material][kind])
    d[Ids.DEBORITE_INGOT] = _mat("Lingote de deborita", 168)
    d[Ids.PROTECTION_RUNE] = _mat("Runa de Proteção (legado)", 169)
    d[Ids.SADDLE] = _mat("Sela", 170)
    d[Ids.BOAT] = _mat("Barco de carvalho", 171)
    d[Ids.HG_BOOK] = _mat("Livro de introdução", 172)
    var animals: Array[String] = ["ovelha","vaca","boi","cavalo","guardião de neve","pônei","coelho","veado","abelha","Monstro do Lago Ness"]
    for i in range(animals.size()):
        d[Ids.EGG_FIRST + i] = _mat("Ovo de %s" % animals[i], 173 + i)
    d[Ids.MINE_TRACK] = _mat("Trilho de mina", Atlas.MINE_TRACK)
    d[Ids.POWERED_TRACK] = _mat("Trilho energizado", Atlas.POWERED_TRACK)
    d[Ids.MINECART] = _mat("Carrinho de mina", Atlas.MINECART)
    d[Ids.MINECART].stack = 8
    for index in Ids.BOSS_EGG_NAMES.size():
        d[Ids.BOSS_EGG_FIRST + index] = _mat("Ovo de " + Ids.BOSS_EGG_NAMES[index], Atlas.BOSS_EGG_FIRST + index)
    return d


static func _is_transmuted_armor(id: int) -> bool:
    return id >= Ids.TULAMEENITE_TRANSMUTED_FIRST and id < Ids.TULAMEENITE_TRANSMUTED_FIRST + Ids.ARMOR_PIECES


static func armor_piece(id: int) -> int:
    if _is_transmuted_armor(id):
        return id - Ids.TULAMEENITE_TRANSMUTED_FIRST
    if id < Ids.ARMOR_FIRST or id >= Ids.ARMOR_FIRST + Ids.ARMOR_MATERIALS.size() * Ids.ARMOR_PIECES:
        return -1
    return (id - Ids.ARMOR_FIRST) % Ids.ARMOR_PIECES


static func is_boots(id: int) -> bool:
    return armor_piece(id) == Ids.ARMOR_PIECES - 1


static func _armor_material(id: int) -> int:
    if _is_transmuted_armor(id):
        return TRANSMUTED_MATERIAL
    @warning_ignore("integer_division")
    return (id - Ids.ARMOR_FIRST) / Ids.ARMOR_PIECES


## Só a armadura comum de tulameenita pode ser transmutada, mantendo a peça.
static func transmuted_armor_result(id: int) -> int:
    if id < Ids.TULAMEENITE_ARMOR_FIRST or id >= Ids.TULAMEENITE_ARMOR_FIRST + Ids.ARMOR_PIECES:
        return -1
    return Ids.TULAMEENITE_TRANSMUTED_FIRST + id - Ids.TULAMEENITE_ARMOR_FIRST


static func armor_protection(id: int) -> float:
    var piece: int = armor_piece(id)
    if piece < 0:
        return 0.0
    var material: int = _armor_material(id)
    return ARMOR_PROTECTION[material] * ARMOR_WEIGHTS[piece]


static func enchantability(id: int) -> float:
    if id >= Ids.ARMOR_FIRST + 4*Ids.ARMOR_PIECES and id < Ids.TULAMEENITE_ARMOR_FIRST:
        return 1.50
    return 1.30 if transmuted_armor_result(id) >= 0 or _is_transmuted_armor(id) else 1.0


static func armor_color(id: int) -> Color:
    return ARMOR_COLORS[_armor_material(id)] if armor_piece(id) >= 0 else Color.WHITE


static func is_block(id: int) -> bool:
    return id > 0 and id < 256 and id != Ids.ENERGY_LIT


static func is_valid(id: int) -> bool:
    if id <= 0:
        return false
    if id < 256:
        return (id < Ids.BLOCK_COUNT or id == Ids.PETAL or id == Ids.ENERGY_MODULE or (id >= Ids.CABINET and id < Ids.TURNED) or Ids.decor_item(id)) and id != Ids.LONG_GRASS_TOP and not Ids.is_flowing_water(id)
    return ITEMS.has(id)


static func item_name(id: int) -> String:
    return String(TranslationServer.translate(raw_item_name(id)))


static func raw_item_name(id: int) -> String:
    if id < 256:
        return BlockDB.raw_block_name(id)
    if ITEMS.has(id):
        return ITEMS[id]["n"]
    return "?"


static func icon_tile(id: int) -> int:
    if id < 256:
        return BlockDB.icon_tile(id)
    if ITEMS.has(id):
        return ITEMS[id]["tile"]
    return 0


static func max_stack(id: int) -> int:
    if id < 256:
        return 64 if id > 0 else 0
    if ITEMS.has(id):
        return ITEMS[id]["stack"]
    return 64


static func max_durability(id: int) -> int:
    if id >= 256 and ITEMS.has(id):
        return ITEMS[id]["dur"]
    return 0


static func tool_type(id: int) -> int:
    if id >= 256 and ITEMS.has(id):
        return ITEMS[id]["tool"]
    return BlockDB.TOOL_NONE


static func is_sword(id: int) -> bool:
    return tool_type(id) == BlockDB.TOOL_SWORD


static func tool_tier(id: int) -> int:
    if id >= 256 and ITEMS.has(id):
        return ITEMS[id]["tier"]
    return 0


static func tool_speed(id: int) -> float:
    if id >= 256 and ITEMS.has(id):
        return ITEMS[id]["speed"]
    return 1.0


static func attack_damage(id: int) -> float:
    if id >= 256 and ITEMS.has(id):
        return ITEMS[id]["dmg"]
    return 1.0


static func is_tool_item(id: int) -> bool:
    return id >= 256 and ITEMS.has(id) and ITEMS[id]["kind"] == KIND_TOOL


static func food_value(id: int) -> float:
    if id >= 256 and ITEMS.has(id):
        return ITEMS[id]["food"]
    return 0.0


## Valor de combustível (em fundições) de um item; 0 = não é combustível.
static func fuel_value(id: int) -> float:
    if id == Ids.COAL:
        return 8.0
    if id == Ids.STICK:
        return 0.5
    if id == Ids.LOG_OAK or id == Ids.LOG_PINE or id == Ids.PLANKS or id == Ids.WOOD_BLOCK or id == Ids.WORKBENCH or id == Ids.CHEST:
        return 1.5
    return 0.0


## Todos os itens disponíveis na paleta do modo criativo.
static func creative_list() -> Array:
    return Ids.creative_catalog(BlockDB.DEFS.keys(), ITEMS.keys())
