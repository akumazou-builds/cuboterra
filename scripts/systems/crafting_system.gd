extends RefCounted
## Receitas de fabricação (mão e bancada) e de fundição (fornalha).

const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const _ENCHANTMENT_BOOKS := [
    Ids.ENCHANT_PROTECTION_BOOK, Ids.ENCHANT_RENEWAL_BOOK,
    Ids.ENCHANT_MINOR_PROTECTION_BOOK, Ids.ENCHANT_MINOR_RENEWAL_BOOK,
]

static var RECIPES: Array = _build_recipes()
static var SMELT: Dictionary = _build_smelt()


static func _r(result: int, count: int, pattern: Array, bench: bool = false) -> Dictionary:
    return {"id": result, "n": count, "pattern": pattern, "bench": bench}


static func _build_recipes() -> Array:
    var plank: int = Ids.PLANKS
    var stone: int = Ids.STONE
    var stick: int = Ids.STICK
    var iron := Ids.IRON_INGOT
    var polished := Ids.POLISHED_STONE
    var module := Ids.ENERGY_MODULE
    var r: Array = [
        _r(Ids.WIND_GENERATOR, 1, [[Ids.COPPER_INGOT, iron], [plank, iron], [Ids.COPPER_INGOT, 0]], true),
        _r(Ids.HYDRO_GENERATOR, 1, [[plank, iron, plank], [Ids.COPPER_INGOT, plank, iron], [0, plank, 0]], true),
        _r(Ids.ELECTRIC_LAMP, 1, [[Ids.GLASS, Ids.COPPER_INGOT], [Ids.GLASS, iron]]),
        _r(Ids.WINDMILL, 1, [[plank, plank], [stick, plank], [Ids.COPPER_INGOT, 0]], true),
        _r(Ids.THREAD, 4, [[Ids.WOOL]]),
        _r(Ids.PAINTING, 1, [[stick, stick, stick], [stick, Ids.WOOL, stick], [stick, stick, stick]], true),
        _r(Ids.SHIELD,1,[[plank,Ids.IRON_INGOT,plank],[plank,plank,plank],[0,plank,0]],true),
        _r(Ids.BOW, 1, [[0, stick, Ids.THREAD], [stick, 0, Ids.THREAD], [0, stick, Ids.THREAD]], true),
        _r(Ids.ARROW, 6, [[Ids.GRAVEL], [stick]]),
        _r(Ids.BRUSH, 1, [[Ids.THREAD, Ids.THREAD], [stick, 0]]),
        _r(plank, 4, [[Ids.LOG_OAK]]),
        _r(plank, 4, [[Ids.LOG_PINE]]),
        _r(plank,4,[[Ids.CHERRY_LOG]]),
        _r(stick, 4, [[plank], [plank]]),
        _r(Ids.WORKBENCH, 1, [[plank, plank], [plank, plank]]),
        _r(Ids.GLASS_BOTTLE,3,[[Ids.GLASS,0,Ids.GLASS],[0,Ids.GLASS,0]],true),
        _r(Ids.GAS_BALLOON, 2, [[0,Ids.WOOL,0],[Ids.WOOL,Ids.GLASS_BOTTLE,Ids.WOOL],[Ids.THREAD,Ids.TORCH,Ids.THREAD]], true),
        _r(Ids.SHEARS,1,[[0,Ids.IRON_INGOT],[Ids.IRON_INGOT,0]]),
        _r(Ids.HIVE,1,[[plank,plank,plank],[Ids.HONEYCOMB,Ids.HONEYCOMB,Ids.HONEYCOMB],[plank,plank,plank]],true),
        _r(Ids.TORCH, 4, [[Ids.COAL], [stick]]),
        _r(Ids.ENERGY_MODULE, 2, [[Ids.COPPER_INGOT], [Ids.GLASS], [Ids.IRON_INGOT]], true),
        _r(Ids.INDUSTRIAL_PISTON, 1, [[0, iron, 0], [polished, module, polished], [0, plank, 0]], true),
        _r(Ids.INDUSTRIAL_STICKY, 1, [[Ids.HONEYCOMB], [Ids.INDUSTRIAL_PISTON]], true),
        _r(Ids.INDUSTRIAL_BENCH, 1, [[iron, Ids.WORKBENCH, iron], [polished, module, polished]], true),
        _r(Ids.INDUSTRIAL_PRESS, 1, [[iron, Ids.INDUSTRIAL_PISTON, iron], [polished, module, polished]], true),
        _r(Ids.INDUSTRIAL_CRUSHER, 1, [[Ids.COBBLE, Ids.COBBLE, Ids.COBBLE], [iron, module, iron], [0, polished, 0]], true),
        _r(Ids.INDUSTRIAL_HOPPER, 1, [[iron, Ids.CRATE, iron], [0, iron, 0]], true),
        _r(Ids.INDUSTRIAL_DISPENSER, 1, [[polished, Ids.COPPER_INGOT, polished], [iron, module, iron], [0, Ids.CHEST, 0]], true),
        _r(Ids.INDUSTRIAL_SWITCH, 1, [[0, stick], [polished, Ids.COPPER_INGOT]], true),
        _r(Ids.INDUSTRIAL_REPEATER, 1, [[Ids.COPPER_INGOT, module, Ids.COPPER_INGOT], [0, polished, 0]], true),
        _r(Ids.INDUSTRIAL_INVERTER, 1, [[0, Ids.TORCH, 0], [iron, module, iron], [0, Ids.COPPER_INGOT, 0]], true),
        _r(Ids.INDUSTRIAL_PLATE, 1, [[Ids.SLAB, Ids.SLAB, Ids.SLAB], [0, Ids.COPPER_INGOT, 0]], true),
        _r(Ids.INDUSTRIAL_BUTTON, 1, [[Ids.STONE], [Ids.COPPER_INGOT]], true),
        _r(Ids.INDUSTRIAL_CABLE, 2, [[Ids.COPPER_INGOT, Ids.THREAD]], true),
        _r(Ids.INDUSTRIAL_HOIST, 1, [[iron, Ids.THREAD, iron],
            [plank, Ids.INDUSTRIAL_STICKY, plank], [0, Ids.THREAD, 0]], true),
        _r(Ids.PHILOSOPHER_STONE, 1, [[0, Ids.GOLD_INGOT, 0], [Ids.GLASS, Ids.DEBORITE_INGOT, Ids.GLASS], [0, Ids.GOLD_INGOT, 0]], true),
        {"id": Ids.CEMENT, "n": 2, "unordered": [Ids.SAND, Ids.GRAVEL]},
        _r(Ids.POLISHED_STONE, 4, [[stone, stone], [stone, stone]]),
        _r(Ids.SAND_BLOCK, 4, [[Ids.SAND, Ids.SAND], [Ids.SAND, Ids.SAND]]),
        _r(Ids.WOOD_BLOCK, 4, [[plank, plank, plank], [plank, 0, 0]], true),
        _r(Ids.FURNACE, 1, [[stone, stone, stone], [stone, 0, stone], [stone, stone, stone]], true),
        _r(Ids.CHEST, 1, [[plank, plank, plank], [plank, 0, plank], [plank, plank, plank]], true),
        _r(Ids.COPPER_INGOT, 1, [[Ids.COPPER_ORE], [Ids.COPPER_ORE]]),
        {"id": Ids.DEBORITE_INGOT, "n": 1, "unordered": [Ids.DEBORITE, Ids.PLATINUM_INGOT]},
        _r(Ids.BOAT, 1, [[plank,0,plank],[plank,plank,plank]],true),
        _r(Ids.MINE_TRACK, 8, [[iron, 0, iron], [iron, stick, iron], [iron, 0, iron]], true),
        _r(Ids.POWERED_TRACK, 6, [[Ids.GOLD_INGOT, Ids.ENERGY_MODULE, Ids.GOLD_INGOT],
            [Ids.GOLD_INGOT, Ids.MINE_TRACK, Ids.GOLD_INGOT], [Ids.GOLD_INGOT, stick, Ids.GOLD_INGOT]], true),
        _r(Ids.MINECART, 1, [[iron, 0, iron], [iron, plank, iron]], true),
        _r(Ids.SADDLE, 1, [[Ids.WOOL, Ids.WOOL, Ids.WOOL],[Ids.IRON_INGOT,0,Ids.IRON_INGOT]],true),
        _r(Ids.PLATINUM_INGOT, 1, [[Ids.PLATINUM_ORE], [Ids.PLATINUM_ORE]]),
        {"id": Ids.TULAMEENITE_INGOT, "n": 1, "unordered": [Ids.IRON_INGOT, Ids.COPPER_INGOT, Ids.PLATINUM_INGOT]},
        _r(Ids.BRICKS, 1, [[Ids.BRICK, Ids.BRICK], [Ids.BRICK, Ids.BRICK]], true),
    ]
    var wheat := Ids.WHEAT
    var clay := Ids.BRICK
    r.append_array([
        _r(Ids.BREAD, 1, [[wheat,wheat,wheat]], true),
        _r(Ids.APPLE_PIE, 1, [[Ids.APPLE,Ids.APPLE],[wheat,wheat]]),
        _r(Ids.BERRY_TART, 1, [[Ids.BERRIES,Ids.BERRIES],[wheat,wheat]]),
        {"id":Ids.MUSHROOM_STEW,"n":1,"unordered":[Ids.MUSHROOM_RED,Ids.MUSHROOM_BROWN,Ids.WHEAT]},
        _r(Ids.PLASTER, 4, [[Ids.CEMENT, Ids.SAND]]),
        _r(Ids.BEIGE_PLASTER, 2, [[Ids.PLASTER, Ids.DIRT]]),
        _r(Ids.TIMBER, 4, [[Ids.LOG_OAK], [Ids.LOG_OAK]]),
        _r(Ids.COBBLE, 2, [[stone, Ids.GRAVEL]]),
        _r(Ids.ROOF_TILE, 4, [[clay, clay, clay]], true),
        _r(Ids.THATCH, 4, [[wheat, wheat], [wheat, wheat]]),
        _r(Ids.LANTERN, 1, [[Ids.IRON_INGOT], [Ids.TORCH], [Ids.GLASS]], true),
        _r(Ids.BARREL, 1, [[plank, Ids.IRON_INGOT, plank], [plank, 0, plank], [plank, plank, plank]], true),
        _r(Ids.HAY, 1, [[wheat, wheat, wheat], [wheat, wheat, wheat], [wheat, wheat, wheat]], true),
        _r(wheat, 9, [[Ids.HAY]]),
        _r(Ids.FENCE, 3, [[stick, plank, stick], [stick, plank, stick]], true),
        _r(Ids.SHUTTER, 2, [[stick, plank], [stick, plank]]),
        _r(Ids.CABINET, 1, [[plank,plank,plank],[plank,Ids.CHEST,plank],[stick,0,stick]], true),
        _r(Ids.BOOKCASE, 1, [[plank,plank,plank],[stick,Ids.CRATE,stick],[plank,plank,plank]], true),
        _r(Ids.BUCKET, 1, [[Ids.IRON_INGOT,0,Ids.IRON_INGOT],[0,Ids.IRON_INGOT,0]], true),
        _r(Ids.CRATE, 1, [[stick, plank, stick], [plank, 0, plank], [stick, plank, stick]], true),
        _r(Ids.TABLE, 1, [[plank, plank, plank], [stick, 0, stick]], true),
        _r(Ids.CHAIR, 1, [[plank, 0], [plank, plank], [stick, stick]], true),
        _r(Ids.BED, 1, [[Ids.WOOL, Ids.WOOL], [plank, plank]]),
        _r(Ids.SIGN, 2, [[plank, plank, plank], [0, stick, 0]], true),
        _r(Ids.POT, 1, [[clay, 0, clay], [0, clay, 0]], true),
        _r(Ids.BREWING_STAND, 1, [[Ids.GLASS, 0, Ids.GLASS],
            [Ids.IRON_INGOT, Ids.POT, Ids.IRON_INGOT], [0, Ids.IRON_INGOT, 0]], true),
        _r(Ids.DOOR, 2, [[plank, plank], [plank, plank], [plank, plank]], true),
        _r(Ids.STAIRS, 4, [[stone, 0, 0], [stone, stone, 0], [stone, stone, stone]], true),
        _r(Ids.SLAB, 6, [[stone, stone, stone]], true),
        _r(Ids.GATE, 1, [[plank, stick, plank], [plank, stick, plank]], true),
        _r(Ids.TRAPDOOR, 2, [[plank, plank, plank], [plank, plank, plank]], true),
        _r(Ids.BENCH, 1, [[plank, plank], [stick, stick]])
    ])
    for i in range(Ids.BUILD_MATERIALS.size()):
        var base: int = Ids.BUILD_MATERIALS[i]
        r.append(_r(Ids.SLABS+i,6,[[base,base,base]],true))
        r.append(_r(Ids.STEPS+i,4,[[base,0,0],[base,base,0],[base,base,base]],true))
        r.append(_r(Ids.PILLARS+i,3,[[base],[base],[base]],true))
        r.append(_r(Ids.RAILS+i,4,[[base,stick,base],[base,0,base]],true))
        r.append(_r(Ids.FLOORS+i,8,[[base,base]]))
    for i in range(4):
        var log_id: int = [Ids.LOG_PINE,Ids.CHERRY_LOG,Ids.BIRCH,Ids.WALNUT][i]
        var board := Ids.BOARDS+i
        r.append(_r(board,8,[[log_id,log_id]]))
        if i >= 2:
            r.append(_r(board,4,[[log_id]]))
        r.append(_r(Ids.PANELS+10*i,2,[[board,board],[board,board],[board,board]],true))
        r.append(_r(Ids.PANELS+10*i+8,2,[[board,board,board],[board,board,board]],true))
        r.append(_r(Ids.BOATS+i,1,[[board,0,board],[board,board,board]],true))
    for i in range(10):
        var dye := Ids.DYE+i
        if i < 5:
            var pigment: int = [Ids.FLOWER_RED,Ids.FLOWER_YELLOW,Ids.BLUE_FLOWER,Ids.WHITE_FLOWER,Ids.COAL][i]
            r.append(_r(dye,2,[[pigment]]))
        else:
            var mix: Array = [[0,1],[1,2],[0,2],[0,3],[2,3]][i-5]
            r.append({"id":dye,"n":2,"unordered":[Ids.DYE+mix[0],Ids.DYE+mix[1]]})
        for base: int in [Ids.WOOL,Ids.GLASS,Ids.CONCRETE]:
            var first := Ids.COLOR_WOOL if base == Ids.WOOL else (Ids.COLOR_GLASS if base == Ids.GLASS else Ids.COLOR_STONE)
            r.append({"id":first+i,"n":1,"unordered":[base,dye]})
    var materials: Array[int] = [plank, stone, Ids.IRON_INGOT]
    for i in range(materials.size()):
        var m: int = materials[i]
        r.append(_r(Ids.PICK_WOOD + i, 1, [[m, m, m], [0, stick, 0], [0, stick, 0]], true))
        r.append(_r(Ids.AXE_WOOD + i, 1, [[m, m], [m, stick], [0, stick]], true))
        r.append(_r(Ids.SHOVEL_WOOD + i, 1, [[m], [stick], [stick]], true))
        r.append(_r(Ids.SWORD_WOOD + i, 1, [[m], [m], [stick]], true))
    var metals: Array[int] = [Ids.GOLD_INGOT, Ids.DIAMOND, Ids.TULAMEENITE_INGOT, Ids.DEBORITE_INGOT]
    for m in range(metals.size()):
        var material: int = metals[m]
        var id: int = Ids.EXTRA_TOOL_FIRST + m * 4
        r.append(_r(id, 1, [[material,material,material],[0,stick,0],[0,stick,0]],true))
        r.append(_r(id+1, 1, [[material,material],[material,stick],[0,stick]],true))
        r.append(_r(id+2, 1, [[material],[stick],[stick]],true))
        r.append(_r(id+3, 1, [[material],[material],[stick]],true))
    for m in range(Ids.ARMOR_MATERIALS.size()):
        var ingredient: int = Ids.ARMOR_MATERIALS[m]
        var id: int = Ids.ARMOR_FIRST + m * Ids.ARMOR_PIECES
        r.append(_r(id, 1, [[ingredient, ingredient, ingredient], [ingredient, 0, ingredient]], true))
        r.append(_r(id + 1, 1, [[ingredient, 0, ingredient], [ingredient, ingredient, ingredient], [ingredient, ingredient, ingredient]], true))
        r.append(_r(id + 2, 1, [[ingredient, ingredient, ingredient], [ingredient, 0, ingredient], [ingredient, 0, ingredient]], true))
        r.append(_r(id + 3, 1, [[ingredient, 0, ingredient], [ingredient, 0, ingredient]], true))
    for recipe: Dictionary in r:
        var need: Dictionary = {}
        var rows: Array = [recipe.unordered] if recipe.has("unordered") else recipe.pattern
        for row in rows:
            for id: int in row:
                if id != 0:
                    need[id] = int(need.get(id,0))+1
        recipe["need"]=need
    return r

