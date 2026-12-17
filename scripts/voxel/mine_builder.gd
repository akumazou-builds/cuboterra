extends RefCounted
## Mina do Sino Partido em terreno novo. Nenhum nó, entidade ou estado global.
const Ids = preload("res://scripts/core/ids.gd")
const CaveNetwork = preload("res://scripts/voxel/cave_network.gd")
const Plan = preload("res://scripts/voxel/dungeon_plan.gd")
const PITCH := 10
const OFFSET := 6
const TILES := [Ids.PLANKS, Ids.BRICKS, Ids.POLISHED_STONE, Ids.COBBLE]


static func has_mine(rx: int, rz: int, world_seed: int) -> bool:
    return (hash([rx, rz, world_seed, 0x4D494E41]) & 7) == 0


static func _radius(role: int) -> int:
    return 6 if role == Plan.ARENA else 3


## Centros são células livres aos pés; barreiras cobrem a seção de 3 × 3
## sob a travessa de madeira. A planta não altera chunks nem guarda estado.
static func encounter_layout(world_seed: int, region: Vector2i) -> Dictionary:
    if not has_mine(region.x, region.y, world_seed):
        return {}
    var hall := CaveNetwork.center(region.x, region.y, world_seed)
    var plan := Plan.generate(world_seed, region)
    var cells: Array[Vector2i] = plan.cells
    var roles: PackedInt32Array = plan.roles
    var entry := Vector2i(hall.x, hall.z) + cells[1] * OFFSET
    var feet := hall.y - 2
    var result := {}
    for label: String in ["entry", "key", "arena", "treasure"]:
        var role: int = {"entry": Plan.ENTRY, "key": Plan.KEY, "arena": Plan.ARENA, "treasure": Plan.TREASURE}[label]
        var center := entry + cells[roles.find(role)] * PITCH
        result[label] = Vector3i(center.x, feet, center.y)
    for edge: Vector3i in plan.links:
        if edge.z == Plan.OPEN:
            continue
        var a := entry + cells[edge.x] * PITCH
        var b := entry + cells[edge.y] * PITCH
        var along: Vector2i = cells[edge.y] - cells[edge.x]
        var across := Vector2i(-along.y, along.x)
        var middle := a + along * (PITCH / 2)
        if roles[edge.x] == Plan.ARENA:
            middle = a + along * _radius(Plan.ARENA)
        elif roles[edge.y] == Plan.ARENA:
            middle = b - along * _radius(Plan.ARENA)
        var barrier: Array[Vector3i] = []
        for side in range(-1, 2):
            var cell := middle + across * side
            for dy in range(3):
                barrier.append(Vector3i(cell.x, feet + dy, cell.y))
        var label: String = {Plan.GATE: "gate", Plan.SEAL: "seal", Plan.SHORTCUT: "shortcut"}[edge.z]
        result[label] = barrier
    return result


