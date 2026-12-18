extends RefCounted
## A rede só conhece os dispositivos ativos fornecidos pelo controlador.
## Monte a topologia em eventos; cada passo liquida um segundo de energia.

const WIRE := 0
const GENERATOR := 1  # Eólico; o padrão fixo só vale sem output explícito.
const BATTERY := 2
const LAMP := 3
const HYDRO := 4
const GENERATION := 3
const MAX_WIND_OUTPUT := 5
const MAX_HYDRO_OUTPUT := 4
const LAMP_DEMAND := 1
const BATTERY_CAPACITY := 12

const _FACES := [
    Vector3i.LEFT, Vector3i.RIGHT, Vector3i.DOWN, Vector3i.UP,
    Vector3i.FORWARD, Vector3i.BACK,
]


## Grupos únicos ligados pelas seis faces, em ordem lexicográfica x/y/z.
## Chame apenas quando mudar a topologia (inclusive ativação de chunks).
static func components(nodes: Dictionary) -> Array:
    var unseen: Dictionary[Vector3i, bool] = {}
    var origins: Array[Vector3i] = []
    for cell: Variant in nodes:
        if typeof(cell) == TYPE_VECTOR3I and _role(nodes[cell]) >= WIRE:
            unseen[cell] = true
            origins.append(cell)
    origins.sort_custom(_cell_before)
    var groups := []
    for origin in origins:
        if not unseen.erase(origin):
            continue
        var group: Array[Vector3i] = [origin]
        var cursor := 0
        while cursor < group.size():
            var current := group[cursor]
            cursor += 1
            for face: Vector3i in _FACES:
                var neighbor := current + face
                if unseen.erase(neighbor):
                    group.append(neighbor)
        group.sort_custom(_cell_before)
        groups.append(group)
    return groups


## Mostra a geração atual sem carregar nem gastar bateria. Um circuito só
## com bateria acende no primeiro passo pago, não ao remontar a topologia.
static func preview_group(group: Array, nodes: Dictionary) -> Dictionary:
    return _evaluate(group, nodes, false)


## Use o grupo ordenado de components(). Não modifica nodes.
## Retorna a carga de todas as baterias e estado de todas as lâmpadas do grupo.
static func step_group(group: Array, nodes: Dictionary) -> Dictionary:
    return _evaluate(group, nodes, true)


static func _evaluate(group: Array, nodes: Dictionary, advance: bool) -> Dictionary:
    var generation := 0
    var batteries: Array[Vector3i] = []
    var fixtures: Array[Vector3i] = []
    var charge: Dictionary[Vector3i, int] = {}
    var lamps: Dictionary[Vector3i, bool] = {}
    var stored := 0
    for cell: Vector3i in group:
        var node: Variant = nodes.get(cell)
        var role := _role(node)
        match role:
            GENERATOR, HYDRO:
                generation += _output(node, role)
            BATTERY:
                var old := _charge(node.get("charge", 0))
                charge[cell] = old
                stored += old
                batteries.append(cell)
            LAMP:
                fixtures.append(cell)

    var demand := fixtures.size() * LAMP_DEMAND
    var supplied := mini(generation, demand)
    var needs_tick := false
    if generation < demand:
        # Mesmo que o último passo esvazie a bateria, ainda precisamos do
        # próximo passo para apagar as lâmpadas que acabaram de ser pagas.
        needs_tick = stored > 0
        if advance and stored > 0:
            var shortage := demand - supplied
            for cell in batteries:
                var used := mini(charge[cell], shortage)
                charge[cell] -= used
                shortage -= used
                supplied += used
                if shortage == 0:
                    break
    elif generation > demand:
        var surplus := generation - demand
        if advance and stored < batteries.size() * BATTERY_CAPACITY:
            for cell in batteries:
                var saved := mini(BATTERY_CAPACITY - charge[cell], surplus)
                charge[cell] += saved
                surplus -= saved
                stored += saved
                if surplus == 0:
                    break
        needs_tick = stored < batteries.size() * BATTERY_CAPACITY

    @warning_ignore("integer_division")
    var powered := supplied / LAMP_DEMAND
    for i in range(fixtures.size()):
        lamps[fixtures[i]] = i < powered
    return {"charge": charge, "lamps": lamps, "needs_tick": needs_tick}


static func _role(node: Variant) -> int:
    if typeof(node) != TYPE_DICTIONARY:
        return -1
    var role: Variant = node.get("role")
    if typeof(role) != TYPE_INT or role < WIRE or role > HYDRO:
        return -1
    return role


static func _output(node: Dictionary, role: int) -> int:
    var wind := role == GENERATOR
    var value: Variant = node.get("output", GENERATION if wind else 0)
    if typeof(value) != TYPE_INT:
        return 0
    return clampi(value, 0, MAX_WIND_OUTPUT if wind else MAX_HYDRO_OUTPUT)


static func _charge(value: Variant) -> int:
    return clampi(value, 0, BATTERY_CAPACITY) if typeof(value) == TYPE_INT else 0


static func _cell_before(a: Vector3i, b: Vector3i) -> bool:
    if a.x != b.x:
        return a.x < b.x
    if a.y != b.y:
        return a.y < b.y
    return a.z < b.z
