extends RefCounted
## Busca local na grade de voxels. Limita o trabalho por busca e permite subir um bloco.

const CARDINAL: Array[Vector3i] = [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]
const Ids = preload("res://scripts/core/ids.gd")
const MAX_VISITS := 100
const SEARCH_RADIUS := 16
const STEP_HEIGHTS: Array[int] = [0, -1, 1]


static func _solid(world: Node3D, p: Vector3i) -> bool:
    return world.is_solid(p.x, p.y, p.z)


static func _clear(world: Node3D, p: Vector3i) -> bool:
    if p.y <= 0 or p.y >= 128:
        if not world.get("living") or not world.build_height(p.y) or not world.build_height(p.y+1):
            return false
    return not _solid(world, p) and not _solid(world, p + Vector3i.UP)


static func _supported(world: Node3D, p: Vector3i) -> bool:
    var ground: int = world.get_block(p.x,p.y-1,p.z)
    var feet: int = world.get_block(p.x,p.y,p.z)
    return not Ids.is_lava(feet,p.y) and not Ids.is_lava(ground,p.y-1) and not Ids.is_water(feet) and preload("res://scripts/voxel/block_database.gd").is_solid_block(ground)

static func stance(world: Node3D, body, at: Vector3) -> bool:
    var foot := Vector3i(at.floor())
    var snow: float = Ids.layer_height(world.get_block(foot.x,foot.y,foot.z))
    if snow > 0.0:
        at.y = maxf(at.y,float(foot.y)+snow+0.002)
    if body.overlaps(world, at):
        return false
    var y := floori(at.y + 0.002)
    for x in range(floori(at.x-body.half_w+0.001), ceili(at.x+body.half_w-0.001)):
        for z in range(floori(at.z-body.half_w+0.001), ceili(at.z+body.half_w-0.001)):
            if not _supported(world,Vector3i(x,y,z)):
                return false
    return true

static func hazard_changed(old: int, now: int) -> bool:
    if old == now or (Ids.is_water(old) and Ids.is_water(now)):
        return false
    return true

static func _step(world: Node3D, from: Vector3i, to: Vector3i, body = null, resident: bool = false, stances: Dictionary = {}) -> bool:
    if resident:
        var ground: int = world.get_block(to.x,to.y-1,to.z)
        # A meia altura de uma cama ou mesa não é um patamar de um bloco.
        if ground in [Ids.TABLE,Ids.BED] or (ground >= Ids.BED_END and ground <= Ids.LAST_STATE):
            return false
        if ground >= Ids.PILLARS and ground < Ids.TURNED:
            return false
        var previous: int = world.get_block(from.x,from.y-1,from.z)
        if Ids.is_stair(ground) and to.y > from.y and to-from-Vector3i.UP != Ids.stair_direction(ground):
            return false
        if to.y < from.y and Ids.is_stair(previous) and from-to-Vector3i.UP != Ids.stair_direction(previous):
            return false
        if to.y > from.y and Ids.is_stair(previous) and not Ids.is_stair(ground):
            return false
        if ground in [Ids.THATCH,Ids.ROOF_TILE,Ids.LOG_PINE,Ids.MUSHROOM_CAP,Ids.LEAVES,Ids.LEAVES_PINE,Ids.CHERRY_LEAVES,Ids.FENCE]:
            return false
        var door: int = world.get_block(to.x,to.y,to.z)
        if Ids.panel_base(door) in [Ids.DOOR,Ids.DOOR_X]:
            var upper: int = preload("res://scripts/voxel/block_database.gd").DOOR_UPPER[door]
            return from.y == to.y and world.get_block(to.x,to.y+1,to.z) == upper and _supported(world,to)
    # Só a postura independe da direção. Degraus, portas e altura continuam por aresta.
    if not stances.has(to):
        stances[to] = _clear(world,to) and _supported(world,to) and (body == null or stance(world,body,Vector3(to)+Vector3(.5,.002,.5)))
    if not stances[to]:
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


## Se a saída ideal estiver fechada, valoriza também distância lateral da ameaça.
## A busca continua limitada às mesmas 100 expansões, inclusive em cercados.
static func _escape_score(cell: Vector3i, start: Vector3i, away: Vector3) -> float:
    var offset := Vector3(cell - start)
    offset.y = 0.0
    var forward := offset.dot(away)
    if forward < -0.1:
        return -1.0
    return offset.length() + forward * 0.65


static func route(world: Node3D, start: Vector3i, goal: Vector3i, body = null, away := Vector3.ZERO, resident: bool = false, enemy := Vector3.INF, avoid := false) -> Array[Vector3i]:
    var frontier: Array[Vector3i] = [start]
    var previous: Dictionary = {}
    var risks: Dictionary = {}
    var stances := {}
    var rank: Array[int] = [_score(start,goal)]
    var cost: Dictionary = {start: 0}
    var best: Vector3i = start
    var best_distance: int = _score(start, goal)
    var best_escape := 0.0
    for _visit in range(MAX_VISITS):
        if frontier.is_empty():
            break
        var pick: int = 0
        var pick_value: int = 1000000000
        for i in range(frontier.size()):
            var value: int = rank[i]
            if value < pick_value:
                pick = i
                pick_value = value
        rank.remove_at(pick)
        var here: Vector3i = frontier.pop_at(pick)
        var distance: int = _score(here, goal)
        if enemy.is_finite() and here != start and distance <= 20:
            var pos := Vector3(here)+Vector3(.5,.002,.5)
            var gap := enemy - pos
            if gap.length_squared() <= 1.60*1.60 and world.raycast(pos+Vector3.UP,gap,gap.length(),true).is_empty():
                best = here
                break
        if here == goal:
            best = here
            break
        if not away.is_zero_approx():
            var score := _escape_score(here, start, away)
            if score > best_escape:
                best_escape = score
                best = here
        elif distance < best_distance:
            best = here
            best_distance = distance
        for direction in CARDINAL:
            for dy in STEP_HEIGHTS:
                var next: Vector3i = here + direction + Vector3i.UP * dy
                if absi(next.x - start.x) > SEARCH_RADIUS or absi(next.z - start.z) > SEARCH_RADIUS or absi(next.y - start.y) > 5:
                    continue
                var g: int = int(cost[here]) + 10 + absi(dy) * 6
                if g >= int(cost.get(next, 1000000000)) or not _step(world, here, next, body, resident, stances):
                    continue
                if avoid and next!=goal and world.contacts.contact(body,Vector3(next)+Vector3(.5,.002,.5))!=null:
                    continue
                if not risks.has(next):
                    var risk := 0
                    for side in CARDINAL:
                        var side_cell: Vector3i = next + side
                        if not _supported(world,side_cell) and not _solid(world,side_cell):
                            risk += 2
                    risks[next] = risk
                g += int(risks[next])
                if g >= int(cost.get(next,1000000000)):
                    continue
                cost[next] = g
                previous[next] = here
                var place := frontier.find(next)
                var priority := g + _score(next,goal)
                if place == -1:
                    frontier.append(next)
                    rank.append(priority)
                else:
                    rank[place] = priority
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
        if not stance(world, body, p):
            return false
    return true
