extends SceneTree
## Contrato de IDs estáveis e novos estados da 0.1.3.7. Ao ampliar a grade, mantenha os testes de leitura CBT1.

const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Inventory = preload("res://scripts/player/inventory.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        printerr(label)


func _run() -> void:
    _check_constants()
    _check_tables()
    _check_inventory()
    _check_storage()
    print("Contrato de IDs · %d verificações, %d falhas" % [checks, failures])
    quit(int(failures != 0))


func _check_constants() -> void:
    # Cada grupo começa no ID indicado. Inclui as bases das famílias calculadas.
    var groups := {
        0: "AIR GRASS DIRT STONE SAND GRAVEL SNOW SANDSTONE",
        8: "COAL_ORE IRON_ORE GOLD_ORE DIAMOND_ORE COPPER_ORE LOG_OAK LOG_PINE PLANKS",
        16: "LEAVES LEAVES_PINE POLISHED_STONE BRICKS GLASS WOOD_BLOCK SAND_BLOCK WATER",
        24: "TORCH WORKBENCH FURNACE CHEST BEDROCK FLOWER_RED FLOWER_YELLOW TALL_GRASS",
        32: "DEAD_BUSH BERRY_BUSH FLOW_FIRST",
        40: "FLOW_LAST FLOW_FALLING SNOW_LAYER_FIRST",
        45: "SNOW_LAYER_LAST DEBORITE_ORE PLATINUM_ORE MYCELIUM MUSHROOM_RED MUSHROOM_BROWN MUSHROOM_STEM MUSHROOM_CAP",
        53: "LONG_GRASS LONG_GRASS_TOP CHERRY_LOG CHERRY_LEAVES CEMENT CONCRETE HIVE NATURAL_HIVE",
        61: "FULL_HIVE PLASTER BEIGE_PLASTER TIMBER COBBLE ROOF_TILE THATCH LANTERN",
        69: "BARREL HAY WHEAT FENCE SHUTTER CRATE TABLE CHAIR",
        77: "BED SIGN POT DOOR STAIRS SLAB GATE TRAPDOOR",
        85: "BENCH DOOR_OPEN DOOR_TOP DOOR_TOP_OPEN GATE_OPEN TRAPDOOR_OPEN PETAL",
        98: "DOOR_X DOOR_X_OPEN DOOR_X_TOP DOOR_X_TOP_OPEN FALLEN_NUT BED_END",
        107: "CABINET BOOKCASE SLABS",
        117: "STEPS",
        125: "PILLARS",
        133: "RAILS",
        141: "FLOORS",
        149: "TURNED",
        175: "LAST_TURNED COLOR_WOOL",
        186: "COLOR_GLASS",
        196: "COLOR_STONE",
        206: "BIRCH WALNUT BLUE_FLOWER WHITE_FLOWER BOARDS",
        214: "PANELS",
        254: "ENERGY_MODULE ENERGY_LIT",
        256: "STICK COAL IRON_INGOT GOLD_INGOT COPPER_INGOT DIAMOND BRICK APPLE",
        264: "RAW_MEAT COOKED_MEAT BERRIES PICK_WOOD PICK_STONE PICK_IRON AXE_WOOD AXE_STONE",
        272: "AXE_IRON SHOVEL_WOOD SHOVEL_STONE SHOVEL_IRON SWORD_WOOD SWORD_STONE SWORD_IRON DEBORITE",
        280: "PLATINUM_INGOT WOOL TULAMEENITE_INGOT ARMOR_FIRST",
        307: "EXTRA_TOOL_FIRST",
        323: "DEBORITE_INGOT PROTECTION_RUNE SADDLE BOAT HG_BOOK EGG_FIRST",
        338: "GLASS_BOTTLE HONEY_BOTTLE HONEYCOMB SHEARS CUT_FIRST",
        350: "ROAST_FIRST",
        358: "THREAD PAINTING BRUSH BOW ARROW ZOMBIE_EGG SKELETON_EGG SQUIRREL_EGG",
        366: "NUT BREAD APPLE_PIE BERRY_TART MUSHROOM_STEW SHIELD BUCKET WATER_BUCKET",
        374: "DYE",
        384: "BOATS",
        388: "MILK BROCACO_SEAL BROTA_SEAL VITRAL_SEAL BARAO_SEAL FERRUM_SEAL ARDELUME_SEAL PHILOSOPHER_STONE TULAMEENITE_TRANSMUTED_FIRST",
    }
    if _item_cap() >= 404:
        groups[400] = "BREWING_STAND POTION_HEAL POTION_BREATH POTION_WARD"
    if _item_cap() >= 408:
        groups[404] = "ENCHANT_PROTECTION_BOOK ENCHANT_RENEWAL_BOOK ENCHANT_MINOR_PROTECTION_BOOK ENCHANT_MINOR_RENEWAL_BOOK"
    if _item_cap() >= 422:
        groups[408] = "INDUSTRIAL_PISTON INDUSTRIAL_STICKY INDUSTRIAL_BENCH INDUSTRIAL_PRESS INDUSTRIAL_CRUSHER INDUSTRIAL_HOPPER INDUSTRIAL_DISPENSER INDUSTRIAL_SWITCH INDUSTRIAL_REPEATER INDUSTRIAL_INVERTER INDUSTRIAL_PLATE INDUSTRIAL_BUTTON INDUSTRIAL_CABLE INDUSTRIAL_HOIST"
    if _item_cap() >= 429:
        groups[422] = "BOSS_EGG_FIRST"
    if _item_cap() >= 432:
        groups[429] = "MINE_TRACK MINECART POWERED_TRACK"
    groups[432] = "LEATHER WATER_EGG_FIRST"
    groups[438] = "GAS_BALLOON WINDMILL"
    var constants: Dictionary = (Ids as Script).get_script_constant_map()
    for start: int in groups:
        var expected := start
        for key in groups[start].split(" "):
            _check(constants.get(key) == expected, "%s deveria valer %d" % [key, expected])
            expected += 1
    _check([Ids.BLOCK_COUNT, Ids.PETAL_FIRST, Ids.PETAL_LAST, Ids.LAST_STATE] == [86,91,97,106],
        "Limites dos blocos legados")
    _check(Ids.EGG_COUNT == 10 and Ids.ARMOR_PIECES == 4, "Tamanho das famílias de itens")
    _check(Ids.PANEL_BASE == [80,86,87,88,98,99,100,101,84,90], "Ordem dos estados dos painéis")


## As poções estendem o catálogo, mas os quatro IDs de armadura não mudam.
func _item_cap() -> int:
    if Items.is_valid(439):
        return 440
    if Items.is_valid(438):
        return 439
    if Items.is_valid(431):
        return 432
    if Items.is_valid(430):
        return 431
    if Items.is_valid(428):
        return 429
    if Items.is_valid(421):
        return 422
    for candidate in range(404, 408):
        if Items.is_valid(candidate):
            return 408
    for candidate in range(400, 404):
        if Items.is_valid(candidate):
            return 404
    return 400


func _check_tables() -> void:
    var blocks := Blocks.DEFS.keys()
    blocks.sort()
    _check(blocks == range(256), "Grade deve ocupar o byte inteiro, com 254 público e 255 interno")
    var items := Items.ITEMS.keys()
    items.sort()
    var cap := _item_cap()
    _check(items == range(256, cap), "Itens devem ocupar 256 a %d sem lacunas" % (cap - 1))
    for table in [Blocks.SHAPE, Blocks.EMIT, Blocks.TINTED, Blocks.OPAQUE, Blocks.SOLID,
            Blocks.HARD_BLOCK, Blocks.SOFT_BLOCK]:
        _check(table.size() == 256, "Tabela de blocos fora do limite do byte")
    _check(Blocks.TILES.size() == 768, "Faltam entradas de textura")
    var atlas_size := Atlas.get_image().get_size()
    var tile_count := atlas_size.x * atlas_size.y / (Atlas.TILE_SIZE * Atlas.TILE_SIZE)
    _check(Atlas.TILE_SIZE == 32, "Texturas devem ter 32 px")
    for id in items:
        var icon := Items.icon_tile(id)
        _check(icon >= 0 and icon < tile_count, "Ícone fora do atlas %d" % id)
    for id in range(256):
        _check(Blocks.is_valid(id) and not Items.ITEMS.has(id), "Colisão ou bloco inválido %d" % id)
        if not Blocks.DEFS.has(id):
            continue
        var d: Dictionary = Blocks.DEFS[id]
        _check(not d.n.is_empty() and Blocks.SHAPE[id] == d.shape and Blocks.EMIT[id] == d.emit
            and Blocks.TINTED[id] == d.tint, "Definição de bloco divergente %d" % id)
        for face in range(3):
            var tile: int = Blocks.TILES[id * 3 + face]
            _check(tile == [d.t,d.b,d.s][face] and tile >= 0 and tile < tile_count,
                "Textura inválida em %d, face %d" % [id,face])
    for id in [-1, 256, 65535] + range(388, 409):
        _check(not Blocks.is_valid(id), "ID externo aceito como bloco %d" % id)


func _check_inventory() -> void:
    var expected := range(1,34) + range(42,54) + range(55,61) + range(62,86) + [91]
    var cap := _item_cap()
    expected += range(107,149) + range(176,214) + [214,222,224,232,234,242,244,252,254] + range(256,cap)
    expected.erase(Ids.PROTECTION_RUNE)
    var palette := Items.creative_list()
    _check(Items.is_valid(Ids.PROTECTION_RUNE) and Ids.PROTECTION_RUNE not in palette,
        "Runa 324 é legado válido para saídas antigas, mas não aparece no Criativo")
    _check(Ids.PHILOSOPHER_STONE == 395 and palette.count(Ids.PHILOSOPHER_STONE) == 1
        and Items.max_stack(Ids.PHILOSOPHER_STONE) == 1 and not Items.is_block(Ids.PHILOSOPHER_STONE),
        "Pedra Filosofal é item não empilhável e aparece uma vez no Criativo")
    _check(palette == expected, "Paleta com ausências, duplicatas ou estados internos")
    var armor_tiles := {}
    for piece in range(Ids.ARMOR_PIECES):
        var transmuted: int = Ids.TULAMEENITE_TRANSMUTED_FIRST + piece
        var tile: int = Items.icon_tile(transmuted)
        armor_tiles[tile] = true
        _check(palette.count(transmuted) == 1 and Items.armor_piece(transmuted) == piece
            and Items.max_stack(transmuted) == 1 and not Items.is_block(transmuted) and tile == 321 + piece,
            "Peça transmutada única, não empilhável e no slot correto %d" % transmuted)
    _check(armor_tiles.size() == Ids.ARMOR_PIECES, "Armadura transmutada tem um ícone distinto por peça")
    if cap >= 404:
        var brewing_icons := {}
        for id in range(400, 404):
            brewing_icons[Items.icon_tile(id)] = true
            _check(palette.count(id) == 1 and not Items.is_block(id) and Items.icon_tile(id) == 325 + id - 400,
                "Item do alambique no catálogo único com ícone próprio %d" % id)
            if id > 400:
                _check(Items.max_stack(id) == 16, "Poções empilham até 16 %d" % id)
        _check(brewing_icons.size() == 4, "Bancada e poções não compartilham ícones")
    if cap >= 408:
        for book in range(404, 408):
            _check(palette.count(book) == 1 and not Items.is_block(book)
                and Items.max_stack(book) == 1 and Items.icon_tile(book) == 329 + book - 404,
                "Livro de encantamento único com ícone dedicado %d" % book)

    _check(palette.count(Ids.ENERGY_MODULE) == 1 and Ids.ENERGY_LIT not in palette
        and not Items.is_valid(Ids.ENERGY_LIT) and Blocks.EMIT[Ids.ENERGY_MODULE] == 0
        and Blocks.EMIT[Ids.ENERGY_LIT] == 13, "Módulo público único; estado aceso interno")
    _check(palette.count(Ids.BROTA_SEAL) == 1 and Items.max_stack(Ids.BROTA_SEAL) == 1,
        "Selo da Raiz Desperta tem um único ID no Criativo e não empilha")
    _check(palette.count(Ids.VITRAL_SEAL) == 1 and Items.max_stack(Ids.VITRAL_SEAL) == 1,
        "Selo do Prisma tem um único ID no Criativo e não empilha")
    _check(palette.count(Ids.BARAO_SEAL) == 1 and Items.max_stack(Ids.BARAO_SEAL) == 1,
        "Selo da Maré tem um único ID no Criativo e não empilha")
    _check(palette.count(Ids.FERRUM_SEAL) == 1 and Items.max_stack(Ids.FERRUM_SEAL) == 1,
        "Selo da Magnetita tem um único ID no Criativo e não empilha")
    _check(palette.count(Ids.ARDELUME_SEAL) == 1 and Items.max_stack(Ids.ARDELUME_SEAL) == 1,
        "Selo da Brasa tem um único ID no Criativo e não empilha")
    var inv := Inventory.new()
    var restored := Inventory.new()
    var legacy = inv.unpack_slot([Ids.PROTECTION_RUNE, 1, 0, 0])
    _check(legacy != null and legacy.id == Ids.PROTECTION_RUNE, "Inventário lê a runa de save legado")
    for id in expected:
        var count := Items.max_stack(id)
        _check(Items.is_valid(id) and Items.is_block(id) == (id < 256) and count > 0
            and Items.item_name(id) not in ["","?"], "Item público inválido %d" % id)
        inv.clear()
        _check(inv.add_item(id,count) == 0, "Falha ao adicionar %d" % id)
        var saved := inv.serialize()
        restored.deserialize(JSON.parse_string(JSON.stringify(saved)))
        _check(restored.count_of(id) == count and restored.serialize() == saved,
            "Pilha alterada ao reabrir %d" % id)
    for id in range(-1,256) + [cap,65535]:
        if id in expected:
            continue
        var stack = inv.unpack_slot([id,1,0])
        if id >= 92 and id <= 97:
            _check(stack != null and stack.id == 91, "Pétalas não normalizadas %d" % id)
        elif id == 61:
            # FULL_HIVE é aceito ao ler pilhas antigas, mas fica fora da paleta.
            _check(stack != null and stack.id == 61, "Leitura legada da colmeia cheia")
        else:
            _check(stack == null, "ID interno ou inexistente aceito no inventário %d" % id)


func _check_storage() -> void:
    var chunk := Chunk.new(-2,3)
    chunk.allocate()
    _check(Storage.MAGIC == 0x43425431 and Storage.VOLUME == 32768
        and Chunk.SIZE == 16 and Chunk.HEIGHT == 128 and chunk.blocks.size() == 32768,
        "Formato CBT1 alterado")
    # Exercita todos os bytes, inclusive os dois novos estados de energia, sem carregar o mundo.
    for i in range(chunk.blocks.size()):
        chunk.blocks[i] = i % 256
    var folder := ProjectSettings.globalize_path("user://check_ids_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()])
    if DirAccess.dir_exists_absolute(folder):
        _check(false, "Diretório de teste já existe")
        return
    _check(Storage.write_chunk(folder,-2,3,chunk.blocks), "Escrita CBT1")
    var path := Storage.chunk_path(folder,-2,3)
    var data := FileAccess.get_file_as_bytes(path)
    _check(data.size() > 12 and data.decode_u32(0) == 0x43425431 and data.decode_u32(4) == 32768
        and data.decode_u32(8) == data.size() - 12, "Cabeçalho CBT1")
    var loaded := Storage.read_chunk(folder,-2,3)
    _check(loaded == chunk.blocks and loaded.size() == 32768 and loaded[-1] == 255,
        "Perda de bytes na leitura CBT1")
    for entry in [path,folder + "/chunks",folder]:
        _check(DirAccess.remove_absolute(entry) == OK, "Limpeza do teste CBT1")
