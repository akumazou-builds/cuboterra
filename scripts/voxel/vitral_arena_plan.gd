extends RefCounted
## Escolhe uma arena do piso existente de uma Catedral. Nenhuma escrita,
## geração de chunk, registro persistente ou consulta por quadro.
const Ground = preload("res://scripts/voxel/arena_ground.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const RADIUS := 4
const MAX_FLOOR_DROP := 15
const HEADROOM := Ground.HEADROOM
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

    var extent := Vector2i(RADIUS, RADIUS)
    for offset: Vector2i in OFFSETS:
        var pad := Vector2i(center.x, center.z) + offset
        var outward := offset.sign() if offset != Vector2i.ZERO else Vector2i.RIGHT
        var side := Vector2i(-outward.y, outward.x)
        # Na borda, mas fora do eixo da cruz, para o jogador já entrar num quadrante.
        var focus := pad + outward * RADIUS - side * 2
        var approach := focus + outward
        var low := pad - extent
        var high := pad + extent
        if not Ground.chunks_active(world, low.min(approach), high.max(approach)):
            # Não instalar num ponto alternativo só porque o primeiro ainda
            # está carregando; a seleção precisa ser estável entre visitas.
            return {}

        var foot_y := Ground.floor_y(world, pad, center.y, maxi(1, center.y - MAX_FLOOR_DROP - 1))
        if foot_y < 2:
            continue
        if not Ground.flat(world, low, high, foot_y):
            continue

        if not _clear_approach(world, approach, side, foot_y):
            continue

        var r := float(RADIUS)
        var width := r * 2.0 + 1.0
        return {
            "boss": Ground.feet(pad, foot_y),
            "pedestal": Ground.feet(focus, foot_y),
            "approach": Ground.feet(approach, foot_y),
            "radius": r,
            "bounds": AABB(Vector3(pad.x - r, foot_y - 0.25, pad.y - r),
                Vector3(width, float(HEADROOM) + 0.75, width)),
        }
    return {}


static func _clear_approach(world: Node, p: Vector2i, side: Vector2i, feet_y: int) -> bool:
    # Três entradas externas no mesmo nível evitam exigir salto até o foco.
    for i in range(-1, 2):
        var cell := p + side * i
        if not Ground.dry(world, cell, feet_y):
            return false
    return true
