extends RefCounted
## Lista fechada de lotes industriais. Não toca inventário, energia ou mundo.
## A bancada e a prensa repetem proporções do crafting manual; só o
## triturador cria rotas novas, sempre de um bloco para um bloco.

const Ids = preload("res://scripts/core/ids.gd")

const BENCH := "bench"
const PRESS := "press"
const CRUSHER := "crusher"

const _BENCH: Array[Dictionary] = [
    {"name": "Tábuas comuns · carvalho", "need": {Ids.LOG_OAK: 1}, "out": Ids.PLANKS, "count": 4, "cost": 1},
    {"name": "Tábuas comuns · pinheiro", "need": {Ids.LOG_PINE: 1}, "out": Ids.PLANKS, "count": 4, "cost": 1},
    {"name": "Tábuas comuns · cerejeira", "need": {Ids.CHERRY_LOG: 1}, "out": Ids.PLANKS, "count": 4, "cost": 1},
    {"name": "Tábuas de bétula", "need": {Ids.BIRCH: 1}, "out": Ids.BOARDS + 2, "count": 4, "cost": 1},
    {"name": "Tábuas de nogueira", "need": {Ids.WALNUT: 1}, "out": Ids.BOARDS + 3, "count": 4, "cost": 1},
    {"name": "Gravetos", "need": {Ids.PLANKS: 2}, "out": Ids.STICK, "count": 4, "cost": 2},
    {"name": "Linha", "need": {Ids.WOOL: 1}, "out": Ids.THREAD, "count": 4, "cost": 2},
    {"name": "Bloco de tijolos", "need": {Ids.BRICK: 4}, "out": Ids.BRICKS, "count": 1, "cost": 3},
]

const _PRESS: Array[Dictionary] = [
    {"name": "Blocos de areia", "need": {Ids.SAND: 4}, "out": Ids.SAND_BLOCK, "count": 4, "cost": 3},
    {"name": "Pedra lisa", "need": {Ids.STONE: 4}, "out": Ids.POLISHED_STONE, "count": 4, "cost": 3},
    {"name": "Blocos de madeira", "need": {Ids.PLANKS: 4}, "out": Ids.WOOD_BLOCK, "count": 4, "cost": 3},
    {"name": "Fardo de feno", "need": {Ids.WHEAT: 9}, "out": Ids.HAY, "count": 1, "cost": 4},
]

const _CRUSHER: Array[Dictionary] = [
    {"name": "Cascalho de pedregulho", "need": {Ids.COBBLE: 1}, "out": Ids.GRAVEL, "count": 1, "cost": 2},
    {"name": "Areia de cascalho", "need": {Ids.GRAVEL: 1}, "out": Ids.SAND, "count": 1, "cost": 2},
]


## Cópia profunda para que catálogo/UI não possam alterar o lote real.
static func recipes(kind: String) -> Array[Dictionary]:
    var source: Array[Dictionary]
    match kind:
        BENCH, "auto_bench":
            source = _BENCH
        PRESS:
            source = _PRESS
        CRUSHER:
            source = _CRUSHER
        _:
            return []
    return source.duplicate(true)
