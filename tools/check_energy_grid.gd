extends SceneTree
## Prova determinística do núcleo de energia. Não carrega chunks ou cenas.
const Grid = preload("res://scripts/systems/energy_grid.gd")
const SOURCE := Vector3i(-2, 46, 0)
const WIRE := Vector3i(-1, 46, 0)
const BANK := Vector3i(0, 46, 0)
const LIGHT := Vector3i(1, 46, 0)
const ISOLATED := Vector3i(2, 47, 0)

var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    checks += 1
    failures += int(not ok)


func _kind(role: int, charge := 0) -> Dictionary:
    return {"role": role, "charge": charge}


func _group_for(groups: Array, cell: Vector3i) -> Array:
    for group: Array in groups:
        if cell in group:
            return group
    return []


func _initialize() -> void:
    _check(Grid.GENERATION == 3 and Grid.LAMP_DEMAND == 1 and Grid.BATTERY_CAPACITY == 12,
        "contrato: gerador 3, consumo 1, bateria 12")
    var nodes := {
        ISOLATED: _kind(Grid.LAMP),
        BANK: _kind(Grid.BATTERY),
        SOURCE: _kind(Grid.GENERATOR),
        LIGHT: _kind(Grid.LAMP),
        WIRE: _kind(Grid.WIRE),
    }
    var groups := Grid.components(nodes)
    var main := _group_for(groups, SOURCE)
    _check(groups.size() == 2 and main == [SOURCE, WIRE, BANK, LIGHT]
        and _group_for(groups, ISOLATED) == [ISOLATED],
        "faces unem x=-1 a x=0; vizinho diagonal fica em outro componente")
    var preview := Grid.preview_group(main, nodes)
    _check(bool(preview.lamps.get(LIGHT, false)) and int(preview.charge.get(BANK, 0)) == 0
        and bool(preview.needs_tick), "prévia acende com geração sem antecipar a carga")
    var tick := Grid.step_group(main, nodes)
    _check(int(tick.charge.get(BANK, -1)) == 2 and bool(tick.lamps.get(LIGHT, false)) and int(nodes[BANK].charge) == 0,
        "um tick usa 1 dos 3, guarda 2 e não modifica os dados de entrada")
    nodes[BANK].charge = int(tick.charge.get(BANK, 0))
    for step in range(2, 7):
        tick = Grid.step_group(main, nodes)
        nodes[BANK].charge = int(tick.charge.get(BANK, nodes[BANK].charge))
        _check(nodes[BANK].charge == step * 2 and bool(tick.lamps.get(LIGHT, false)),
            "tick %d acumula %d com lâmpada acesa" % [step, step * 2])
    tick = Grid.step_group(main, nodes)
    _check(int(tick.charge.get(BANK, nodes[BANK].charge)) == 12 and not bool(tick.needs_tick),
        "bateria cheia não estoura capacidade nem exige despertar periódico")
    var other := Grid.step_group(_group_for(groups, ISOLATED), nodes)
    _check(not bool(other.lamps.get(ISOLATED, true)) and not bool(other.needs_tick),
        "lâmpada isolada não toma energia do circuito próximo nem arma timer")
    nodes.erase(WIRE)
    groups = Grid.components(nodes)
    var powered := _group_for(groups, BANK)
    _check(groups.size() == 3 and powered == [BANK, LIGHT] and _group_for(groups, SOURCE) == [SOURCE],
        "remoção do fio separa fonte da bateria e lâmpada")
    var after_cut := Grid.preview_group(powered, nodes)
    _check(not bool(after_cut.lamps.get(LIGHT, true)) and int(after_cut.charge.get(BANK, 12)) == 12
        and bool(after_cut.needs_tick), "corte não consome bateria fora do tick")
    var drained := true
    for remaining in range(11, -1, -1):
        tick = Grid.step_group(powered, nodes)
        nodes[BANK].charge = int(tick.charge.get(BANK, nodes[BANK].charge))
        drained = drained and nodes[BANK].charge == remaining and bool(tick.lamps.get(LIGHT, false))
    _check(drained and bool(tick.needs_tick), "12 ticks pagos após corte drenam a bateria sem sumir o último segundo")
    tick = Grid.step_group(powered, nodes)
    _check(not bool(tick.lamps.get(LIGHT, true)) and not bool(tick.needs_tick),
        "tick seguinte apaga a lâmpada e desarma o despertar")
    _test_competition()
    print("Núcleo de energia: %d verificações, %d falhas" % [checks, failures])
    quit(int(failures > 0))


func _test_competition() -> void:
    var center := Vector3i(10, 46, 0)
    var candidates: Array[Vector3i] = [center + Vector3i.RIGHT, center + Vector3i.LEFT,
        center + Vector3i.FORWARD, center + Vector3i.BACK]
    var nodes := {center: _kind(Grid.GENERATOR)}
    for each: Vector3i in candidates:
        nodes[each] = _kind(Grid.LAMP)
    var component := _group_for(Grid.components(nodes), center)
    var result := Grid.step_group(component, nodes)
    var on := 0
    for cell: Vector3i in candidates:
        on += int(result.lamps.get(cell, false))
    _check(on == 3 and not bool(result.needs_tick),
        "uma fonte só sustenta 3 de 4 lâmpadas sem bateria nem despertar")
    var reordered := {candidates[3]: nodes[candidates[3]], candidates[2]: nodes[candidates[2]],
        candidates[1]: nodes[candidates[1]], candidates[0]: nodes[candidates[0]], center: nodes[center]}
    var result_again := Grid.step_group(_group_for(Grid.components(reordered), center), reordered)
    _check(result_again.lamps == result.lamps, "ordem de inserção não muda prioridade das lâmpadas")
