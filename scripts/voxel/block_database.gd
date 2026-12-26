extends RefCounted
## Banco de dados central de blocos: propriedades, texturas, mineração e tabelas rápidas para o mesher.

const Ids = preload("res://scripts/core/ids.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

const SHAPE_CUBE := 0
const SHAPE_CROSS := 1
const SHAPE_LIQUID := 2
const SHAPE_GLASS := 3
const SHAPE_NONE := 4
const SHAPE_LAYER := 5
const SHAPE_DETAIL := 6
static var DOOR_UPPER := {
    Ids.DOOR: Ids.DOOR_TOP, Ids.DOOR_OPEN: Ids.DOOR_TOP_OPEN,
    Ids.DOOR_X: Ids.DOOR_X_TOP, Ids.DOOR_X_OPEN: Ids.DOOR_X_TOP_OPEN
}
static var TOGGLE := {
    Ids.DOOR_X: Ids.DOOR_X_OPEN, Ids.DOOR_X_OPEN: Ids.DOOR_X,
    Ids.DOOR_X_TOP: Ids.DOOR_X_TOP_OPEN, Ids.DOOR_X_TOP_OPEN: Ids.DOOR_X_TOP,
    Ids.DOOR: Ids.DOOR_OPEN, Ids.DOOR_OPEN: Ids.DOOR,
    Ids.DOOR_TOP: Ids.DOOR_TOP_OPEN, Ids.DOOR_TOP_OPEN: Ids.DOOR_TOP,
    Ids.GATE: Ids.GATE_OPEN, Ids.GATE_OPEN: Ids.GATE,
    Ids.TRAPDOOR: Ids.TRAPDOOR_OPEN, Ids.TRAPDOOR_OPEN: Ids.TRAPDOOR
}
const FOLIAGE := [Ids.LEAVES, Ids.LEAVES_PINE, Ids.CHERRY_LEAVES]
const PASSABLE := [Ids.FALLEN_NUT, Ids.DOOR_X_OPEN, Ids.DOOR_X_TOP_OPEN, Ids.DOOR_OPEN, Ids.DOOR_TOP_OPEN, Ids.GATE_OPEN, Ids.TRAPDOOR_OPEN, Ids.SIGN, Ids.LANTERN, Ids.POT]


const TOOL_NONE := 0
const TOOL_PICKAXE := 1
const TOOL_AXE := 2
const TOOL_SHOVEL := 3
const TOOL_SWORD := 4

const ACT_NONE := 0
const ACT_WORKBENCH := 1
const ACT_FURNACE := 2
const ACT_CHEST := 3

## Campos: n=nome, t/b/s=tile topo/base/lado, shape, hard=dureza (s), tool=ferramenta preferida,
## tier=nível mínimo da ferramenta, drop (-1 = o próprio bloco, 0 = nada, senão id do item), cnt=quantidade,
## emit=luz emitida, snd=material sonoro, tint=1 se recebe a cor do bioma, act=interação.
static var DEFS: Dictionary = _build_defs()
static var SHAPE: PackedByteArray = _make_table("shape", SHAPE_NONE)
static var EMIT: PackedByteArray = _make_table("emit", 0)
static var TINTED: PackedByteArray = _make_table("tint", 0)
static var OPAQUE: PackedByteArray = _make_opaque()
static var SOLID: PackedByteArray = _make_solid()
static var HARD_BLOCK: PackedByteArray = _make_hard_block()
static var SOFT_BLOCK: PackedByteArray = _make_soft_block()
static var TILES: PackedInt32Array = _make_tiles()


static func _d(n: String, t: int, b: int, s: int, hard: float, tool: int, tier: int, drop: int, snd: String, extra: Dictionary = {}) -> Dictionary:
    var d: Dictionary = {
        "n": n, "t": t, "b": b, "s": s, "shape": SHAPE_CUBE, "hard": hard, "tool": tool, "tier": tier,
        "drop": drop, "cnt": 1, "emit": 0, "snd": snd, "tint": 0, "act": ACT_NONE,
    }
    for k in extra:
        d[k] = extra[k]
    return d


static func _build_defs() -> Dictionary:
    var d: Dictionary = {}
    d[Ids.AIR] = _d("Ar", 0, 0, 0, 0.0, TOOL_NONE, 0, 0, "stone", {"shape": SHAPE_NONE})
    d[Ids.GRASS] = _d("Grama", Atlas.GRASS_TOP, Atlas.DIRT, Atlas.GRASS_SIDE, 0.6, TOOL_SHOVEL, 0, Ids.DIRT, "grass", {"tint": 1})
    d[Ids.DIRT] = _d("Terra", Atlas.DIRT, Atlas.DIRT, Atlas.DIRT, 0.5, TOOL_SHOVEL, 0, -1, "dirt")
    d[Ids.STONE] = _d("Pedra", Atlas.STONE, Atlas.STONE, Atlas.STONE, 1.5, TOOL_PICKAXE, 1, -1, "stone")
    d[Ids.SAND] = _d("Areia", Atlas.SAND, Atlas.SAND, Atlas.SAND, 0.5, TOOL_SHOVEL, 0, -1, "sand")
    d[Ids.GRAVEL] = _d("Cascalho", Atlas.GRAVEL, Atlas.GRAVEL, Atlas.GRAVEL, 0.6, TOOL_SHOVEL, 0, -1, "dirt")
    d[Ids.SNOW] = _d("Neve", Atlas.SNOW, Atlas.DIRT, Atlas.SNOW_SIDE, 0.3, TOOL_SHOVEL, 0, -1, "sand")
    d[Ids.SANDSTONE] = _d("Areia compactada", Atlas.SANDSTONE_TOP, Atlas.SANDSTONE_TOP, Atlas.SANDSTONE_SIDE, 0.8, TOOL_PICKAXE, 1, -1, "stone")
    d[Ids.COAL_ORE] = _d("Minério de carvão", Atlas.COAL_ORE, Atlas.COAL_ORE, Atlas.COAL_ORE, 3.0, TOOL_PICKAXE, 1, Ids.COAL, "stone")
    d[Ids.IRON_ORE] = _d("Minério de ferro", Atlas.IRON_ORE, Atlas.IRON_ORE, Atlas.IRON_ORE, 3.0, TOOL_PICKAXE, 2, -1, "stone")
    d[Ids.GOLD_ORE] = _d("Minério de ouro", Atlas.GOLD_ORE, Atlas.GOLD_ORE, Atlas.GOLD_ORE, 3.0, TOOL_PICKAXE, 3, -1, "stone")
    d[Ids.DIAMOND_ORE] = _d("Minério de diamante", Atlas.DIAMOND_ORE, Atlas.DIAMOND_ORE, Atlas.DIAMOND_ORE, 3.0, TOOL_PICKAXE, 3, Ids.DIAMOND, "stone")
    d[Ids.COPPER_ORE] = _d("Minério de cobre", Atlas.COPPER_ORE, Atlas.COPPER_ORE, Atlas.COPPER_ORE, 3.0, TOOL_PICKAXE, 2, -1, "stone")
    d[Ids.LOG_OAK] = _d("Tronco de carvalho", Atlas.OAK_LOG_TOP, Atlas.OAK_LOG_TOP, Atlas.OAK_LOG_SIDE, 2.0, TOOL_AXE, 0, -1, "wood")
    d[Ids.LOG_PINE] = _d("Tronco de pinheiro", Atlas.PINE_LOG_TOP, Atlas.PINE_LOG_TOP, Atlas.PINE_LOG_SIDE, 2.0, TOOL_AXE, 0, -1, "wood")
    d[Ids.PLANKS] = _d("Tábuas", Atlas.PLANKS, Atlas.PLANKS, Atlas.PLANKS, 2.0, TOOL_AXE, 0, -1, "wood")
    d[Ids.LEAVES] = _d("Folhas", Atlas.LEAVES, Atlas.LEAVES, Atlas.LEAVES, 0.2, TOOL_NONE, 0, 0, "grass", {"tint": 1})
    d[Ids.LEAVES_PINE] = _d("Folhas de pinheiro", Atlas.LEAVES_PINE, Atlas.LEAVES_PINE, Atlas.LEAVES_PINE, 0.2, TOOL_NONE, 0, 0, "grass", {"tint": 1})
    d[Ids.POLISHED_STONE] = _d("Pedra lisa", Atlas.POLISHED, Atlas.POLISHED, Atlas.POLISHED, 2.0, TOOL_PICKAXE, 1, -1, "stone")
    d[Ids.BRICKS] = _d("Bloco de tijolos", Atlas.BRICKS, Atlas.BRICKS, Atlas.BRICKS, 2.0, TOOL_PICKAXE, 1, -1, "stone")
    d[Ids.GLASS] = _d("Vidro", Atlas.GLASS, Atlas.GLASS, Atlas.GLASS, 0.3, TOOL_NONE, 0, 0, "glass", {"shape": SHAPE_GLASS})
    d[Ids.WOOD_BLOCK] = _d("Bloco de madeira", Atlas.WOOD_BLOCK, Atlas.WOOD_BLOCK, Atlas.WOOD_BLOCK, 2.0, TOOL_AXE, 0, -1, "wood")
    d[Ids.SAND_BLOCK] = _d("Bloco de areia", Atlas.SAND_BLOCK, Atlas.SAND_BLOCK, Atlas.SAND_BLOCK, 0.8, TOOL_PICKAXE, 0, -1, "stone")
    d[Ids.WATER] = _d("Água", Atlas.WATER, Atlas.WATER, Atlas.WATER, -1.0, TOOL_NONE, 0, 0, "grass", {"shape": SHAPE_LIQUID})
    d[Ids.TORCH] = _d("Tocha", Atlas.TORCH, Atlas.TORCH, Atlas.TORCH, 0.0, TOOL_NONE, 0, -1, "wood", {"shape": SHAPE_CROSS, "emit": 14})
    for id: int in [Ids.ENERGY_MODULE, Ids.ENERGY_LIT]:
        var powered := id == Ids.ENERGY_LIT
        var tile := Atlas.ENERGY_ON if powered else Atlas.ENERGY_OFF
        d[id] = _d("Módulo elétrico", tile, tile, tile, 1.6, TOOL_PICKAXE, 0, Ids.ENERGY_MODULE, "stone", {"emit": 13 if powered else 0})
    d[Ids.WORKBENCH] = _d("Bancada de trabalho", Atlas.BENCH_TOP, Atlas.PLANKS, Atlas.BENCH_SIDE, 2.5, TOOL_AXE, 0, -1, "wood", {"act": ACT_WORKBENCH})
    d[Ids.FURNACE] = _d("Fornalha", Atlas.FURNACE_TOP, Atlas.STONE, Atlas.FURNACE_SIDE, 3.5, TOOL_PICKAXE, 1, -1, "stone", {"act": ACT_FURNACE})
    d[Ids.CHEST] = _d("Baú", Atlas.CHEST_TOP, Atlas.CHEST_TOP, Atlas.CHEST_SIDE, 2.5, TOOL_AXE, 0, -1, "wood", {"act": ACT_CHEST})
    d[Ids.BEDROCK] = _d("Rocha-base", Atlas.BEDROCK, Atlas.BEDROCK, Atlas.BEDROCK, -1.0, TOOL_NONE, 0, 0, "stone")
    d[Ids.FLOWER_RED] = _d("Flor vermelha", Atlas.FLOWER_RED, Atlas.FLOWER_RED, Atlas.FLOWER_RED, 0.0, TOOL_NONE, 0, -1, "grass", {"shape": SHAPE_CROSS})
    d[Ids.FLOWER_YELLOW] = _d("Flor amarela", Atlas.FLOWER_YELLOW, Atlas.FLOWER_YELLOW, Atlas.FLOWER_YELLOW, 0.0, TOOL_NONE, 0, -1, "grass", {"shape": SHAPE_CROSS})
    d[Ids.TALL_GRASS] = _d("Grama alta", Atlas.TALL_GRASS, Atlas.TALL_GRASS, Atlas.TALL_GRASS, 0.0, TOOL_NONE, 0, 0, "grass", {"shape": SHAPE_CROSS, "tint": 1})
    d[Ids.LONG_GRASS] = _d("Mato alto", Atlas.LONG_GRASS, Atlas.LONG_GRASS, Atlas.LONG_GRASS, 0.0, TOOL_NONE, 0, 0, "grass", {"shape": SHAPE_CROSS, "tint": 1})
    d[Ids.LONG_GRASS_TOP] = _d("Mato alto", Atlas.LONG_GRASS_TOP, Atlas.LONG_GRASS_TOP, Atlas.LONG_GRASS_TOP, 0.0, TOOL_NONE, 0, 0, "grass", {"shape": SHAPE_CROSS, "tint": 1})
    d[Ids.DEAD_BUSH] = _d("Arbusto seco", Atlas.DEAD_BUSH, Atlas.DEAD_BUSH, Atlas.DEAD_BUSH, 0.0, TOOL_NONE, 0, Ids.STICK, "grass", {"shape": SHAPE_CROSS})
    d[Ids.BERRY_BUSH] = _d("Arbusto de frutas", Atlas.BERRY_BUSH, Atlas.BERRY_BUSH, Atlas.BERRY_BUSH, 0.1, TOOL_NONE, 0, Ids.BERRIES, "grass", {"shape": SHAPE_CROSS, "cnt": 2})
    d[Ids.DEBORITE_ORE] = _d("Minério de deborita", Atlas.DEBORITE_ORE, Atlas.DEBORITE_ORE, Atlas.DEBORITE_ORE, 3.6, TOOL_PICKAXE, 3, Ids.DEBORITE, "stone")
    d[Ids.PLATINUM_ORE] = _d("Minério de platina", Atlas.PLATINUM_ORE, Atlas.PLATINUM_ORE, Atlas.PLATINUM_ORE, 3.3, TOOL_PICKAXE, 3, -1, "stone")
    d[Ids.MYCELIUM] = _d("Micélio", Atlas.MYCELIUM, Atlas.DIRT, Atlas.MYCELIUM, 0.65, TOOL_SHOVEL, 0, -1, "dirt")
    d[Ids.MUSHROOM_RED] = _d("Cogumelo vermelho", Atlas.MUSHROOM_RED, Atlas.MUSHROOM_RED, Atlas.MUSHROOM_RED, 0.0, TOOL_NONE, 0, -1, "grass", {"shape": SHAPE_CROSS, "emit": 12})
    d[Ids.MUSHROOM_BROWN] = _d("Cogumelo castanho", Atlas.MUSHROOM_BROWN, Atlas.MUSHROOM_BROWN, Atlas.MUSHROOM_BROWN, 0.0, TOOL_NONE, 0, -1, "grass", {"shape": SHAPE_CROSS})
    d[Ids.MUSHROOM_STEM] = _d("Haste de fungo gigante", Atlas.MUSHROOM_STEM, Atlas.MUSHROOM_STEM, Atlas.MUSHROOM_STEM, 0.7, TOOL_AXE, 0, -1, "wood")
    d[Ids.MUSHROOM_CAP] = _d("Chapéu de fungo gigante", Atlas.MUSHROOM_CAP, Atlas.MUSHROOM_STEM, Atlas.MUSHROOM_CAP, 0.45, TOOL_AXE, 0, -1, "grass")
    d[Ids.CHERRY_LEAVES] = _d("Folhas de cerejeira",Atlas.CHERRY_LEAVES, Atlas.CHERRY_LEAVES, Atlas.CHERRY_LEAVES,0.2,TOOL_NONE,0,0,"grass")
    d[Ids.HIVE] = _d("Colmeia",228,228,227,0.8,TOOL_AXE,0,Ids.HIVE,"wood")
    d[Ids.NATURAL_HIVE] = _d("Ninho de abelhas",228,228,234,0.5,TOOL_AXE,0,Ids.NATURAL_HIVE,"wood")
    d[Ids.FULL_HIVE] = _d("Colmeia cheia",228,228,229,0.8,TOOL_AXE,0,Ids.HIVE,"wood")
    d[Ids.CEMENT] = _d("Cimento em pó",217,217,217,0.55,TOOL_SHOVEL,0,-1,"sand")
    d[Ids.CONCRETE] = _d("Concreto",218,218,218,2.0,TOOL_PICKAXE,1,-1,"stone")
    d[Ids.CHERRY_LOG] = _d("Tronco de cerejeira",Atlas.CHERRY_LOG, Atlas.CHERRY_LOG, Atlas.CHERRY_LOG,2.0,TOOL_AXE,0,-1,"wood")
    d[Ids.PLASTER] = _d("Reboco branco", 235, 235, 235, 1.2, TOOL_PICKAXE, 0, -1, "stone")
    d[Ids.BEIGE_PLASTER] = _d("Reboco bege", 236, 236, 236, 1.2, TOOL_PICKAXE, 0, -1, "stone")
    d[Ids.TIMBER] = _d("Viga de madeira", 237, 237, 237, 1.0, TOOL_AXE, 0, -1, "wood")
    d[Ids.COBBLE] = _d("Pedra rústica", 238, 238, 238, 1.2, TOOL_PICKAXE, 0, -1, "stone")
    d[Ids.ROOF_TILE] = _d("Telha de barro", 239, 239, 239, 1.2, TOOL_PICKAXE, 0, -1, "stone")
    d[Ids.THATCH] = _d("Cobertura de palha", 240, 240, 240, 0.25, TOOL_NONE, 0, -1, "grass")
    d[Ids.LANTERN] = _d("Lanterna", 241, 241, 241, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL, "emit": 14})
    d[Ids.BARREL] = _d("Barril", 242, 242, 242, 1.0, TOOL_AXE, 0, -1, "wood", {"act": ACT_CHEST})
    d[Ids.HAY] = _d("Fardo de feno", 243, 243, 243, 0.25, TOOL_NONE, 0, -1, "grass")
    d[Ids.WHEAT] = _d("Trigo", 244, 244, 244, 0.25, TOOL_NONE, 0, -1, "grass", {"shape": SHAPE_CROSS})
    d[Ids.FENCE] = _d("Cerca", 245, 245, 245, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.SHUTTER] = _d("Veneziana", 246, 246, 246, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.CABINET] = _d("Armário", Atlas.PLANKS, Atlas.PLANKS, 78, 1.4, TOOL_AXE, 0, -1, "wood", {"act": ACT_CHEST})
    d[Ids.BOOKCASE] = _d("Estante", Atlas.PLANKS, Atlas.PLANKS, 79, 1.2, TOOL_AXE, 0, -1, "wood", {"act": ACT_CHEST})
    d[Ids.CRATE] = _d("Caixote", 247, 247, 247, 1.0, TOOL_AXE, 0, -1, "wood", {"act": ACT_CHEST})
    d[Ids.TABLE] = _d("Mesa", 248, 248, 248, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL,"act":ACT_WORKBENCH})
    d[Ids.CHAIR] = _d("Cadeira", 249, 249, 249, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.FALLEN_NUT] = _d("Noz", 15, 15, 15, 0.05, TOOL_NONE, 0, 0, "grass", {"shape": SHAPE_DETAIL})
    for i in range(4):
        d[Ids.BED_END+i] = _d("Pé de cama",250,250,250,1.0,TOOL_AXE,0,Ids.BED,"wood",{"shape": SHAPE_DETAIL})
    d[Ids.BED] = _d("Cama", 250, 250, 250, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.SIGN] = _d("Placa de madeira", 251, 251, 251, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.POT] = _d("Vaso de barro", 252, 252, 252, 1.2, TOOL_PICKAXE, 0, -1, "stone", {"shape": SHAPE_DETAIL})
    d[Ids.DOOR] = _d("Porta de carvalho", 253, 253, 253, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.STAIRS] = _d("Escada de pedra", 254, 254, 254, 1.2, TOOL_PICKAXE, 0, -1, "stone", {"shape": SHAPE_DETAIL})
    d[Ids.SLAB] = _d("Laje de pedra", 255, 255, 255, 1.2, TOOL_PICKAXE, 0, -1, "stone", {"shape": SHAPE_DETAIL})
    d[Ids.GATE] = _d("Portão", 122, 122, 122, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.TRAPDOOR] = _d("Alçapão de carvalho", 123, 123, 123, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    d[Ids.BENCH] = _d("Banco", 124, 124, 124, 1.0, TOOL_AXE, 0, -1, "wood", {"shape": SHAPE_DETAIL})
    for state in [Ids.DOOR_X, Ids.DOOR_X_OPEN, Ids.DOOR_X_TOP, Ids.DOOR_X_TOP_OPEN]:
        d[state] = d[Ids.DOOR].duplicate()
        d[state]["drop"] = Ids.DOOR
    for state in [Ids.DOOR_OPEN, Ids.DOOR_TOP, Ids.DOOR_TOP_OPEN, Ids.GATE_OPEN, Ids.TRAPDOOR_OPEN]:
        var base: int = Ids.DOOR if state <= Ids.DOOR_TOP_OPEN else TOGGLE[state]
        d[state] = d[base].duplicate()
        d[state]["drop"] = base
    for id in range(Ids.FLOW_FIRST, Ids.FLOW_FALLING + 1):
        d[id] = d[Ids.WATER]
    for id in range(Ids.PETAL_FIRST, Ids.PETAL_LAST + 1):
        d[id] = _d("Pétala de cerejeira", 77, 77, 77, 0.08, TOOL_SHOVEL, 0, -1, "grass", {"shape": SHAPE_LAYER})
    for id in range(Ids.SNOW_LAYER_FIRST, Ids.SNOW_LAYER_LAST + 1):
        d[id] = _d("Camada de neve", Atlas.SNOW, Atlas.SNOW, Atlas.SNOW, 0.15, TOOL_SHOVEL, 0, 0, "sand", {"shape": SHAPE_LAYER})
    for i in range(10):
        var wool: String = ["vermelha","amarela","azul","branca","preta","laranja","verde","violeta","rosa","azul-clara"][i]
        d[Ids.COLOR_WOOL+i] = _d("Lã "+wool,256+i,256+i,256+i,.6,TOOL_NONE,0,-1,"grass")
        d[Ids.COLOR_GLASS+i] = _d("Vidro "+Ids.COLORS[i],266+i,266+i,266+i,.3,TOOL_NONE,0,-1,"glass",{"shape":SHAPE_GLASS})
        d[Ids.COLOR_STONE+i] = _d("Concreto "+Ids.COLORS[i],276+i,276+i,276+i,1.5,TOOL_PICKAXE,0,-1,"stone")
    d[Ids.BIRCH] = _d("Tronco de bétula",Atlas.OAK_LOG_TOP,Atlas.OAK_LOG_TOP,111,2,TOOL_AXE,0,-1,"wood")
    d[Ids.WALNUT] = _d("Tronco de nogueira",Atlas.OAK_LOG_TOP,Atlas.OAK_LOG_TOP,125,2,TOOL_AXE,0,-1,"wood")
    d[Ids.BLUE_FLOWER] = _d("Centáurea azul",126,126,126,0,TOOL_NONE,0,-1,"grass",{"shape":SHAPE_CROSS})
    d[Ids.WHITE_FLOWER] = _d("Margarida branca",127,127,127,0,TOOL_NONE,0,-1,"grass",{"shape":SHAPE_CROSS})
    for i in range(4):
        var wood: String = Ids.WOODS[i]
        d[Ids.BOARDS+i] = _d("Tábuas de "+wood,296+i,296+i,296+i,2,TOOL_AXE,0,-1,"wood")
        var start := Ids.PANELS + 10*i
        for offset in range(10):
            var hatch := offset >= 8
            var tile := (304 if hatch else 300)+i
            var panel := start+offset
            d[panel] = _d(("Alçapão de " if hatch else "Porta de ")+wood,tile,tile,tile,1,TOOL_AXE,0,start+(8 if hatch else 0),"wood",{"shape":SHAPE_DETAIL})
            TOGGLE[panel] = panel ^ 1
            if offset in [0,1,4,5]:
                DOOR_UPPER[panel] = panel+2
    var forms := ["Laje", "Escada", "Pilar", "Cerca", "Piso"]
    for i in range(Ids.BUILD_MATERIALS.size()):
        var source: Dictionary = d[Ids.BUILD_MATERIALS[i]]
        for form in range(forms.size()):
            var part: int = Ids.SLABS + form * 8 + i
            d[part] = _d(forms[form] + " de " + Ids.BUILD_NAMES[i], source.t, source.b, source.s, 1.2, source.tool, 0, -1, source.snd, {"shape":SHAPE_DETAIL})
    for stair in [Ids.STAIRS] + range(Ids.STEPS, Ids.PILLARS):
        for turn in range(1,4):
            var state := Ids.turn_stair(stair,turn)
            d[state] = d[stair].duplicate()
            d[state].drop = stair
    return d


static func _make_table(key: String, fill: int) -> PackedByteArray:
    var t := PackedByteArray()
    t.resize(256)
    t.fill(fill)
    for id in DEFS:
        var i: int = id
        var v: int = DEFS[i][key]
        t[i] = v
    return t


static func _make_opaque() -> PackedByteArray:
    var t := PackedByteArray()
    t.resize(256)
    for id in DEFS:
        var i: int = id
        var shape: int = DEFS[i]["shape"]
        t[i] = 1 if shape == SHAPE_CUBE else 0
    return t


static func _make_solid() -> PackedByteArray:
    var t := PackedByteArray()
    t.resize(256)
    for id in DEFS:
        var i: int = id
        var shape: int = DEFS[i]["shape"]
        t[i] = 1 if (shape == SHAPE_CUBE or shape == SHAPE_GLASS or (shape == SHAPE_DETAIL and Ids.panel_base(i) not in PASSABLE)) else 0
    return t


## Bloqueia a luz do céu de forma "dura" (cubos opacos, exceto folhas).
static func _make_hard_block() -> PackedByteArray:
    var t := PackedByteArray()
    t.resize(256)
    for id in DEFS:
        var i: int = id
        var shape: int = DEFS[i]["shape"]
        t[i] = 1 if (shape == SHAPE_CUBE and i not in FOLIAGE) else 0
    return t


## Atenua a luz do céu de forma "suave" (folhas e água).
static func _make_soft_block() -> PackedByteArray:
    var t := PackedByteArray()
    t.resize(256)
    for leaf in FOLIAGE:
        t[leaf] = 1
    t[Ids.WATER] = 1
    for id in range(Ids.FLOW_FIRST, Ids.FLOW_FALLING + 1):
        t[id] = 1
    return t


static func _make_tiles() -> PackedInt32Array:
    var t := PackedInt32Array()
    t.resize(256 * 3)
    for id in DEFS:
        var i: int = id
        var d: Dictionary = DEFS[i]
        t[i * 3] = d["t"]
        t[i * 3 + 1] = d["b"]
        t[i * 3 + 2] = d["s"]
    return t


static func is_valid(id: int) -> bool:
    return (id >= 0 and id < Ids.PANELS+40) or Ids.is_energy_module(id) or Ids.is_flowing_water(id) or Ids.is_layer(id)


static func block_name(id: int) -> String:
    return String(TranslationServer.translate(raw_block_name(id)))


static func raw_block_name(id: int) -> String:
    if not DEFS.has(id):
        return "?"
    return DEFS[id]["n"]


static func icon_tile(id: int) -> int:
    if not DEFS.has(id):
        return 0
    return DEFS[id]["s"]


## Tile de uma face: 0:+X 1:-X 2:+Y 3:-Y 4:+Z 5:-Z
static func tile_for_face(id: int, face: int) -> int:
    var d: Dictionary = DEFS[id]
    if face == 2:
        return d["t"]
    if face == 3:
        return d["b"]
    return d["s"]


static func shape_of(id: int) -> int:
    if id < 0 or id > 255:
        return SHAPE_NONE
    return SHAPE[id]


static func is_solid_block(id: int) -> bool:
    return id >= 0 and id < 256 and SOLID[id] == 1


static func is_replaceable(id: int) -> bool:
    return id == Ids.AIR or Ids.is_water(id) or Ids.is_layer(id) or Ids.is_grass_plant(id)


static func selection_box(id: int) -> AABB:
    id = Ids.panel_base(id)
    if Ids.is_slab(id):
        return AABB(Vector3.ZERO,Vector3(1,.5,1))
    if id >= Ids.FLOORS and id < Ids.TURNED:
        return AABB(Vector3.ZERO,Vector3(1,.125,1))
    if id >= Ids.PILLARS and id < Ids.RAILS:
        return AABB(Vector3(.05,0,.05),Vector3(.9,1,.9))
    if id >= Ids.BED_END and id <= Ids.LAST_STATE:
        return AABB(Vector3.ZERO,Vector3(1,.5,1))
    match id:
        Ids.FALLEN_NUT:
            return AABB(Vector3(.39,0,.39),Vector3(.22,.19,.22))
        Ids.SLAB, Ids.BENCH, Ids.BED:
            return AABB(Vector3.ZERO, Vector3(1, 0.5, 1))
        Ids.DOOR_X, Ids.DOOR_X_TOP:
            return AABB(Vector3(0.40625,0,0), Vector3(0.1875,1,1))
        Ids.DOOR_X_OPEN, Ids.DOOR_X_TOP_OPEN:
            return AABB(Vector3.ZERO, Vector3(1,1,0.15))
        Ids.TRAPDOOR:
            return AABB(Vector3.ZERO, Vector3(1, 0.1875, 1))
        Ids.DOOR_OPEN, Ids.DOOR_TOP_OPEN, Ids.GATE_OPEN, Ids.TRAPDOOR_OPEN:
            return AABB(Vector3.ZERO, Vector3(0.15, 1, 1))
        Ids.DOOR, Ids.DOOR_TOP, Ids.SHUTTER, Ids.GATE:
            return AABB(Vector3(0,0,0.40625), Vector3(1,1,0.1875))
        Ids.POT, Ids.LANTERN:
            return AABB(Vector3(0.25,0,0.25), Vector3(0.5,0.85,0.5))
    if Ids.is_petal(id):
        return AABB(Vector3.ZERO, Vector3(1,0.025,1))
    if Ids.is_layer(id):
        return AABB(Vector3.ZERO, Vector3(1.0, Ids.layer_height(id), 1.0))
    if Ids.is_grass_plant(id):
        var upper: bool = id == Ids.LONG_GRASS_TOP
        var single: bool = id == Ids.TALL_GRASS
        return AABB(Vector3(0.12, 0.0, 0.12), Vector3(0.76, 0.83 if single else (0.94 if upper else 1.0), 0.76))
    return AABB(Vector3.ZERO, Vector3.ONE)


static func is_breakable(id: int) -> bool:
    if not DEFS.has(id):
        return false
    var hard: float = DEFS[id]["hard"]
    return hard >= 0.0 and id != Ids.AIR


static func sound_of(id: int) -> String:
    if not DEFS.has(id):
        return "stone"
    return DEFS[id]["snd"]


static func interaction_of(id: int) -> int:
    if not DEFS.has(id):
        return ACT_NONE
    return DEFS[id]["act"]


## Tempo (s) para quebrar o bloco com a ferramenta dada. INF = inquebrável.
static func mine_time(id: int, tool_type: int, tool_tier: int, tool_speed: float) -> float:
    if not DEFS.has(id):
        return INF
    var d: Dictionary = DEFS[id]
    var hard: float = d["hard"]
    if hard < 0.0:
        return INF
    if hard == 0.0:
        return 0.0
    var need: int = d["tier"]
    var preferred: int = d["tool"]
    var good_tool: bool = preferred != TOOL_NONE and tool_type == preferred
    var can_harvest: bool = need == 0 or (good_tool and tool_tier >= need)
    var speed: float = maxf(tool_speed, 1.0) if good_tool else 1.0
    var factor: float = 1.5 if can_harvest else 5.0
    return hard * factor / speed


## Retorna [id_do_item, quantidade] ou [] se não houver drop.
static func drop_for(id: int, tool_type: int, tool_tier: int) -> Array:
    if id == Ids.FALLEN_NUT:
        return []
    if Ids.is_petal(id):
        return [Ids.PETAL, Ids.petal_count(id)]
    if not DEFS.has(id):
        return []
    var d: Dictionary = DEFS[id]
    var need: int = d["tier"]
    var preferred: int = d["tool"]
    if need > 0 and not (tool_type == preferred and tool_tier >= need):
        return []
    if id == Ids.LEAVES or id == Ids.LEAVES_PINE:
        var r: float = randf()
        if r < 0.05:
            return [Ids.APPLE, 1]
        if r < 0.12:
            return [Ids.STICK, 1]
        return []
    if id == Ids.TALL_GRASS:
        if randf() < 0.08:
            return [Ids.BERRIES, 1]
        return []
    var drop: int = d["drop"]
    if drop == 0:
        return []
    if drop == -1:
        drop = id
    var cnt: int = d["cnt"]
    return [drop, cnt]
