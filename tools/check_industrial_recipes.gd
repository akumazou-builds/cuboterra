extends SceneTree
## Contrato puro de lotes, fidelidade ao crafting, energia e ausência de ciclos de matéria.

const Ids = preload("res://scripts/core/ids.gd")
const Industrial = preload("res://scripts/systems/industrial_recipes.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

var passes := 0
var fails := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    if ok:
        passes += 1
        print("PASS ", label)
    else:
        fails += 1
        printerr("FAIL ", label)


func manual_match(batch: Dictionary) -> bool:
    for rule: Dictionary in Craft.RECIPES:
        if rule.id != batch.out or rule.n != batch.count or rule.need != batch.need:
            continue
        var rows: Array = rule.pattern if rule.has("pattern") else [rule.unordered]
        var grid: Array = []
        grid.resize(9)
        for y in range(rows.size()):
            for x in range(rows[y].size()):
                var id: int = rows[y][x]
                if id > 0:
                    grid[y * 3 + x] = Stack.new(id, 1)
        var crafted: Dictionary = Craft.match_grid(grid, 3)
        if not crafted.is_empty() and crafted.id == batch.out and crafted.n == batch.count:
            return true
    return false


## Modelo de conferência (separado da produção): nada muda se faltar insumo ou energia.
func witness(batch: Dictionary, stock: Dictionary, power: int) -> Dictionary:
    if power < int(batch.cost):
        return {}
    for id: int in batch.need:
        if int(stock.get(id, 0)) < int(batch.need[id]):
            return {}
    var remaining := stock.duplicate()
    for id: int in batch.need:
        remaining[id] = int(remaining[id]) - int(batch.need[id])
    remaining[batch.out] = int(remaining.get(batch.out, 0)) + int(batch.count)
    return remaining


func acyclic(edges: Dictionary, key: int, active: Dictionary, done: Dictionary) -> bool:
    if active.has(key):
        return false
    if done.has(key):
        return true
    active[key] = true
    for output: int in edges.get(key, []):
        if not acyclic(edges, output, active, done):
            return false
    active.erase(key)
    done[key] = true
    return true


func run() -> void:
    var benches := Industrial.recipes(Industrial.BENCH)
    var presses := Industrial.recipes(Industrial.PRESS)
    var crushers := Industrial.recipes(Industrial.CRUSHER)
    check(benches.size() == 8 and presses.size() == 4 and crushers.size() == 2, "14 lotes distribuídos em três máquinas")
    check(Industrial.recipes("auto_bench") == benches and Industrial.recipes("fornalha").is_empty(), "apelido da bancada e rejeição de máquina desconhecida")

    var copy := Industrial.recipes(Industrial.BENCH)
    copy[0].need[Ids.LOG_OAK] = 0
    copy[0].cost = 0
    copy.clear()
    check(Industrial.recipes(Industrial.BENCH) == benches and benches[0].need[Ids.LOG_OAK] == 1, "cópia profunda impede que menu ou máquina alterem a receita-base")

    var edges := {}
    var outputs := {}
    var allowed_compression: Dictionary = {Ids.SAND_BLOCK: true, Ids.POLISHED_STONE: true, Ids.WOOD_BLOCK: true, Ids.HAY: true}
    for key: String in [Industrial.BENCH, Industrial.PRESS, Industrial.CRUSHER]:
        for batch: Dictionary in Industrial.recipes(key):
            var valid: bool = batch.size() == 5 and batch.name is String and not batch.name.strip_edges().is_empty()
            valid = valid and batch.out is int and batch.count is int and batch.cost is int and batch.need is Dictionary
            valid = valid and Items.is_valid(batch.out) and batch.count > 0 and batch.count <= Items.max_stack(batch.out)
            valid = valid and batch.cost >= 1 and batch.cost <= 6 and not batch.need.is_empty() and not batch.need.has(batch.out)
            var total := 0
            for id: int in batch.need:
                var quantity: Variant = batch.need[id]
                valid = valid and quantity is int and quantity > 0 and Items.is_valid(id) and quantity <= Items.max_stack(id)
                var neighbours: Array = edges.get_or_add(id, [])
                neighbours.append(batch.out)
                total += int(quantity)
            check(valid, "%s tem quantidades inteiras, energia 1–6 e IDs registrados" % batch.name)
            check(not outputs.has(batch.out) or outputs[batch.out] == key, "%s não é duplicado entre máquinas" % batch.name)
            outputs[batch.out] = key
            if key != Industrial.CRUSHER:
                check(manual_match(batch), "%s respeita proporção e resultado do crafting executado" % batch.name)
            if key == Industrial.PRESS:
                check(allowed_compression.has(batch.out) and batch.count <= total, "%s prensa sem minério nem aumento de quantidade" % batch.name)
            if key == Industrial.CRUSHER:
                check(batch.need.size() == 1 and total == 1 and batch.count == 1, "%s transforma 1:1" % batch.name)
            var stock: Dictionary = batch.need.duplicate()
            var expected := {batch.out: batch.count}
            for id: int in batch.need:
                expected[id] = 0
            check(witness(batch, stock, batch.cost) == expected and stock == batch.need, "%s cabe com exatamente a energia e os insumos previstos" % batch.name)
            var missing: Dictionary = stock.duplicate()
            var ingredient: int = missing.keys()[0]
            missing[ingredient] -= 1
            check(witness(batch, missing, batch.cost).is_empty() and witness(batch, stock, batch.cost - 1).is_empty(), "%s recusa se faltar um insumo ou energia" % batch.name)

    check(crushers[0].need == {Ids.COBBLE: 1} and crushers[0].out == Ids.GRAVEL
        and crushers[1].need == {Ids.GRAVEL: 1} and crushers[1].out == Ids.SAND, "cadeia é pedregulho → cascalho → areia, sem retorno")
    var done := {}
    var valid_graph := true
    for ingredient: int in edges:
        valid_graph = valid_graph and acyclic(edges, ingredient, {}, done)
    check(valid_graph, "nenhum ciclo de conversão no catálogo industrial autorizado")
    print("Receitas industriais: ", passes, " verificações, ", fails, " falhas")
    quit(1 if fails else 0)
