extends RefCounted
## Seleciona uma área de duelo no chão já existente da Gruta. Não altera
## terreno, não procura além do salão atual e não mantém estado de streaming.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Ids = preload("res://scripts/core/ids.gd")
const DUEL_RADIUS := 4
const MAX_FLOOR_DROP := 14
const HEIGHT := 128
const BOSS_OFFSETS := [Vector2i.ZERO, Vector2i(-2, 0), Vector2i(2, 0),
    Vector2i(0, -2), Vector2i(0, 2)]
# Primeiro foco junto da chegada norte da galeria, sem ocupar o corredor.
const START_OFFSET := Vector2i(3, -DUEL_RADIUS)
const PEDESTAL_OFFSET := Vector2i(0, DUEL_RADIUS)


## `block_at(x, y, z) -> int` lê apenas voxels já prontos; -1 cancela a
## seleção. `column_ready(x, z) -> bool` pode exigir chunk em simulação,
## evitando escolher terreno provisório quando o leitor de disco falhou.
## boss/start/pedestal são células aos pés, não a célula sólida de apoio.
static func plan(grotto: Dictionary, block_at: Callable, column_ready: Callable = Callable()) -> Dictionary:
    if not block_at.is_valid() or not grotto.get("center") is Vector3i:
        return {}
    var center: Vector3i = grotto.center
    if int(grotto.get("radius", 0)) < 7 or center.y < 6 or center.y > HEIGHT - 8:
        return {}
    if column_ready.is_valid() and not _ready_corners(center, column_ready):
        return {}

    var center_y := _floor_column(center.x, center.z, center.y, maxi(3, center.y - MAX_FLOOR_DROP - 1), block_at)
    if center_y < 4:
        return {}
    var low := center_y
    var high := center_y
    var floors := {}
    for dz in range(-DUEL_RADIUS, DUEL_RADIUS + 1):
        for dx in range(-DUEL_RADIUS, DUEL_RADIUS + 1):
            var offset := Vector2i(dx, dz)
            var y := center_y
            if offset != Vector2i.ZERO:
                y = _floor_column(center.x + dx, center.z + dz, center_y + 3, center_y - 2, block_at)
            if y < 4 or absi(y - center_y) > 1:
                return {}
            for prev: Vector2i in [offset + Vector2i.LEFT, offset + Vector2i.UP]:
                if floors.has(prev) and absi(int(floors[prev]) - y) > 1:
                    return {}
            floors[offset] = y
            low = mini(low, y)
            high = maxi(high, y)

    for offset: Vector2i in BOSS_OFFSETS:
        if not _flat_pad(floors, offset):
            continue
        var radius := float(DUEL_RADIUS)
        var bounds := AABB(Vector3(center.x - radius, low - 0.25, center.z - radius),
            Vector3(radius * 2.0 + 1.0, high - low + 3.75, radius * 2.0 + 1.0))
        return {
            "boss": _cell(center, offset, floors),
            "start": _cell(center, START_OFFSET, floors),
            "pedestal": _cell(center, PEDESTAL_OFFSET, floors),
            "bounds": bounds,
        }
    return {}


static func _ready_corners(center: Vector3i, ready: Callable) -> bool:
    # Um quadrado de nove blocos toca até quatro chunks. Testar os vértices
    # basta para garantir cada chunk que fornece colunas ao duelo.
    for dz: int in [-DUEL_RADIUS, DUEL_RADIUS]:
        for dx: int in [-DUEL_RADIUS, DUEL_RADIUS]:
            if not ready.call(center.x + dx, center.z + dz):
                return false
    return true


static func _floor_column(x: int, z: int, top: int, bottom: int, block_at: Callable) -> int:
    if top >= HEIGHT - 2 or bottom < 0:
        return -1
    for y in range(top, bottom - 1, -1):
        var id: int = block_at.call(x, y, z)
        if id == Ids.AIR:
            continue
        # O primeiro obstáculo é o apoio. Não sondar para baixo de água,
        # gravidade solta, construção ou chunk ainda sem dados reais.
        if y == top or id not in Anchor.NATURAL_FLOORS or id in [Ids.SAND, Ids.GRAVEL]:
            return -1
        for dy in range(1, 4):
            if block_at.call(x, y + dy, z) != Ids.AIR:
                return -1
        return y + 1
    return -1


static func _flat_pad(floors: Dictionary, at: Vector2i) -> bool:
    var y: int = floors[at]
    for dz in range(-1, 2):
        for dx in range(-1, 2):
            if floors[at + Vector2i(dx, dz)] != y:
                return false
    return true


static func _cell(center: Vector3i, offset: Vector2i, floors: Dictionary) -> Vector3i:
    return Vector3i(center.x + offset.x, int(floors[offset]), center.z + offset.y)