static func stamp(blocks: PackedByteArray, hmap: PackedInt32Array, x0: int, z0: int, world_seed: int) -> void:
    var region := Vector2i(x0 >> 7, z0 >> 7)
    if not has_mine(region.x, region.y, world_seed):
        return
    var hall := CaveNetwork.center(region.x, region.y, world_seed)
    var c := Vector2i(hall.x - x0, hall.z - z0)
    # O ramal extremo alcança 6 + 3*10 + 3 = 39, dentro da margem de 40.
    if c.x < -39 or c.x > 54 or c.y < -39 or c.y > 54:
        return
    var plan := Plan.generate(world_seed, region)
    var cells: Array[Vector2i] = plan.cells
    var roles: PackedInt32Array = plan.roles
    var forward: Vector2i = cells[1]
    var entry := c + forward * OFFSET
    var floor_y := hall.y - 3
    for i in cells.size():
        cells[i] = entry + cells[i] * PITCH
        _room(blocks, hmap, cells[i], floor_y, roles[i])
    for edge: Vector3i in plan.links:
        var direction: Vector2i = (cells[edge.y] - cells[edge.x]) / PITCH
        var a: Vector2i = cells[edge.x] + direction * _radius(roles[edge.x])
        var b: Vector2i = cells[edge.y] - direction * _radius(roles[edge.y])
        _passage(blocks, hmap, a, b, floor_y, edge.z)
    _passage(blocks, hmap, c, entry - forward * 3, floor_y, Plan.OPEN)
    # Degraus descem até o leito irregular do salão. Param na rocha profunda.
    var across := Vector2i(-forward.y, forward.x)
    for i in range(1, 10):
        for j in range(-1, 2):
            var p := c - forward * i + across * j
            if p.x < 0 or p.x >= 16 or p.y < 0 or p.y >= 16:
                continue
            var col := p.x + (p.y << 4)
            var y := maxi(4, floor_y - i)
            if y + 3 <= hmap[col] - CaveNetwork.ROOF:
                var base := col + (y << 8)
                if blocks[base] != Ids.AIR:
                    continue
                blocks[base] = Ids.PLANKS
                for dy in range(1, 4):
                    blocks[base + (dy << 8)] = Ids.AIR


static func _room(blocks: PackedByteArray, hmap: PackedInt32Array, center: Vector2i, y: int, role: int) -> void:
    var r := _radius(role)
    var max_roof := 7 if role == Plan.ARENA else 5
    for z in range(maxi(0, center.y - r), mini(16, center.y + r + 1)):
        for x in range(maxi(0, center.x - r), mini(16, center.x + r + 1)):
            var col := x + (z << 4)
            var roof := mini(max_roof, hmap[col] - CaveNetwork.ROOF - y)
            if roof < 4:
                continue
            var dx := absi(x - center.x)
            var dz := absi(z - center.y)
            var rim := maxi(dx, dz)
            var base := col + (y << 8)
            var tile := Ids.PLANKS
            if role == Plan.ARENA:
                tile = Ids.BRICKS if dx + dz == 4 else Ids.POLISHED_STONE
            elif role == Plan.TREASURE or role == Plan.KEY:
                tile = Ids.POLISHED_STONE if rim == 1 else Ids.COBBLE
            elif role == Plan.WORKSHOP:
                tile = Ids.BRICKS
            blocks[base] = tile
            for dy in range(1, roof):
                var block := Ids.AIR
                if rim == r:
                    block = Ids.TIMBER if dx == dz or dy == roof - 1 else Ids.COBBLE
                elif dx == r - 1 and dz == dx:
                    if dy == 1:
                        block = Ids.COBBLE
                    elif dy == 2 and (x - center.x) * (z - center.y) > 0:
                        block = Ids.LANTERN
                blocks[base + (dy << 8)] = block
            blocks[base + (roof << 8)] = Ids.TIMBER if dx == 0 or dz == 0 else Ids.COBBLE


## O terreno mantém as passagens transitáveis. O encontro gera os
## portões temporários sobre o piso correspondente, sem editar chunks.
static func _passage(blocks: PackedByteArray, hmap: PackedInt32Array, a: Vector2i, b: Vector2i, y: int, kind: int) -> void:
    var along_x := a.x != b.x
    for i in range(mini(a.x, b.x) if along_x else mini(a.y, b.y),
            (maxi(a.x, b.x) if along_x else maxi(a.y, b.y)) + 1):
        if i < 0 or i >= 16:
            continue
        for side in range(-2, 3):
            var j := (a.y if along_x else a.x) + side
            if j < 0 or j >= 16:
                continue
            var col := i + (j << 4) if along_x else j + (i << 4)
            if y + 4 > hmap[col] - CaveNetwork.ROOF:
                continue
            var base := col + (y << 8)
            blocks[base] = TILES[kind]
            for dy in range(1, 4):
                blocks[base + (dy << 8)] = Ids.TIMBER if absi(side) == 2 else Ids.AIR
            blocks[base + 1024] = Ids.TIMBER
