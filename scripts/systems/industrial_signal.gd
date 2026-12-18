extends RefCounted
## Regras locais de sinal. Sem timers, varreduras ou efeitos de mundo.
## Os relógios chamam step quando o pulso está pronto; a entrada é lida novamente.

const _DIRECTIONS: Array[Vector3i] = [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT]
const _KINDS := ["switch", "plate", "button", "repeater", "inverter"]
const _STEP_KINDS := ["repeater", "inverter"]


const _RADIAL := ["switch", "plate", "button"]
const _INPUT_PORTS := ["repeater", "inverter", "piston", "sticky", "dispenser", "hoist"]


## Guarda a convenção das entradas direcionadas; orientação de fontes é só visual.
static func _emits_toward(source: Dictionary, offset: Vector3i) -> bool:
    return not source.is_empty() and (source.kind in _RADIAL or offset == direction(source.dir))


static func _port_touches(rows: Dictionary, from: Vector3i, to: Vector3i) -> bool:
    if not _cable_row(rows, to).is_empty():
        return true
    var source := _signal_row(rows, to)
    if _emits_toward(source, from - to):
        return true
    var row: Variant = rows.get(to)
    if row is Dictionary and row.get("kind") in _INPUT_PORTS and row.get("dir") is int:
        var facing := direction(row.dir)
        return facing != Vector3i.ZERO and from == to - facing
    return false


static func _can_climb(lower: Vector3i, upper: Vector3i, solid: Callable) -> bool:
    if not solid.is_valid():
        return false
    var step_block := upper + Vector3i.DOWN
    # A altura vem do piso real e não apenas de um vizinho diagonal.
    return not solid.call(lower + Vector3i.UP) and solid.call(step_block)


## Posições absolutas para simulação e desenho; ramos direcionais só aparecem
## do lado correto de repetidores, inversores e máquinas.
static func cable_links(rows: Dictionary, cell: Vector3i, solid: Callable = Callable()) -> Array[Vector3i]:
    var linked: Array[Vector3i] = []
    if _cable_row(rows, cell).is_empty():
        return linked
    for offset in _DIRECTIONS:
        var same := cell + offset
        if _port_touches(rows, cell, same):
            linked.append(same)
            continue
        if rows.has(same):
            continue
        var upper := same + Vector3i.UP
        var lower := same + Vector3i.DOWN
        if not _cable_row(rows, upper).is_empty() and _can_climb(cell, upper, solid):
            linked.append(upper)
        elif not _cable_row(rows, lower).is_empty() and _can_climb(lower, cell, solid):
            linked.append(lower)
    # Preserva colunas de cabo de mundos que já faziam essa conexão.
    for vertical: Vector3i in [Vector3i.UP, Vector3i.DOWN]:
        if not _cable_row(rows, cell + vertical).is_empty():
            linked.append(cell + vertical)
    return linked


## 0 = sem contato, 1 = sinal baixo e 2 = alto.
static func connection_input(rows: Dictionary, cell: Vector3i, facing: Vector3i) -> int:
    if facing == Vector3i.ZERO:
        return 0
    var behind := cell - facing
    var cable := _cable_row(rows, behind)
    if not cable.is_empty():
        return 2 if cable.level else 1
    var source := _signal_row(rows, behind)
    if _emits_toward(source, facing):
        return 2 if source.level else 1
    return 0


static func direction(i: int) -> Vector3i:
    if i < 0 or i >= _DIRECTIONS.size():
        return Vector3i.ZERO
    return _DIRECTIONS[i]


static func input_on(rows: Dictionary, cell: Vector3i) -> bool:
    var row := _signal_row(rows, cell)
    return not row.is_empty() and _input_from(rows, cell, direction(row.dir))


static func needs_change(rows: Dictionary, cell: Vector3i) -> bool:
    var row := _signal_row(rows, cell)
    if row.is_empty() or row.kind not in _STEP_KINDS:
        return false
    return row.level != _expected(rows, cell, row)


static func delay_seconds(mode: int) -> float:
    match mode:
        1:
            return 2.0
        2:
            return 4.0
        _:
            return 1.0


static func step(rows: Dictionary, cell: Vector3i) -> bool:
    var row := _signal_row(rows, cell)
    if row.is_empty() or row.kind not in _STEP_KINDS:
        return false
    var expected := _expected(rows, cell, row)
    if row.level == expected:
        return false
    row["level"] = expected
    return true


## Atualização por evento sobre as linhas ativas, não sobre blocos do mundo.
## Cada cabo alto entra na fila uma vez; o nível anterior nunca é uma fonte.
## A lista só é devolvida depois de atualizar todos os níveis da rede.
static func recompute_cables(rows: Dictionary, solid: Callable = Callable()) -> Array[Vector3i]:
    var cables: Dictionary[Vector3i, Dictionary] = {}
    var powered: Dictionary[Vector3i, bool] = {}
    var pending: Array[Vector3i] = []
    for key: Variant in rows:
        if typeof(key) != TYPE_VECTOR3I:
            continue
        var cell: Vector3i = key
        var cable := _cable_row(rows, cell)
        if not cable.is_empty():
            cables[cell] = cable
            continue
        var source := _signal_row(rows, cell)
        if source.is_empty() or not source.level:
            continue
        for offset in _DIRECTIONS:
            if not _emits_toward(source, offset):
                continue
            var out := cell + offset
            if not powered.has(out) and not _cable_row(rows, out).is_empty():
                powered[out] = true
                pending.append(out)

    var cursor := 0
    while cursor < pending.size():
        var cell := pending[cursor]
        cursor += 1
        for neighbor: Vector3i in cable_links(rows, cell, solid):
            if not _cable_row(rows, neighbor).is_empty() and not powered.has(neighbor):
                powered[neighbor] = true
                pending.append(neighbor)

    var changed: Array[Vector3i] = []
    for cell: Vector3i in cables:
        var cable := cables[cell]
        var level := powered.has(cell)
        if cable.level != level:
            cable["level"] = level
            changed.append(cell)
    return changed


static func _cable_row(rows: Dictionary, cell: Vector3i) -> Dictionary:
    var row: Variant = rows.get(cell)
    if row is Dictionary and row.get("kind") == "cable" and typeof(row.get("level")) == TYPE_BOOL:
        return row
    return {}


static func _signal_row(rows: Dictionary, cell: Vector3i) -> Dictionary:
    var row: Variant = rows.get(cell)
    if not row is Dictionary:
        return {}
    var kind: Variant = row.get("kind")
    var orientation: Variant = row.get("dir")
    if (not (kind is String or kind is StringName) or String(kind) not in _KINDS
            or typeof(orientation) != TYPE_INT or direction(orientation) == Vector3i.ZERO
            or typeof(row.get("level")) != TYPE_BOOL):
        return {}
    return row


static func _input_from(rows: Dictionary, cell: Vector3i, facing: Vector3i) -> bool:
    return connection_input(rows, cell, facing) == 2


static func _expected(rows: Dictionary, cell: Vector3i, row: Dictionary) -> bool:
    var on := _input_from(rows, cell, direction(row.dir))
    return not on if row.kind == "inverter" else on
