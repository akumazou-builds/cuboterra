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


# Secções da forja em mm. As duas bordas do perfil delimitam o veio
# central. Os planos de corte convergem para uma aresta de 2 mm.
const AXE := [[-12,257,334,32],[-85,259,339,31],[-117,236,356,30],
    [-128,170,371,29],[-135,106,378,24],[-169,120,381,26],[-211,159,376,21],
    [-239,208,365,11],[-251,275,352,3]]
const PICK := [[0,265,351,39],[81,266,349,34],[139,254,334,30],
    [191,226,303,24],[221,195,264,19],[246,155,206,10],[256,132,141,3]]
const SPADE := [[259,-82,82,27],[275,-105,105,31],[337,-108,108,32],
    [402,-97,97,28],[451,-62,62,17],[487,-25,25,8],[499,-5,5,3]]
const BEVEL := [[0.,-.06],[.15,-.83],[.51,-1.],[.86,-.74],[1.,-.06],
    [1.,.06],[.86,.74],[.51,1.],[.15,.83],[0.,.06]]
const SHADE := [1.15,.85,.97,1.14,.61,1.14,.96,.84,1.15,.58]


static func fittings(kind: int, style: int, wood: int, detailed: bool) -> Array:
    var metal := 209 + style
    var brass := 212 if style>=2 else LINED_LEATHER_TILE
    var parts := [
        [Vector3(.052,.478,.054),Vector3(0,.091,0),wood,Vector2(1.13,1.08)],
        [Vector3(.069,.156,.066),Vector3(0,0,0),LINED_LEATHER_TILE],
        [Vector3(.078,.035,.078),Vector3(0,-.142,0),metal,Vector2(.84,.84)],
        [Vector3(.077,.048,.074),Vector3(0,.226,0),brass,Vector2(1.08,1.1)],
        [Vector3(.092,.116,.095),Vector3(0,.301,0),metal,Vector2(1.09,1.1),false,.76],
        [Vector3(.085,.022,.083),Vector3(0,.368,0),brass],
    ]
    if detailed:
        for i in 5:
            parts.append([Vector3(.074,.017,.071),Vector3(0,-.064+.031*i,0),
                LINED_LEATHER_TILE,Vector2(.98,.98),false,.68,.12])
        for y in [-.095,.091,.189,.247]:
            parts.append([Vector3(.08,.014,.078),Vector3(0,y,0),brass])
        for k in [-1.,1.]:
            parts.append([Vector3(.054,.054,.016),Vector3(0,.302,k*.053),brass,Vector2.ONE,false,1.,PI/4])
            parts.append([Vector3(.033,.033,.014),Vector3(0,.302,k*.066),213 if style==6 else metal,Vector2.ONE,false,1.,PI/4])
    if kind == Blocks.TOOL_AXE:
        parts.append([Vector3(.062,.067,.07),Vector3(.072,.3,0),metal])
        parts.append([Vector3(.037,.095,.086),Vector3(.115,.30,0),metal,Vector2.ONE,false,.79])
        parts.append([Vector3(.016,.097,.088),Vector3(.134,.30,0),metal])
    elif kind == Blocks.TOOL_SHOVEL:
        for side in [-1.,1.]:
            parts.append([Vector3(.028,.089,.041),Vector3(side*.058,-.167,0),metal,Vector2.ONE,false,.81,side*.44])
            parts.append([Vector3(.068,.02,.08),Vector3(side*.084,.268,0),metal])
        parts.append([Vector3(.165,.034,.048),Vector3(0,-.206,0),LINED_LEATHER_TILE])
        parts.append([Vector3(.161,.029,.055),Vector3(0,-.13,0),brass])
    return parts


static func forge(kind: int, style: int, rect: Rect2, v: PackedVector3Array,
        uv: PackedVector2Array, color: PackedColorArray, idx: PackedInt32Array) -> void:
    var profile := AXE
    var width: float = AXE_WIDTH[style]
    if kind == Blocks.TOOL_SHOVEL:
        profile = SPADE
        width = SPADE_WIDTH[style]
    elif kind == Blocks.TOOL_PICKAXE:
        profile = PICK
        width = PICK_WIDTH[style]
    for side in ([-1.,1.] if profile==PICK else [1.]):
        var invert: bool = side>0 and profile==PICK
        for edge in BEVEL.size():
            var start := v.size()
            for i in profile.size():
                var row: Array = profile[i]
                for j in 2:
                    var point: Array = BEVEL[(edge+j)%BEVEL.size()]
                    var h := lerpf(row[1],row[2],point[0])
                    var pos := Vector3(row[0]*side,h,point[1]*row[3])
                    if profile==SPADE:
                        pos = Vector3(h,row[0],pos.z)
                    if profile==AXE and i>=5:
                        pos.x -= (1.-point[0])*(i-5)*7.
                    pos.x *= width
                    v.append(pos*.001)
                    uv.append(rect.position+rect.size*Vector2(float(i)/(profile.size()-1),1.-point[0]))
                    color.append(Color(1,.25,SHADE[edge],0))
                if i>0:
                    var a := start+(i-1)*2
                    if invert:
                        idx.append_array(PackedInt32Array([a,a+3,a+1,a,a+2,a+3]))
                    else:
                        idx.append_array(PackedInt32Array([a,a+1,a+3,a,a+3,a+2]))
        # Fechamento dos dois extremos usando os próprios vértices do bisel.
        var step := profile.size()*2
        var origin := v.size()-BEVEL.size()*step
        for tip in [0,step-2]:
            var a: int = origin+tip
            for i in range(1,BEVEL.size()-1):
                var b: int = a+i*step
                if invert == (tip==0):
                    idx.append_array(PackedInt32Array([a,b+step,b]))
                else:
                    idx.append_array(PackedInt32Array([a,b,b+step]))
