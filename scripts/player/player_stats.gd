extends RefCounted
## Vida, fome, exaustão e ar do jogador (modo sobrevivência).

signal changed
signal died

const MAX_HEALTH := 20.0
const MAX_HUNGER := 20.0
const MAX_AIR := 10.0
const BREATH_DURATION := 30.0
const WARD_DURATION := 20.0
const WARD_DAMAGE_FACTOR := 0.80
const DEFAULT_MOVEMENT_SPEED := 0.100
const MIN_MOVEMENT_SPEED := 0.025
const MAX_MOVEMENT_SPEED := 0.200
var command_movement_speed := DEFAULT_MOVEMENT_SPEED

# Command effects are separate from bottled alchemy and use canonical IDs.
const EFFECT_MIN_SECONDS := 1.0
const EFFECT_MAX_SECONDS := 3600.0
const EFFECT_MAX_AMPLIFIER := 4
const INSTANT_EFFECTS := ["instant_health", "instant_damage", "saturation"]
const EFFECTS := [
    "speed", "slowness", "jump_boost", "water_breathing", "resistance",
    "regeneration", "poison", "instant_health", "instant_damage", "slow_falling", "saturation",
]
var _command_effects: Dictionary = {}

var health: float = 20.0
var hunger: float = 20.0
var exhaustion: float = 0.0
var air: float = 10.0
var regen_timer: float = 0.0
var natural_regeneration_enabled := true
var starve_timer: float = 0.0
var drown_timer: float = 0.0
var invuln: float = 0.0
var dead: bool = false
var breath_seconds := 0.0
var ward_seconds := 0.0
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
    breath_seconds = 0.0
    ward_seconds = 0.0
    _command_effects.clear()
    changed.emit()


func damage(amount: float, ignore_invuln: bool = false) -> bool:
    if not enabled or dead or amount <= 0.0:
        return false
    if invuln > 0.0 and not ignore_invuln:
        return false
    var factor: float = WARD_DAMAGE_FACTOR if ward_seconds > 0.0 else 1.0
    var resistance := effect_level("resistance")
    if resistance >= 0:
        # A stronger command Resistance wins; it never compounds with native Ward.
        factor = minf(factor, float(4 - resistance) * 0.2)
        if factor <= 0.0:
            return false
    health = maxf(0.0, health - amount * factor)
    invuln = 0.5
    if health <= 0.0:
        return kill()
    changed.emit()
    return true


## Explicit command kill uses the same death handler without combat protections.
func kill() -> bool:
    if dead:
        return false
    health = 0.0
    dead = true
    _command_effects.clear()
    changed.emit()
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


## Amplifiers are zero-based. Effects affect this player, never mounts or LAN peers.
func give_effect(id: String, seconds: float, amplifier: int = 0) -> bool:
    if (dead or not id in EFFECTS or not is_finite(seconds) or seconds < EFFECT_MIN_SECONDS
            or seconds > EFFECT_MAX_SECONDS or amplifier < 0 or amplifier > EFFECT_MAX_AMPLIFIER):
        return false
    if id == "instant_health":
        heal(float(4 << amplifier))
        return true
    if id == "instant_damage":
        return damage(float(6 << amplifier), true)
    if id == "saturation":
        exhaustion = 0.0
        eat(float(amplifier + 1))
        return true
    _command_effects[id] = {"seconds": seconds, "amplifier": amplifier, "elapsed": 0.0}
    if id == "water_breathing":
        air = MAX_AIR
    changed.emit()
    return true


func clear_effect(id: String = "") -> bool:
    if id.is_empty():
        if _command_effects.is_empty():
            return false
        _command_effects.clear()
    elif not _command_effects.erase(id):
        return false
    changed.emit()
    return true


func effect_level(id: String) -> int:
    if not _command_effects.has(id):
        return -1
    return int(_command_effects[id].amplifier)


func set_command_movement_speed(value: float) -> bool:
    if not is_finite(value) or value < MIN_MOVEMENT_SPEED or value > MAX_MOVEMENT_SPEED:
        return false
    command_movement_speed = value
    return true


func land_speed_factor() -> float:
    return command_movement_speed / DEFAULT_MOVEMENT_SPEED


func movement_effect_factor() -> float:
    if _command_effects.is_empty():
        return 1.0
    return (1.0 + 0.2 * (effect_level("speed") + 1)) * (1.0 - 0.15 * (effect_level("slowness") + 1))


