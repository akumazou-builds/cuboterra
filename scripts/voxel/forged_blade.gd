extends RefCounted
## A mesma pegada para os sete materiais. Gumes e canal usam UV contínua da base à ponta.
const WIDTH := [.089,.126,.093,.109,.115,.123,.146]
const LENGTH := [.355,.386,.485,.474,.533,.50,.534]
const PROFILES := [
    [1.,1.,.93,.89,.78,.57,.04],
    [1.,.91,1.,.88,.79,.54,.04],
    [1.,.92,.90,.85,.74,.54,.03],
    [.77,.8,.88,.98,1.04,.7,.03],
    [.76,.82,1.,1.07,.88,.53,.03],
    [1.16,.99,.76,.7,.64,.55,.02],
    [.98,1.22,.77,.96,.94,.55,.02]
]
const LEVEL := [0.,.1,.21,.51,.75,.9,1.]
const SECTION := [Vector2(-1,0),Vector2(-.64,-.88),Vector2(-.15,-1),Vector2(0,-.58),
    Vector2(.15,-1),Vector2(.64,-.88),Vector2(1,0),Vector2(.64,.88),
    Vector2(.15,1),Vector2(0,.58),Vector2(-.15,1),Vector2(-.64,.88)]
const SHADE := [1.13,.89,.49,.68,.95,1.06,1.12,.85,.55,.67,.97,1.14]


static func hilt(style: int,wood: int) -> Array:
    var plate := 212 if style>=2 else 209+style
    var metal := 209+style
    var span: float = [.166,.193,.236,.226,.232,.278,.302][style]
    var parts := [
        [Vector3(.051,.234,.056),Vector3.ZERO,wood],
        [Vector3(.08,.065,.076),Vector3(0,-.14,0),plate,Vector2(.64,.76)],
        [Vector3(.06,.023,.057),Vector3(0,-.178,0),metal],
        [Vector3(span,.033,.075),Vector3(0,.126,0),plate,Vector2(.93,.78)],
        [Vector3(.088,.083,.094),Vector3(0,.127,0),metal,Vector2(.70,.81)]]
    for j in 7:
        parts.append([Vector3(.059,.022,.062),Vector3(0,-.09+j*.029,0),216])
    for side in [-1,1]:
        for j in 3:
            var offset := float(j)*.017
            if style==3 and side<0:
                offset = -float(j)*.044
            parts.append([Vector3(.045,.039,.064),Vector3(side*(span*.5-.033+j*.017),.124+offset,0),plate if j<2 else metal])
        parts.append([Vector3(.038,.045,.019),Vector3(0,.126,side*.049),plate])
        if style==6:
            parts.append([Vector3(.032,.092,.052),Vector3(side*.09,.178,0),metal,Vector2(.11,.4)])
    return parts


static func append_blade(style: int, rect: Rect2, vertices: PackedVector3Array, uvs: PackedVector2Array,
        colors: PackedColorArray, indices: PackedInt32Array) -> void:
    var tips := PackedInt32Array()
    for edge in SECTION.size():
        var start := vertices.size()
        for i in LEVEL.size():
            var t: float = LEVEL[i]
            var width: float = WIDTH[style]*PROFILES[style][i]*.5
            var bend := .076*t*t if style==3 else 0.
            for d in 2:
                var q: Vector2 = SECTION[(edge+d)%SECTION.size()]
                vertices.append(Vector3(q.x*width+bend,.145+t*LENGTH[style],q.y*.023*(1.-.94*t*t*t)))
                colors.append(Color(1,.25,SHADE[edge],0))
                uvs.append(rect.position+rect.size*Vector2(q.x*.49+.5,1.-t))
            if i==LEVEL.size()-1:
                tips.append(vertices.size()-2)
            if i>0:
                var a := start+(i-1)*2
                indices.append_array(PackedInt32Array([a,a+1,a+3,a,a+3,a+2]))
    # A última seção tem 2 a 4% da largura para não gerar triângulos degenerados.
    for i in range(1,SECTION.size()-1):
        indices.append_array(PackedInt32Array([tips[0],tips[i],tips[i+1]]))
