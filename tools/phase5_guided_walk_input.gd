extends RefCounted
## Piloto de QA. Não define posição nem estado do jogador ou do mundo.

static func _region(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 7, cell.z >> 7)


## Reavalia a direção, priorizando passos curtos em células reais. A física e
## o salto automático continuam no PlayerController; não definimos posição.
static func move_cell(driver, cell: Vector3i, limit := 215, tolerance := 0.25) -> bool:
    var goal: Vector3 = driver.feet(cell)
    var player = driver.game.player
    Input.action_press("move_forward")
    for i in limit:
        var at: Vector3 = player.global_position
        var aim := Vector2(goal.x - at.x, goal.z - at.z)
        if aim.length() <= tolerance:
            Input.action_release("move_forward")
            if absf(at.y - goal.y) <= 0.75:
                await driver.ticks(2)
                return not driver.game.stats.dead and not driver.game.player.flying
            await driver.physics_frame
            continue
        Input.action_press("move_forward")
        player.rotation.y = atan2(-aim.x, -aim.y)
        player.head.rotation.x = 0.0
        if driver.game.stats.dead or driver.game.player.flying:
            break
        await driver.physics_frame
    Input.action_release("move_forward")
    return false


static func guided_leg(driver, points: Array[Vector3i], name: String, report: Callable, guard: RefCounted = null) -> bool:
    if points.size() < 2:
        return report.call(false, name + " não tem trajeto")
    var first: Vector3 = driver.game.player.global_position
    if first.distance_to(driver.feet(points.front())) >= 0.75:
        return report.call(false, name + " começa fora do primeiro pé: " + str(points.front()))
    for i in range(1, points.size()):
        var reached: bool
        if guard == null:
            reached = await move_cell(driver, points[i])
        else:
            reached = await guard.move_cell(points[i])
        if not reached:
            return report.call(false, "%s travou na célula %d/%d: %s" % [name, i, points.size() - 1, points[i]])
        var prior := _region(points[i - 1])
        var next := _region(points[i])
        if next != prior and _region(Vector3i(driver.game.player.global_position.floor())) == next:
            print("JOURNEY DIVISA ", name, " ", prior, "→", next, " pé=", driver.game.player.global_position, " passo=", i)
        if i % 30 == 0:
            print("JOURNEY caminho=", name, " passo=", i, "/", points.size() - 1)
    await driver.ticks(18)
    var real: Vector3 = driver.game.player.global_position
    var target: Vector3 = driver.feet(points.back())
    return report.call(real.distance_to(target) < 0.47 and driver.game.player.body.on_floor and not driver.game.player.flying
        and not driver.game.stats.dead, "%s pelos controles e piso natural (%d passos)" % [name, points.size() - 1])