static func available_recipes(slots: Array) -> Array:
    var owned: Dictionary = {}
    var available: Array = []
    var enchantable: Array[Stack] = []
    var books: Dictionary[int, bool] = {}
    var transmutable: Dictionary = {}
    var has_carbon := false
    var has_catalyst := false
    for i in range(mini(36,slots.size())):
        var s = slots[i]
        if s==null: continue
        owned[s.id]=int(owned.get(s.id,0))+s.count
        if s is Stack:
            if _valid_enchantment_book(s):
                books[s.id] = true
            elif ItemDB.armor_piece(s.id) >= 0:
                enchantable.append(s)
            if s.id == Ids.COAL:
                has_carbon = has_carbon or _valid_alchemy_reagent(s, Ids.COAL)
            elif s.id == Ids.PHILOSOPHER_STONE:
                has_catalyst = has_catalyst or _valid_alchemy_reagent(s, Ids.PHILOSOPHER_STONE)
            else:
                var result := ItemDB.transmuted_armor_result(s.id)
                if result > 0 and _transmuted_durability(s, result) > 0:
                    transmutable[Vector3i(s.id, s.protection, s.feather_falling)] = result
    var boards := []
    for id in [Ids.PLANKS,Ids.BOARDS,Ids.BOARDS+1,Ids.BOARDS+2,Ids.BOARDS+3]:
        for i in range(mini(9,owned.get(id,0))):
            boards.append(id)
    for recipe: Dictionary in RECIPES:
        var substitute := false
        var enough := true
        for id: int in recipe.need:
            if int(owned.get(id,0))<int(recipe.need[id]):
                if id==Ids.PLANKS and recipe.id not in [Ids.DOOR,Ids.TRAPDOOR,Ids.BOAT] and boards.size()>=recipe.need[id]:
                    substitute = true
                    continue
                enough=false
                break
        if not enough:
            continue
        if substitute:
            var shown := recipe.duplicate(true)
            var index := 0
            shown.need.erase(Ids.PLANKS)
            for row in shown.pattern:
                for x in row.size():
                    if row[x]==Ids.PLANKS:
                        row[x] = boards[index]
                        shown.need[row[x]] = int(shown.need.get(row[x],0))+1
                        index += 1
            available.append(shown)
        else:
            available.append(recipe)
    for book_id: int in _ENCHANTMENT_BOOKS:
        if not books.has(book_id):
            continue
        var shown: Dictionary[Vector3i, bool] = {}
        for piece in enchantable:
            var application := _enchantment_recipe(piece, book_id)
            if application.is_empty():
                continue
            var effect := Vector3i(piece.id, application["protection"], application.get("feather_falling", 0))
            if shown.has(effect):
                continue
            shown[effect] = true
            # O livro informa a aplicação, não o desgaste de uma peça específica.
            application.erase("durability")
            if application["protection"] == 0:
                application.erase("protection")
            available.append(application)
    if has_carbon and has_catalyst:
        for piece: Vector3i in transmutable:
            available.append(_transmutation_recipe(piece.x, transmutable[piece], piece.y, piece.z))
    return available


