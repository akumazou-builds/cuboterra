extends RefCounted
## Regras locais de sinal. Sem timers, varreduras ou efeitos de mundo.
## Os relógios chamam step quando o pulso está pronto; a entrada é lida novamente.

const _DIRECTIONS: Array[Vector3i] = [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT]
const _CABLE_NEIGHBORS: Array[Vector3i] = [
    Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN,
]
const _KINDS := ["switch", "plate", "button", "repeater", "inverter"]
const _STEP_KINDS := ["repeater", "inverter"]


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
static func recompute_cables(rows: Dictionary) -> Array[Vector3i]:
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
        var out := cell + direction(source.dir)
        if not powered.has(out) and not _cable_row(rows, out).is_empty():
            powered[out] = true
            pending.append(out)

    var cursor := 0
    while cursor < pending.size():
        var cell := pending[cursor]
        cursor += 1
        for offset: Vector3i in _CABLE_NEIGHBORS:
            var neighbor := cell + offset
            if cables.has(neighbor) and not powered.has(neighbor):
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
    var behind := cell - facing
    var cable := _cable_row(rows, behind)
    if not cable.is_empty():
        return cable.level
    var source := _signal_row(rows, behind)
    return not source.is_empty() and source.level and behind + direction(source.dir) == cell


static func _expected(rows: Dictionary, cell: Vector3i, row: Dictionary) -> bool:
    var on := _input_from(rows, cell, direction(row.dir))
    return not on if row.kind == "inverter" else on
