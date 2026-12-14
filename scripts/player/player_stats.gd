extends RefCounted
## Vida, fome, exaustão e ar do jogador (modo sobrevivência).

signal changed
signal died

const MAX_HEALTH := 20.0
const MAX_HUNGER := 20.0
const MAX_AIR := 10.0

var health: float = 20.0
var hunger: float = 20.0
var exhaustion: float = 0.0
var air: float = 10.0
var regen_timer: float = 0.0
var starve_timer: float = 0.0
var drown_timer: float = 0.0
var invuln: float = 0.0
var dead: bool = false
## Falso no modo criativo (sem consequências).
var enabled: bool = true


func reset() -> void:
    health = MAX_HEALTH
    hunger = MAX_HUNGER
    exhaustion = 0.0
    air = MAX_AIR
    regen_timer = 0.0
    starve_timer = 0.0
    drown_timer = 0.0
    invuln = 0.0
    dead = false
    changed.emit()


func damage(amount: float, ignore_invuln: bool = false) -> bool:
    if not enabled or dead or amount <= 0.0:
        return false
    if invuln > 0.0 and not ignore_invuln:
        return false
    health = maxf(0.0, health - amount)
    invuln = 0.5
    changed.emit()
    if health <= 0.0:
        dead = true
        died.emit()
    return true


func heal(amount: float) -> void:
    if dead:
        return
    health = minf(MAX_HEALTH, health + amount)
    changed.emit()


func eat(points: float) -> void:
    hunger = minf(MAX_HUNGER, hunger + points)
    changed.emit()


func add_exhaustion(v: float) -> void:
    if enabled and not dead:
        exhaustion += v


## difficulty: 0 pacífico, 1 fácil, 2 normal, 3 complicado, 4 difícil.
func tick(delta: float, difficulty: int) -> void:
    if not enabled or dead:
        return
    invuln = maxf(0.0, invuln - delta)
    if difficulty == 0:
        hunger = MAX_HUNGER
        exhaustion = 0.0
        if health < MAX_HEALTH:
            heal(delta * 0.5)
        return
    if exhaustion >= 4.0:
        exhaustion -= 4.0
        hunger = maxf(0.0, hunger - 1.0)
        changed.emit()
    if hunger >= 18.0 and health < MAX_HEALTH:
        regen_timer += delta
        if regen_timer >= 3.0:
            regen_timer = 0.0
            health = minf(MAX_HEALTH, health + 1.0)
            exhaustion += 3.0
            changed.emit()
    else:
        regen_timer = 0.0
    if hunger <= 0.0:
        starve_timer += delta
        if starve_timer >= 4.0:
            starve_timer = 0.0
            var min_hp: float = 0.0 if difficulty >= 4 else 1.0
            if health > min_hp:
                damage(1.0, true)
    else:
        starve_timer = 0.0