static func _valid_enchantment_book(book: Stack) -> bool:
    return _ENCHANTMENT_BOOKS.has(book.id) \
        and book.count > 0 and book.count <= ItemDB.max_stack(book.id) \
        and book.durability == 0 and book.protection == 0 and book.art.is_empty()


static func _enchantment_recipe(piece: Stack, book_id: int) -> Dictionary:
    if ItemDB.armor_piece(piece.id) < 0 or piece.count != 1 or piece.protection < 0 or piece.protection > 4:
        return {}
    var maximum := ItemDB.max_durability(piece.id)
    if piece.durability <= 0 or piece.durability > maximum:
        return {}
    var protection := piece.protection
    var durability := piece.durability
    var minor := book_id == Ids.ENCHANT_MINOR_PROTECTION_BOOK or book_id == Ids.ENCHANT_MINOR_RENEWAL_BOOK
    var renewal := book_id == Ids.ENCHANT_RENEWAL_BOOK or book_id == Ids.ENCHANT_MINOR_RENEWAL_BOOK
    if renewal:
        if durability == maximum:
            return {}
        var repair_pct := 15 if minor else 35
        # Teto exato da fração de durabilidade máxima, sem conversão a float.
        @warning_ignore("integer_division")
        var restore := (maximum * repair_pct + 99) / 100
        durability = mini(maximum, durability + restore)
    else:
        var protection_cap := 2 if book_id == Ids.ENCHANT_MINOR_PROTECTION_BOOK else 4
        if book_id not in [Ids.ENCHANT_PROTECTION_BOOK, Ids.ENCHANT_MINOR_PROTECTION_BOOK] or protection >= protection_cap:
            return {}
        protection += 1
    var recipe := {
        "id": piece.id, "n": 1, "protection": protection, "durability": durability,
        "enchantment": "renewal" if renewal else "protection", "renewal": renewal,
        "enchantment_tier": "minor" if minor else "superior",
        "unordered": [piece.id, book_id], "need": {piece.id: 1, book_id: 1},
    }
    if piece.feather_falling > 0:
        recipe["feather_falling"] = piece.feather_falling
    return recipe


