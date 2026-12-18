extends RefCounted
## Corpo AABB com colisão contra a grade de voxels (varredura por eixo, em sub-passos).
## Usado pelo jogador, mobs e itens largados: sem malha de colisão, sem atravessar blocos.

const Ids = preload("res://scripts/core/ids.gd")
const EPS := 0.001
const WorldBorder = preload("res://scripts/systems/command_world_border.gd")

## Centro da base da caixa.
var pos: Vector3 = Vector3.ZERO
var half_w: float = 0.3
var height: float = 1.8
var on_floor: bool = false
var blocked_x: bool = false
var blocked_y: bool = false
var blocked_z: bool = false
var border_blocked_x: bool = false
var border_blocked_z: bool = false
var movement_border: WorldBorder


func move(world, motion: Vector3, actor := false, steer := false, full_half_step := false) -> void:
    blocked_x = false
    blocked_y = false
    blocked_z = false
    border_blocked_x = false
    border_blocked_z = false
    on_floor = false
    var m: float = maxf(absf(motion.x), maxf(absf(motion.y), absf(motion.z)))
    var steps: int = maxi(1, ceili(m / 0.4))
    var step: Vector3 = motion / float(steps)
    var has_border := movement_border != null and movement_border.active
    for i in range(steps):
        var old := pos
        var allowed := step
        if has_border:
            var proposed := old + step
            var limited := movement_border.restrict_step(old, proposed)
            if limited.x != proposed.x:
                border_blocked_x = true
                allowed.x = limited.x - old.x
            if limited.z != proposed.z:
                border_blocked_z = true
                allowed.z = limited.z - old.z
        _axis(world, 1, allowed.y)
        _axis(world, 0, allowed.x, full_half_step)
        _axis(world, 2, allowed.z, full_half_step)
        if actor:
            world.contacts.resolve(world,self,old,steer)


func contact_step_allowed(from: Vector3, to: Vector3) -> bool:
    return movement_border == null or not movement_border.active or movement_border.restrict_step(from, to) == to


func _axis(world, axis: int, amount: float, full_half_step := false) -> void:
    if amount == 0.0:
        return
    var p: Vector3 = pos
    p[axis] += amount
    var lo: float = -half_w
    var hi: float = half_w
    if axis == 1:
        lo = 0.0
        hi = height
    var x0: int = floori(p.x - half_w)
    var x1: int = ceili(p.x + half_w) - 1
    var ground_contact: float = EPS + 0.0001 if axis == 1 and amount < 0.0 else 0.0
    var y0: int = floori(p.y - ground_contact)
    var y1: int = ceili(p.y + height) - 1
    var z0: int = floori(p.z - half_w)
    var z1: int = ceili(p.z + half_w) - 1
    var hit: bool = false
    var limit: float = 0.0
    var cur: float = pos[axis]
    var step_up: float = 0.0
    for by in range(y0, y1 + 1):
        for bz in range(z0, z1 + 1):
            for bx in range(x0, x1 + 1):
                var block_height: float = world.collision_height(bx, by, bz, p.z - half_w, p.x - half_w, 2.0 * half_w)
                if block_height <= 0.0 or (axis != 1 and p.y >= float(by) + block_height):
                    continue
                var coord: float = float(bx)
                var extent: float = 1.0
                if axis == 1:
                    coord = float(by)
                    extent = block_height
                elif axis == 2:
                    coord = float(bz)
                if axis != 1 and p.y > by + 0.49 and block_height == 1.0 and Ids.is_stair(world.get_block(bx, by, bz)):
                    # O espelho do segundo degrau fica no meio da célula.
                    var high := Ids.stair_direction(world.get_block(bx, by, bz))
                    if high[axis] != 0:
                        extent = 0.5
                        if high[axis] > 0:
                            coord += 0.5
                    step_up = maxf(step_up, float(by) + block_height + EPS - pos.y)
                elif axis != 1 and block_height < 1.0:
                    step_up = maxf(step_up, float(by) + block_height + EPS - pos.y)
                if full_half_step and axis != 1 and block_height == 1.0:
                    # De uma laje para um bloco inteiro, a diferença pode ser só meio bloco.
                    var rise := float(by) + block_height + EPS - pos.y
                    if rise > 0.0 and rise <= 0.502:
                        step_up = maxf(step_up, rise)
                if amount > 0.0:
                    if float(coord) < cur + hi - 0.02:
                        continue
                    var lim: float = float(coord) - hi - EPS
                    if not hit or lim < limit:
                        limit = lim
                    hit = true
                else:
                    if coord + extent > cur + lo + 0.02:
                        continue
                    var lim2: float = coord + extent - lo + EPS
                    if not hit or lim2 > limit:
                        limit = lim2
                    hit = true
    if hit and axis != 1 and on_floor and step_up > 0.0 and step_up <= 0.502:
        var raised: Vector3 = p + Vector3.UP * step_up
        if not overlaps(world, raised):
            pos = raised
            return
    if hit:
        if amount > 0.0:
            p[axis] = maxf(limit, cur)
        else:
            p[axis] = minf(limit, cur)
        if axis == 0:
            blocked_x = true
        elif axis == 1:
            blocked_y = true
            if amount < 0.0:
                on_floor = true
        else:
            blocked_z = true
    pos = p


## Verdadeiro se a caixa, posicionada em `at`, intersecta algum bloco sólido.
func overlaps(world, at: Vector3) -> bool:
    var x0: int = floori(at.x - half_w + 0.001)
    var x1: int = ceili(at.x + half_w - 0.001) - 1
    var y0: int = floori(at.y + 0.001)
    var y1: int = ceili(at.y + height - 0.001) - 1
    var z0: int = floori(at.z - half_w + 0.001)
    var z1: int = ceili(at.z + half_w - 0.001) - 1
    for by in range(y0, y1 + 1):
        for bz in range(z0, z1 + 1):
            for bx in range(x0, x1 + 1):
                var block_height: float = world.collision_height(bx, by, bz, at.z - half_w, at.x - half_w, 2.0 * half_w)
                if block_height > 0.0 and at.y + EPS < float(by) + block_height:
                    return true
    return false


## Verdadeiro se a caixa intersecta a célula de bloco (bx, by, bz).
func intersects_cell(bx: int, by: int, bz: int) -> bool:
    return pos.x - half_w < float(bx + 1) and pos.x + half_w > float(bx) \
        and pos.y < float(by + 1) and pos.y + height > float(by) \
        and pos.z - half_w < float(bz + 1) and pos.z + half_w > float(bz)
