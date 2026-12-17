extends RefCounted
## Escolhe uma arena do piso existente de uma Catedral. Nenhuma escrita,
## geração de chunk, registro persistente ou consulta por quadro.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")

const RADIUS := 4
const MAX_FLOOR_DROP := 15
const HEADROOM := 3
# Primeiro o meio; se ele for uma depressão, só quatro patamares vizinhos.
const OFFSETS := [Vector2i.ZERO, Vector2i(5, 0), Vector2i(0, -5),
    Vector2i(-5, 0), Vector2i(0, 5)]


## Usa VoxelWorld.get_block e exige simulação ativa no quadrado e chegada.
## boss/pedestal/approach são pés em coordenadas mundiais, centrados na célula.
## {} significa indisponível ou inseguro. Repetir apenas em evento de chegada,
## ativação de chunk relevante ou alteração de terreno relevante.
static func resolve(world: Node, cavern: Dictionary) -> Dictionary:
    if world == null or not cavern.get("center") is Vector3i:
        return {}
    var center: Vector3i = cavern.center
    # Todos os cantos dos 5 quadrados e suas três células de chegada ficam
    # dentro do raio da Catedral (ponto mais distante: sqrt(9² + 4²)).
    if int(cavern.get("radius", 0)) < 10 or center.y < 6 or center.y > Chunk.HEIGHT - HEADROOM - 2:
        return {}

    for offset: Vector2i in OFFSETS:
        var pad := Vector2i(center.x, center.z) + offset
        var outward := offset.sign() if offset != Vector2i.ZERO else Vector2i.RIGHT
        var side := Vector2i(-outward.y, outward.x)
        # Na borda, mas fora do eixo da cruz, para o jogador já entrar num quadrante.
        var focus := pad + outward * RADIUS - side * 2
        var approach := focus + outward
        if not _ready(world, pad, approach):
            # Não instalar num ponto alternativo só porque o primeiro ainda
            # está carregando; a seleção precisa ser estável entre visitas.
            return {}

        var foot_y := _floor_y(world, pad, center.y, maxi(1, center.y - MAX_FLOOR_DROP - 1))
        if foot_y < 2:
            continue
        if not _flat_square(world, pad, foot_y):
            continue

        if not _clear_approach(world, approach, side, foot_y):
            continue

        var r := float(RADIUS)
        var width := r * 2.0 + 1.0
        return {
            "boss": _feet(pad, foot_y),
            "pedestal": _feet(focus, foot_y),
            "approach": _feet(approach, foot_y),
            "radius": r,
            "bounds": AABB(Vector3(pad.x - r, foot_y - 0.25, pad.y - r),
                Vector3(width, float(HEADROOM) + 0.75, width)),
        }
    return {}


static func _ready(world: Node, pad: Vector2i, approach: Vector2i) -> bool:
    # Inclui a tira externa de acesso. O retângulo tem até 10×9 blocos,
    # portanto seus quatro cantos representam todos os chunks tocados.
    var r := Vector2i(RADIUS, RADIUS)
    var low := (pad - r).min(approach)
    var high := (pad + r).max(approach)
    for chunk_z in range(low.y >> 4, (high.y >> 4) + 1):
        for chunk_x in range(low.x >> 4, (high.x >> 4) + 1):
            if not world.is_simulation_active(chunk_x << 4, chunk_z << 4):
                return false
    return true


static func _floor_y(world: Node, p: Vector2i, top: int, bottom: int) -> int:
    for y in range(top, bottom - 1, -1):
        var id: int = world.get_block(p.x, y, p.y)
        if id == Ids.AIR:
            continue
        # O primeiro obstáculo manda: sem atravessar água, cascalho, obra
        # ou coluna desconhecida para achar uma pedra mais abaixo.
        if y == top or not _firm(id):
            return -1
        return y + 1
    return -1


static func _flat_square(world: Node, pad: Vector2i, feet_y: int) -> bool:
    # Piso contínuo e perfeitamente plano: a cruz e os quatro quadrantes
    # compartilham altura; nenhuma queda, salto, túnel estreito ou parede.
    for z in range(pad.y - RADIUS, pad.y + RADIUS + 1):
        for x in range(pad.x - RADIUS, pad.x + RADIUS + 1):
            if not _flat_column(world, x, z, feet_y):
                return false
    return true


static func _clear_approach(world: Node, p: Vector2i, side: Vector2i, feet_y: int) -> bool:
    # Três entradas externas no mesmo nível evitam exigir salto até o foco.
    for i in range(-1, 2):
        var cell := p + side * i
        if not _flat_column(world, cell.x, cell.y, feet_y):
            return false
    return true


static func _flat_column(world: Node, x: int, z: int, feet_y: int) -> bool:
    if not _firm(world.get_block(x, feet_y - 1, z)):
        return false
    for dy in HEADROOM:
        if world.get_block(x, feet_y + dy, z) != Ids.AIR:
            return false
    return true


static func _firm(id: int) -> bool:
    return id in Anchor.NATURAL_FLOORS and id not in [Ids.SAND, Ids.GRAVEL]


static func _feet(p: Vector2i, y: int) -> Vector3:
    return Vector3(p.x + 0.5, y, p.y + 0.5)