static func _match_enchantment(slots: Array) -> Dictionary:
    var piece_slot := -1
    var book_slot := -1
    for i in range(slots.size()):
        var stack: Stack = slots[i]
        if stack == null:
            continue
        if book_slot < 0 and _valid_enchantment_book(stack):
            book_slot = i
        elif piece_slot < 0 and ItemDB.armor_piece(stack.id) >= 0:
            piece_slot = i
        else:
            return {}
    if piece_slot < 0 or book_slot < 0:
        return {}
    var recipe := _enchantment_recipe(slots[piece_slot], slots[book_slot].id)
    if not recipe.is_empty():
        recipe["consume_slots"] = PackedInt32Array([piece_slot, book_slot])
    return recipe


## Entrada informativa: a Pedra é necessária, mas não está entre os consumos.
static func _transmutation_recipe(original: int, result: int, protection: int, feather := 0) -> Dictionary:
    var recipe := {
        "id": result, "n": 1, "bench": true, "transmutation": true,
        "catalyst": Ids.PHILOSOPHER_STONE, "unordered": [original, Ids.COAL, Ids.PHILOSOPHER_STONE],
        "need": {original: 1, Ids.COAL: 1, Ids.PHILOSOPHER_STONE: 1},
    }
    if protection > 0:
        recipe["protection"] = protection
    if feather > 0:
        recipe["feather_falling"] = feather
    return recipe


