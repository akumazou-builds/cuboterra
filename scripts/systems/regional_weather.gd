extends RefCounted
## Previsão por região, derivada da seed e do período. Nenhuma tabela de chunks.
enum Kind { CLEAR, DRIZZLE, RAIN, STORM, SNOW }

const REGION_SHIFT := 11
const REGION_CHUNKS := 1 << (REGION_SHIFT - 4)
const REGION_WIDTH := REGION_CHUNKS * 16
const PERIOD_DAYS := 2.0

var world_seed: int
var period := 0
var elapsed_days := 0.0
var override_kind := -1


func _init(seed_value: int, saved: Dictionary = {}) -> void:
    world_seed = seed_value
    period = maxi(0, int(saved.get("period", 0)))
    elapsed_days = clampf(float(saved.get("days", 0.0)), 0.0, PERIOD_DAYS)
    override_kind = int(saved.get("override", -1))
    if override_kind < -1 or override_kind > Kind.SNOW:
        override_kind = -1


func save_state() -> Dictionary:
    return {"period": period, "days": elapsed_days, "override": override_kind}


static func region_at(x: int, z: int) -> Vector2i:
    # A origem fica no meio da região para evitar quatro climas junto ao nascimento.
    return Vector2i((x + (REGION_WIDTH >> 1)) >> REGION_SHIFT, (z + (REGION_WIDTH >> 1)) >> REGION_SHIFT)


func advance(delta: float, day_length: float) -> bool:
    elapsed_days += delta / maxf(10.0, day_length)
    if elapsed_days < PERIOD_DAYS:
        return false
    var passed := floori(elapsed_days / PERIOD_DAYS)
    elapsed_days -= float(passed) * PERIOD_DAYS
    period += passed
    override_kind = -1
    return true


func force(next: Kind) -> void:
    override_kind = next
    elapsed_days = 0.0


func forecast(region: Vector2i) -> Kind:
    if override_kind >= 0:
        return override_kind as Kind
    if region == Vector2i.ZERO and period == 0:
        return Kind.CLEAR
    var roll := hash([world_seed, region.x, region.y, period]) % 100
    if roll < 37:
        return Kind.CLEAR
    if roll < 59:
        return Kind.DRIZZLE
    if roll < 78:
        return Kind.RAIN
    if roll < 92:
        return Kind.SNOW
    return Kind.STORM


func wind_for(region: Vector2i, weather_kind: int) -> int:
    var base := 3 if region == Vector2i.ZERO and period == 0 else posmod(
        hash([world_seed, region, period, 17381]), 5)
    return mini(5, base + (2 if weather_kind == Kind.STORM else 0))
