extends RefCounted
## Busca local na grade de voxels. Limita o trabalho por busca e permite subir um bloco.

const CARDINAL: Array[Vector3i] = [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const MAX_VISITS := 150
const SEARCH_RADIUS := 16
const STEP_HEIGHTS: Array[int] = [0, 1, -1, -2]


static func _solid(world: Node3D, p: Vector3i) -> bool:
    return world.is_solid(p.x, p.y, p.z)


static func _clear(world: Node3D, p: Vector3i) -> bool:
    return p.y > 0 and p.y < 128 and not _solid(world, p) and not _solid(world, p + Vector3i.UP)


static func _supported(world: Node3D, p: Vector3i) -> bool:
    return _solid(world, p + Vector3i.DOWN) or world.water_contains(Vector3(p) + Vector3(0.5, 0.08, 0.5))


static func _step(world: Node3D, from: Vector3i, to: Vector3i) -> bool:
    if not _clear(world, to) or not _supported(world, to):
        return false
    if to.y > from.y:
        return not _solid(world, from + Vector3i.UP * 2)
    if to.y < from.y:
        for height in range(to.y + 2, from.y + 2):
            if _solid(world, Vector3i(to.x, height, to.z)):
                return false
    return true


static func _score(a: Vector3i, b: Vector3i) -> int:
    var d: Vector3i = (a - b).abs()
    return (d.x + d.z) * 10 + d.y * 8


static func route(world: Node3D, start: Vector3i, goal: Vector3i) -> Array[Vector3i]:
    var frontier: Array[Vector3i] = [start]
    var previous: Dictionary = {}
    var cost: Dictionary = {start: 0}
    var best: Vector3i = start
    var best_distance: int = _score(start, goal)
    for _visit in range(MAX_VISITS):
        if frontier.is_empty():
            break
        var pick: int = 0
        var pick_value: int = 1000000000
        for i in range(frontier.size()):
            var candidate: Vector3i = frontier[i]
            var value: int = int(cost[candidate]) + _score(candidate, goal)
            if value < pick_value:
                pick = i
                pick_value = value
        var here: Vector3i = frontier.pop_at(pick)
        var distance: int = _score(here, goal)
        if distance < best_distance:
            best = here
            best_distance = distance
        if here == goal:
            break
        for direction in CARDINAL:
            for dy in STEP_HEIGHTS:
                var next: Vector3i = here + direction + Vector3i.UP * dy
                if absi(next.x - start.x) > SEARCH_RADIUS or absi(next.z - start.z) > SEARCH_RADIUS or absi(next.y - start.y) > 5:
                    continue
                var g: int = int(cost[here]) + 10 + absi(dy) * 6
                if g >= int(cost.get(next, 1000000000)) or not _step(world, here, next):
                    continue
                cost[next] = g
                previous[next] = here
                if not frontier.has(next):
                    frontier.append(next)
    var result: Array[Vector3i] = []
    var step: Vector3i = best
    while previous.has(step):
        result.push_front(step)
        step = previous[step]
    return result


## Atalho em piso aberto. A busca pela grade assume a navegação quando esse trecho falha.
static func direct(world: Node3D, body, origin: Vector3, direction: Vector3, distance: float) -> bool:
    var checks: int = maxi(1, ceili(distance / 0.56))
    for i in range(1, checks + 1):
        var p: Vector3 = origin + direction * (distance * float(i) / float(checks))
        if body.overlaps(world, p) or not _supported(world, Vector3i(p.floor())):
            return false
    return true