static func _valid_alchemy_reagent(stack: Stack, expected: int) -> bool:
    return stack.id == expected and stack.count > 0 and stack.count <= ItemDB.max_stack(expected) \
        and (expected != Ids.PHILOSOPHER_STONE or stack.count == 1) \
        and stack.durability == 0 and stack.protection == 0 and stack.art.is_empty()


static func _transmuted_durability(piece: Stack, result: int) -> int:
    if piece.count != 1 or piece.protection < 0 or piece.protection > 4:
        return 0
    var previous_max := ItemDB.max_durability(piece.id)
    var next_max := ItemDB.max_durability(result)
    if previous_max <= 0 or next_max <= 0 or piece.durability <= 0 or piece.durability > previous_max:
        return 0
    # Truncar evita aumentar a proporção de durabilidade já disponível.
    @warning_ignore("integer_division")
    return piece.durability * next_max / previous_max


static func _match_transmutation(slots: Array) -> Dictionary:
    var piece_slot := -1
    var carbon_slot := -1
    var stone_found := false
    for i in range(slots.size()):
        var stack: Stack = slots[i]
        if stack == null:
            continue
        if stack.id == Ids.COAL and carbon_slot < 0 and _valid_alchemy_reagent(stack, Ids.COAL):
            carbon_slot = i
        elif stack.id == Ids.PHILOSOPHER_STONE and not stone_found and _valid_alchemy_reagent(stack, Ids.PHILOSOPHER_STONE):
            stone_found = true
        elif piece_slot < 0 and ItemDB.transmuted_armor_result(stack.id) > 0:
            piece_slot = i
        else:
            return {}
    if piece_slot < 0 or carbon_slot < 0 or not stone_found:
        return {}
    var piece: Stack = slots[piece_slot]
    var result := ItemDB.transmuted_armor_result(piece.id)
    var left := _transmuted_durability(piece, result)
    if left <= 0:
        return {}
    var recipe := _transmutation_recipe(piece.id, result, piece.protection, piece.feather_falling)
    recipe["durability"] = left
    recipe["consume_slots"] = PackedInt32Array([piece_slot, carbon_slot])
    return recipe


