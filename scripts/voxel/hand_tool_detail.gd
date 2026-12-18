extends RefCounted
## Perfis originais das ferramentas volumétricas. Trabalha na montagem já
## usada em primeira/terceira pessoa e no item largado; não muda pivô nem física.

const Blocks = preload("res://scripts/voxel/block_database.gd")
const LINED_LEATHER_TILE := 216
const IRON_EDGE_TILE := 211

## Mesma ordem dos sete materiais da lâmina: madeira, pedra, ferro, ouro,
## diamante, tulameenita e deborita. Interpretações leves da largura da cabeça.
const AXE_WIDTH := [0.88, 1.08, 1.00, 0.94, 0.96, 1.04, 1.10]
const PICK_WIDTH := [0.90, 1.04, 0.97, 0.95, 1.02, 1.06, 1.10]
const SPADE_WIDTH := [0.93, 1.08, 1.00, 0.92, 0.97, 1.04, 1.10]


static func polish(parts: Array, kind: int, style: int, head_tile: int) -> void:
    if parts.size() < 3:
        return
    var metal := clampi(style, 0, 6)
    var factor := 1.0
    var collar_height := 0.0
    match kind:
        Blocks.TOOL_AXE:
            factor = AXE_WIDTH[metal]
            collar_height = .221
        Blocks.TOOL_PICKAXE:
            factor = PICK_WIDTH[metal]
            collar_height = .242
        Blocks.TOOL_SHOVEL:
            factor = SPADE_WIDTH[metal]
            collar_height = .256
        Blocks.TOOL_SWORD:
            # Os sete perfis de lâmina existentes são preservados.
            collar_height = .106
        _:
            return
    if kind != Blocks.TOOL_SWORD:
        # As peças da cabeça começam depois do cabo e seu contrapeso. Escalar
        # largura e deslocamento juntos conserva a união nos dentes/na lâmina.
        for i in range(2, parts.size()):
            var piece: Array = parts[i]
            var size: Vector3 = piece[0]
            var center: Vector3 = piece[1]
            size.x *= factor
            center.x *= factor
            piece[0] = size
            piece[1] = center
    # A origem ainda está no punho; os dois aros deixam a pegada aparente sem
    # aumentar o comprimento. A ponteira de montagem fica junto à cabeça.
    parts.append([Vector3(.073, .023, .068), Vector3(0, -.071, 0), LINED_LEATHER_TILE])
    parts.append([Vector3(.073, .023, .068), Vector3(0, .064, 0), LINED_LEATHER_TILE])
    var collar_tile := head_tile if metal != 0 else IRON_EDGE_TILE
    var collar_size := Vector3(.081, .052, .077) if kind != Blocks.TOOL_SWORD else Vector3(.081, .023, .077)
    parts.append([collar_size, Vector3(0, collar_height, 0), collar_tile])
