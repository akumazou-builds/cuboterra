extends SceneTree
## Testa regras de estoque industrial sem cena, energia, arquivos ou simulação.
const Ids = preload("res://scripts/core/ids.gd")
const Stock = preload("res://scripts/systems/industrial_stock.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

const IDS := [Ids.STONE, Ids.DIRT, Ids.SAND, Ids.PLANKS, Ids.COAL, Ids.IRON_INGOT]
const RECIPE := {"need": {Ids.SAND: 2, Ids.COAL: 1}, "out": Ids.GLASS, "count": 2, "cost": 2, "name": "Vidro"}

var total := 0
var failed := 0


func _ok(pass_value: bool, label: String) -> void:
    total += 1
    if not pass_value:
        failed += 1
        printerr("FAIL ", label)


func _slots() -> void:
    var bin := {}
    _ok(Stock.first(bin) == Ids.AIR and not Stock.take(bin, Ids.STONE), "vazio não entrega nem concede item")
    for id: int in IDS.slice(0, 4):
        _ok(Stock.put(bin, id, 16), "armazena 16 do tipo %d" % id)
    var before := bin.duplicate()
    _ok(not Stock.can_put(bin, Ids.STONE) and not Stock.put(bin, Ids.STONE), "17º item do mesmo tipo recusado")
    _ok(not Stock.can_put(bin, Ids.COAL) and not Stock.put(bin, Ids.COAL), "5º tipo recusado")
    _ok(not Stock.take(bin, Ids.STONE, 17) and not Stock.take(bin, Ids.STONE, -1), "não retira além do estoque ou contagem negativa")
    _ok(not Stock.put(bin, Ids.STONE, 0) and not Stock.put(bin, Ids.STONE, -1), "não adiciona zero/negativo")
    _ok(bin == before, "falhas não alteram o buffer")
    _ok(Stock.take(bin, Ids.STONE, 16) and not bin.has(Ids.STONE) and Stock.put(bin, Ids.COAL),
        "remover a última unidade libera slot para outro tipo")
    _ok(Stock.take(bin, Ids.SAND, 2) and Stock.put(bin, Ids.SAND, 2) and bin[Ids.SAND] == 16,
        "acrescentar a tipo existente funciona mesmo com quatro tipos")
    var bad: Dictionary[String, int] = {}
    _ok(not Stock.put(bad, Ids.SAND), "dicionário tipado para chave String não é sobrescrito")
    var read_only := {Ids.SAND: 1}
    read_only.make_read_only()
    _ok(not Stock.put(read_only, Ids.GLASS) and not Stock.take(read_only, Ids.SAND), "buffer somente leitura não é mutado")


func _eligibility() -> void:
    for id: int in [Ids.AIR, -1, 999999, Ids.ENERGY_LIT, Ids.PICK_WOOD, Ids.BOW, Ids.SHIELD,
        Ids.ARMOR_FIRST, Ids.PAINTING, Ids.PHILOSOPHER_STONE, Ids.PROTECTION_RUNE, Ids.ENCHANT_PROTECTION_BOOK]:
        var empty := {}
        _ok(not Stock.accepts(id) and not Stock.put(empty, id) and empty.is_empty(), "estoque recusa ID %d" % id)
    for id: int in [Ids.STONE, Ids.COAL, Ids.IRON_INGOT, Ids.PLANKS, Ids.GLASS, Ids.POTION_HEAL]:
        _ok(Stock.accepts(id) and Stock.accepts_stack(Stack.new(id)), "aceita item simples %d" % id)
    _ok(not Stock.accepts_stack(Stack.new(Ids.STONE, 1, 3))
        and not Stock.accepts_stack(Stack.new(Ids.STONE, 1, 0, 1))
        and not Stock.accepts_stack(Stack.new(Ids.STONE, 0))
        and not Stock.accepts_stack(null), "fronteira rejeita metadados ou pilha inexistente")
    var painted := Stack.new(Ids.STONE)
    painted.art = "nem sequer uma arte válida deve virar só um contador"
    _ok(not Stock.accepts_stack(painted), "arte jamais é descartada para virar pilha simples")


func _transaction() -> void:
    var input := {Ids.SAND: 2, Ids.COAL: 1, Ids.STONE: 3}
    var output := {Ids.GLASS: 15}
    var snapshot := input.duplicate()
    _ok(not Stock.can_make(input, output, RECIPE) and not Stock.make(input, output, RECIPE)
        and input == snapshot and output == {Ids.GLASS: 15}, "lote inteiro não cabe: preserva insumos e saída")
    var saturated := {Ids.STONE: 1, Ids.COAL: 1, Ids.SAND: 1, Ids.PLANKS: 1}
    var old_saturated := saturated.duplicate()
    _ok(not Stock.make(input, saturated, RECIPE) and input == snapshot and saturated == old_saturated,
        "quatro tipos sem vidro bloqueiam a produção sem perda")
    _ok(Stock.take(output, Ids.GLASS, 1) and Stock.can_make(input, output, RECIPE)
        and input == snapshot and output == {Ids.GLASS: 14}, "pré-validação não modifica estoque")
    _ok(Stock.make(input, output, RECIPE) and input == {Ids.STONE: 3} and output == {Ids.GLASS: 16},
        "consome lote completo e deposita exatamente 2, sem zero residual")
    var short := {Ids.SAND: 2}
    _ok(not Stock.make(short, {}, RECIPE) and short == {Ids.SAND: 2}, "falta de carvão não remove areia")
    for recipe: Dictionary in [
        {"need": {}, "out": Ids.GLASS, "count": 1},
        {"need": {Ids.SAND: 0}, "out": Ids.GLASS, "count": 1},
        {"need": {Ids.SAND: -1}, "out": Ids.GLASS, "count": 1},
        {"need": {str(Ids.SAND): 1}, "out": Ids.GLASS, "count": 1},
        {"need": {Ids.SAND: 1.5}, "out": Ids.GLASS, "count": 1},
        {"need": {Ids.SAND: 1}, "out": Ids.ARMOR_FIRST, "count": 1},
        {"need": {Ids.SAND: 1}, "out": Ids.GLASS, "count": 0},
        {"need": {Ids.SAND: 1}, "out": Ids.GLASS, "count": 17},
    ]:
        var empty := {}
        _ok(not Stock.make(short, empty, recipe) and short == {Ids.SAND: 2} and empty.is_empty(),
            "receita inválida não altera estoques: %s" % str(recipe))
    var aliased := {Ids.SAND: 2, Ids.COAL: 1}
    _ok(not Stock.make(aliased, aliased, RECIPE) and aliased == {Ids.SAND: 2, Ids.COAL: 1}, "entrada/saída idênticas não duplicam")
    var one_more := {}
    var need_same := {"need": aliased, "out": Ids.GLASS, "count": 2}
    _ok(Stock.make(aliased, one_more, need_same) and aliased.is_empty() and one_more == {Ids.GLASS: 2}, "referência de need à entrada não interrompe lote")
    snapshot.make_read_only()
    _ok(not Stock.make(snapshot, {}, RECIPE) and not Stock.make({Ids.SAND: 2, Ids.COAL: 1}, snapshot, RECIPE), "lote não escreve em buffer imutável")


func _restored() -> void:
    for invalid: Variant in [null, [], "inconsistente", 0]:
        _ok(Stock.sanitize(invalid).is_empty(), "objeto não mapa é descartado")
    var raw := {}
    for i in range(IDS.size() - 1, -1, -1):
        raw[str(IDS[i])] = 40.0 if i == 2 else 5.0
    raw[Ids.STONE] = 7
    raw["003"] = 12
    raw[true] = 3
    raw[123456] = 3
    raw[str(Ids.ARMOR_FIRST)] = 1
    raw[str(Ids.COBBLE)] = 1.5
    raw[str(Ids.GRASS)] = -3.0
    raw[str(Ids.LOG_OAK)] = {"art": "picture", "count": 2}
    raw[str(Ids.LOG_PINE)] = INF
    var fixed := Stock.sanitize(raw)
    _ok(fixed == {Ids.STONE: 7, Ids.DIRT: 5, Ids.SAND: 16, Ids.PLANKS: 5}, "mantém quatro, normaliza JSON, limita itens, não soma ID duplicado")
    _ok(Stock.sanitize(JSON.parse_string(JSON.stringify(fixed))) == fixed, "ida e volta JSON mantém estoques e IDs inteiros")
    _ok(Stock.first(fixed) == Ids.DIRT and Stock.first({Ids.COAL: 4, Ids.DIRT: 1, Ids.STONE: 1}) == Ids.DIRT,
        "dispensador escolhe menor ID sem depender da ordem")
    _ok(not Stock.put(raw, Ids.SAND) and not Stock.take(raw, Ids.STONE), "estoque estruturalmente inválido deve passar por sanitize")


func _transfers() -> void:
    var src := {Ids.COAL: 2, Ids.STONE: 1, Ids.SAND: 1}
    var dst := {Ids.STONE: 16, Ids.DIRT: 1, Ids.SAND: 15, Ids.PLANKS: 1}
    _ok(Stock.move_one(src, dst) and src == {Ids.COAL: 2, Ids.STONE: 1} and dst[Ids.SAND] == 16,
        "move somente 1 do menor ID elegível, mesmo quando o primeiro está cheio")
    var prior := dst.duplicate()
    _ok(not Stock.move_one(src, dst) and dst == prior and src == {Ids.COAL: 2, Ids.STONE: 1},
        "destino cheio não consome nem duplica")
    _ok(not Stock.move_one(src, src) and src == {Ids.COAL: 2, Ids.STONE: 1}, "transferir para si não transfere")
    var random := RandomNumberGenerator.new()
    random.seed = 180726
    for i in range(256):
        var a := {}
        var b := {}
        for id: int in IDS:
            if random.randf() > 0.45:
                Stock.put(a, id, random.randi_range(1, 16))
            if random.randf() > 0.45:
                Stock.put(b, id, random.randi_range(1, 16))
        var before_a := a.duplicate()
        var before_b := b.duplicate()
        var expected := Ids.AIR
        for id: int in a:
            if (id in b or b.size() < 4) and b.get(id, 0) < 16 and (expected == Ids.AIR or id < expected):
                expected = id
        var moved := Stock.move_one(a, b)
        var balanced := true
        for id: int in IDS:
            var delta := int(id == expected)
            balanced = balanced and a.get(id, 0) == before_a.get(id, 0) - delta and b.get(id, 0) == before_b.get(id, 0) + delta
        _ok(moved == (expected != Ids.AIR) and balanced and a.size() <= 4 and b.size() <= 4,
            "transferência determinística preserva quantidade por ID, caso %d" % i)


func _initialize() -> void:
    _slots()
    _eligibility()
    _transaction()
    _restored()
    _transfers()
    print("Estoque industrial: %d/%d verificações passaram" % [total - failed, total])
    quit(int(failed != 0))