static func _build_smelt() -> Dictionary:
    var results := {
        Ids.IRON_ORE: Ids.IRON_INGOT, Ids.GOLD_ORE: Ids.GOLD_INGOT, Ids.COPPER_ORE: Ids.COPPER_INGOT,
        Ids.SAND: Ids.GLASS, Ids.DIRT: Ids.BRICK, Ids.RAW_MEAT: Ids.COOKED_MEAT,
        Ids.LOG_OAK: Ids.COAL, Ids.LOG_PINE: Ids.COAL,
    }
    for i in range(Ids.MEAT_NAMES.size()):
        results[Ids.CUT_FIRST + i] = Ids.ROAST_FIRST + i
    return results


## Desloca a receita dentro da grade, aceitando também o espelho horizontal.
static func match_grid(slots: Array, width: int) -> Dictionary:
    if (width != 2 and width != 3) or slots.size() != width * width:
        return {}
    var left: int = width
    var top: int = width
    var right: int = -1
    var bottom: int = -1
    for i in range(slots.size()):
        if slots[i] != null:
            if not (slots[i] is Stack):
                return {}
            left = mini(left, i % width)
            right = maxi(right, i % width)
            @warning_ignore("integer_division")
            var row := i / width
            top = mini(top, row)
            bottom = maxi(bottom, row)
    if right < 0:
        return {}
    var w: int = right - left + 1
    var h: int = bottom - top + 1
    var ingredients: Array = []
    var wood_grid := false
    for stack in slots:
        if stack != null:
            ingredients.append(stack.id)
            if stack.id >= Ids.BOARDS and stack.id < Ids.BOARDS+4:
                wood_grid = true
    if width == 3 and ingredients.size() == 3:
        var alchemy := _match_transmutation(slots)
        if not alchemy.is_empty():
            return alchemy
    if ingredients.size() == 2 and (_ENCHANTMENT_BOOKS.has(ingredients[0]) \
            or _ENCHANTMENT_BOOKS.has(ingredients[1])):
        return _match_enchantment(slots)
    ingredients.sort()
    if ingredients.size() == 2 and ingredients[0] >= Ids.COLOR_WOOL and ingredients[0] < Ids.COLOR_GLASS and ingredients[1] >= Ids.DYE and ingredients[1] < Ids.DYE+10:
        return {"id":Ids.COLOR_WOOL+ingredients[1]-Ids.DYE,"n":1}
    for recipe: Dictionary in RECIPES:
        if recipe.has("unordered"):
            if ingredients == recipe["unordered"]:
                return recipe
            continue
        var pattern: Array = recipe["pattern"]
        if (width == 2 and recipe["bench"]) or pattern.size() != h or pattern[0].size() != w:
            continue
        var forward: bool = true
        var mirrored: bool = true
        for y in range(h):
            for x in range(w):
                var stack = slots[(top + y) * width + left + x]
                var id: int = int(stack.id) if stack != null else 0
                forward = forward and id == int(pattern[y][x])
                mirrored = mirrored and id == int(pattern[y][w - 1 - x])
        if forward or mirrored:
            return recipe
    if wood_grid:
        # Preserva as receitas específicas antes de aceitar outras tábuas em usos comuns.
        var generic := slots.duplicate()
        for i in range(generic.size()):
            if generic[i] != null and generic[i].id >= Ids.BOARDS and generic[i].id < Ids.BOARDS+4:
                generic[i] = Stack.new(Ids.PLANKS)
        var fallback := match_grid(generic,width)
        if fallback.get("id",0) not in [Ids.DOOR,Ids.TRAPDOOR,Ids.BOAT]:
            return fallback
    return {}


## Entrega um lote e consome somente os ingredientes, nunca o catalisador.
static func take_grid(slots: Array, width: int, cursor):
    var recipe: Dictionary = match_grid(slots, width)
    if recipe.is_empty():
        return null
    var id: int = recipe["id"]
    var amount: int = recipe["n"]
    if cursor != null and (recipe.has("consume_slots") or cursor.id != id \
            or cursor.count + amount > ItemDB.max_stack(id)):
        return null
    if recipe.has("consume_slots"):
        var created := Stack.new(id, amount, recipe["durability"], recipe.get("protection", 0),
            "", 0, recipe.get("feather_falling", 0))
        for index: int in recipe["consume_slots"]:
            _consume_one(slots, index)
        return created
    for i in range(slots.size()):
        if slots[i] != null:
            _consume_one(slots, i)
    if cursor == null:
        return Stack.new(id, amount, recipe.get("durability",-1), recipe.get("protection",0))
    cursor.count += amount
    return cursor


static func _consume_one(slots: Array, index: int) -> void:
    slots[index].count -= 1
    if slots[index].count <= 0:
        slots[index] = null


# ------------------------------------------------------------------ fornalha

static func smelt_result(input_id: int) -> int:
    return SMELT.get(input_id, 0)
