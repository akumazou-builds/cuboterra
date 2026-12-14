extends RefCounted
## Receitas de fabricação (mão e bancada) e de fundição (fornalha).

const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

static var RECIPES: Array = _build_recipes()
static var SMELT: Dictionary = _build_smelt()


static func _r(result: int, count: int, pattern: Array, bench: bool = false) -> Dictionary:
    return {"id": result, "n": count, "pattern": pattern, "bench": bench}


static func _build_recipes() -> Array:
    var plank: int = Ids.PLANKS
    var stone: int = Ids.STONE
    var stick: int = Ids.STICK
    var r: Array = [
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
        _r(Ids.SHEARS,1,[[0,Ids.IRON_INGOT],[Ids.IRON_INGOT,0]]),
        _r(Ids.HIVE,1,[[plank,plank,plank],[Ids.HONEYCOMB,Ids.HONEYCOMB,Ids.HONEYCOMB],[plank,plank,plank]],true),
        _r(Ids.TORCH, 4, [[Ids.COAL], [stick]]),
        {"id": Ids.CEMENT, "n": 2, "unordered": [Ids.SAND, Ids.GRAVEL]},
        _r(Ids.POLISHED_STONE, 4, [[stone, stone], [stone, stone]]),
        _r(Ids.SAND_BLOCK, 4, [[Ids.SAND, Ids.SAND], [Ids.SAND, Ids.SAND]]),
        _r(Ids.WOOD_BLOCK, 4, [[plank, plank, plank], [plank, 0, 0]], true),
        _r(Ids.FURNACE, 1, [[stone, stone, stone], [stone, 0, stone], [stone, stone, stone]], true),
        _r(Ids.CHEST, 1, [[plank, plank, plank], [plank, 0, plank], [plank, plank, plank]], true),
        _r(Ids.COPPER_INGOT, 1, [[Ids.COPPER_ORE], [Ids.COPPER_ORE]]),
        {"id": Ids.DEBORITE_INGOT, "n": 1, "unordered": [Ids.DEBORITE, Ids.PLATINUM_INGOT]},
        {"id": Ids.PROTECTION_RUNE, "n": 1, "unordered": [Ids.COAL, Ids.GOLD_INGOT]},
        _r(Ids.BOAT, 1, [[plank,0,plank],[plank,plank,plank]],true),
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
        _r(Ids.DOOR, 2, [[plank, plank], [plank, plank], [plank, plank]], true),
        _r(Ids.STAIRS, 4, [[stone, 0, 0], [stone, stone, 0], [stone, stone, stone]], true),
        _r(Ids.SLAB, 6, [[stone, stone, stone]], true),
        _r(Ids.GATE, 1, [[plank, stick, plank], [plank, stick, plank]], true),
        _r(Ids.TRAPDOOR, 2, [[plank, plank, plank], [plank, plank, plank]], true),
        _r(Ids.BENCH, 1, [[plank, plank], [stick, stick]])
    ])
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
    var armor: Dictionary = {}
    for i in range(mini(36,slots.size())):
        var s = slots[i]
        if s==null: continue
        owned[s.id]=int(owned.get(s.id,0))+s.count
        if ItemDB.armor_piece(s.id)>=0 and s.protection<4:
            armor[Vector2i(s.id,s.protection+1)]=true
    for recipe: Dictionary in RECIPES:
        var enough := true
        for id: int in recipe.need:
            if int(owned.get(id,0))<int(recipe.need[id]):
                enough=false
                break
        if enough: available.append(recipe)
    if owned.has(Ids.PROTECTION_RUNE):
        for piece: Vector2i in armor:
            available.append({"id":piece.x,"n":1,"protection":piece.y,"unordered":[piece.x,Ids.PROTECTION_RUNE],"need":{piece.x:1,Ids.PROTECTION_RUNE:1}})
    return available


static func _build_smelt() -> Dictionary:
    var results := {
        Ids.IRON_ORE: Ids.IRON_INGOT, Ids.GOLD_ORE: Ids.GOLD_INGOT,
        Ids.SAND: Ids.GLASS, Ids.DIRT: Ids.BRICK, Ids.RAW_MEAT: Ids.COOKED_MEAT,
        Ids.LOG_OAK: Ids.COAL, Ids.LOG_PINE: Ids.COAL,
    }
    for i in range(Ids.MEAT_NAMES.size()):
        results[Ids.CUT_FIRST + i] = Ids.ROAST_FIRST + i
    return results


## Desloca a receita dentro da grade, aceitando também o espelho horizontal.
static func match_grid(slots: Array, width: int) -> Dictionary:
    var left: int = width
    var top: int = width
    var right: int = -1
    var bottom: int = -1
    for i in range(slots.size()):
        if slots[i] != null:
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
    for recipe: Dictionary in RECIPES:
        if recipe.has("unordered"):
            var ingredients: Array = []
            for stack in slots:
                if stack != null:
                    ingredients.append(stack.id)
            ingredients.sort()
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
    var piece = null
    var rune: bool = false
    var count: int = 0
    for stack in slots:
        if stack != null:
            count += 1
            if ItemDB.armor_piece(stack.id) >= 0:
                piece = stack
            elif stack.id == Ids.PROTECTION_RUNE:
                rune = true
    if count == 2 and rune and piece != null and piece.protection < 4:
        return {"id":piece.id, "n":1, "protection":piece.protection+1, "durability":piece.durability}
    return {}


## Entrega um lote e consome uma unidade em cada espaço ocupado.
static func take_grid(slots: Array, width: int, cursor):
    var recipe: Dictionary = match_grid(slots, width)
    if recipe.is_empty():
        return null
    var id: int = recipe["id"]
    var amount: int = recipe["n"]
    if cursor != null and (cursor.id != id or cursor.count + amount > ItemDB.max_stack(id)):
        return null
    for i in range(slots.size()):
        if slots[i] != null:
            slots[i].count -= 1
            if slots[i].count <= 0:
                slots[i] = null
    if cursor == null:
        return Stack.new(id, amount, recipe.get("durability",-1), recipe.get("protection",0))
    cursor.count += amount
    return cursor


# ------------------------------------------------------------------ fornalha

static func smelt_result(input_id: int) -> int:
    return SMELT.get(input_id, 0)