func jump_effect_bonus() -> float:
    return 0.45 * (effect_level("jump_boost") + 1)


func has_slow_falling() -> bool:
    return effect_level("slow_falling") >= 0


func can_breathe_underwater() -> bool:
    return breath_seconds > 0.0 or effect_level("water_breathing") >= 0


func _tick_command_effects(delta: float) -> void:
    var expired := false
    for id: String in _command_effects.keys():
        var effect: Dictionary = _command_effects[id]
        var step := minf(delta, float(effect.seconds))
        if enabled and (id == "regeneration" or id == "poison"):
            # Convert game ticks (20 per second) into a bounded pulse count.
            var period := _period_seconds(id, int(effect.amplifier))
            effect.elapsed = float(effect.elapsed) + step
            var pulses := floori(float(effect.elapsed) / period)
            if pulses > 0:
                effect.elapsed = float(effect.elapsed) - period * float(pulses)
                if id == "regeneration" and health < MAX_HEALTH:
                    heal(float(pulses))
                elif id == "poison" and health > 1.0:
                    # Poison cannot finish the player, even if a frame spans several pulses.
                    damage(minf(health - 1.0, float(pulses)), true)
        effect.seconds = float(effect.seconds) - step
        if float(effect.seconds) <= 0.0:
            _command_effects.erase(id)
            expired = true
    if expired:
        changed.emit()


static func _period_seconds(id: String, amplifier: int) -> float:
    return float(maxi(1, (50 if id == "regeneration" else 25) >> amplifier)) / 20.0


func save_command_effects() -> Dictionary:
    return {} if dead else _command_effects.duplicate(true)


func restore_command_effects(data: Variant) -> void:
    _command_effects.clear()
    if dead or not data is Dictionary:
        return
    for id: String in EFFECTS:
        if id in INSTANT_EFFECTS:
            continue
        var effect: Variant = data.get(id)
        if not effect is Dictionary:
            continue
        var seconds := _read_duration(effect.get("seconds"), EFFECT_MAX_SECONDS)
        var raw_amplifier: Variant = effect.get("amplifier")
        if not raw_amplifier is int and not raw_amplifier is float:
            continue
        var level := float(raw_amplifier)
        if seconds > 0.0 and is_finite(level) and level == floorf(level) and level >= 0.0 and level <= EFFECT_MAX_AMPLIFIER:
            var amplifier := int(level)
            _command_effects[id] = {
                "seconds": seconds,
                "amplifier": amplifier,
                "elapsed": _read_duration(effect.get("elapsed"), _period_seconds(id, amplifier) - 0.000001),
            }


func save_brewing_effects() -> Dictionary:
    if dead or (breath_seconds <= 0.0 and ward_seconds <= 0.0):
        return {}
    return {"breath": breath_seconds, "ward": ward_seconds}


func restore_brewing_effects(data: Variant) -> void:
    if not data is Dictionary:
        return
    breath_seconds = _read_duration(data.get("breath"), BREATH_DURATION)
    ward_seconds = _read_duration(data.get("ward"), WARD_DURATION)


static func _read_duration(value: Variant, maximum: float) -> float:
    if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
        return 0.0
    return clampf(float(value), 0.0, maximum)


func set_natural_regeneration(enabled_now: bool) -> void:
    if natural_regeneration_enabled != enabled_now:
        natural_regeneration_enabled = enabled_now
        regen_timer = 0.0


## difficulty: 0 pacífico, 1 fácil, 2 normal, 3 complicado, 4 difícil.
func tick(delta: float, difficulty: int) -> void:
    if dead:
        return
    if breath_seconds > 0.0:
        breath_seconds = maxf(0.0, breath_seconds - delta)
    if ward_seconds > 0.0:
        ward_seconds = maxf(0.0, ward_seconds - delta)
    if enabled:
        invuln = maxf(0.0, invuln - delta)
    if not _command_effects.is_empty():
        _tick_command_effects(delta)
    if not enabled:
        return
    if difficulty == 0:
        hunger = MAX_HUNGER
        exhaustion = 0.0
        if natural_regeneration_enabled and health < MAX_HEALTH:
            heal(delta * 0.5)
        return
    if exhaustion >= 4.0:
        exhaustion -= 4.0
        hunger = maxf(0.0, hunger - 1.0)
        changed.emit()
    if natural_regeneration_enabled and hunger >= 18.0 and health < MAX_HEALTH:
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
