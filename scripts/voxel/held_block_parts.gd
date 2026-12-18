extends RefCounted
## Miniaturas das peças colocáveis; só a geometria carregada na mão.
const Ids = preload("res://scripts/core/ids.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")


static func boat(id: int) -> Array:
    var wood := Atlas.PLANKS if id == Ids.BOAT else 296 + id - Ids.BOATS
    var dark := Atlas.WOOD_BLOCK if id == Ids.BOAT else wood
    var parts: Array = []
    # Borda aberta, proa/popa em degraus e quilha central. As amarras deixam
    # os remos recolhidos; a miniatura não interfere no barco colocado.
    parts.append(_boat_part(Vector3(.318,.039,.356), Vector3(0,-.045,0), wood, .79))
    parts.append(_boat_part(Vector3(.157,.029,.494), Vector3(0,-.057,0), wood, .69))
    for side: float in [-1.0, 1.0]:
        parts.append(_boat_part(Vector3(.042,.107,.352), Vector3(side*.155,.010,0), wood, .89))
        parts.append(_boat_part(Vector3(.051,.029,.332), Vector3(side*.163,.071,0), wood))
        for tip: float in [-1.0, 1.0]:
            parts.append(_boat_part(Vector3(.048,.105,.067),Vector3(side*.134,.016,tip*.191),wood,.93))
            parts.append(_boat_part(Vector3(.051,.109,.051),Vector3(side*.103,.019,tip*.229),wood,.96))
        parts.append(_boat_part(Vector3(.259,.031,.067),Vector3(0,.031,side*.092),dark,.79))
        parts.append(_boat_part(Vector3(.143,.105,.046),Vector3(0,.024,side*.253),wood,.93))
        parts.append(_boat_part(Vector3(.127,.032,.046),Vector3(0,.084,side*.250),wood))
        parts.append(_boat_part(Vector3(.019,.019,.303),Vector3(side*.125,.096,-side*.030),wood,.96))
        parts.append(_boat_part(Vector3(.043,.020,.067),Vector3(side*.125,.095,-side*.213),dark,.88))
        for z: float in [-.097,.097]:
            parts.append(_boat_part(Vector3(.025,.028,.023),Vector3(side*.125,.095,z),216,.87))
    return parts


static func _boat_part(size: Vector3, at: Vector3, tile: int, shade := 1.0) -> Array:
    return [size, at, tile, Vector2.ONE, false, shade]


static func layout(id: int) -> Array:
    var shape := Blocks.shape_of(id)
    if shape not in [Blocks.SHAPE_DETAIL, Blocks.SHAPE_LAYER]:
        return []
    var tex := Blocks.tile_for_face(id, 0)
    var pieces: Array = []
    if Ids.is_stair(id):
        pieces.append([AABB(Vector3.ZERO,Vector3(1,.50,1)),tex])
        var direction := Ids.stair_direction(id)
        var top := Vector3(.5,.5,1) if direction.x != 0 else Vector3(1,.5,.5)
        pieces.append([AABB(Vector3(maxi(0,direction.x)*.5,.5,maxi(0,direction.z)*.5),top),tex])
    elif id >= Ids.PILLARS and id < Ids.RAILS:
        pieces = [[AABB(Vector3(.05,0,.05),Vector3(.9,.15,.9)),tex],
            [AABB(Vector3(.17,.15,.17),Vector3(.66,.7,.66)),tex],
            [AABB(Vector3(.05,.85,.05),Vector3(.9,.15,.9)),tex]]
    elif id == Ids.FENCE or (id >= Ids.RAILS and id < Ids.FLOORS):
        for x: float in [.15,.75]:
            pieces.append([AABB(Vector3(x,0,.39),Vector3(.16,1,.22)),tex])
        for y: float in [.30,.74]:
            pieces.append([AABB(Vector3(.19,y,.43),Vector3(.65,.13,.14)),tex])
    else:
        match id:
            Ids.TABLE, Ids.CHAIR, Ids.BENCH:
                var level := .84 if id == Ids.TABLE else .5
                var inset := .16 if id == Ids.CHAIR else .04
                var depth := .18 if id == Ids.BENCH else inset
                pieces.append([AABB(Vector3(inset,level-.15,depth),Vector3(1-2*inset,.15,1-2*depth)),tex])
                for x: float in [inset+.04,.84-inset]:
                    for z: float in [depth+.04,.84-depth]:
                        pieces.append([AABB(Vector3(x,0,z),Vector3(.12,level-.15,.12)),tex])
                if id == Ids.CHAIR:
                    pieces.append([AABB(Vector3(.16,.49,.16),Vector3(.68,.51,.12)),tex])
            Ids.BED:
                pieces = [[AABB(Vector3(.06,.10,.03),Vector3(.88,.11,.94)),Atlas.PLANKS],
                    [AABB(Vector3(.06,0,.01),Vector3(.88,.5,.09)),Atlas.PLANKS],
                    [AABB(Vector3(.08,.21,.08),Vector3(.84,.18,.87)),tex],
                    [AABB(Vector3(.18,.39,.11),Vector3(.64,.10,.21)),Atlas.SNOW]]
            Ids.LANTERN:
                pieces = [[AABB(Vector3(.27,.08,.27),Vector3(.46,.6,.46)),tex],
                    [AABB(Vector3(.2,0,.2),Vector3(.6,.1,.6)),216],
                    [AABB(Vector3(.20,.68,.20),Vector3(.6,.11,.6)),216],
                    [AABB(Vector3(.43,.79,.43),Vector3(.14,.2,.14)),216]]
            Ids.POT:
                pieces = [[AABB(Vector3(.30,0,.30),Vector3(.40,.37,.40)),tex],
                    [AABB(Vector3(.25,.37,.25),Vector3(.50,.12,.50)),tex]]
            Ids.SIGN:
                pieces = [[AABB(Vector3(.44,0,.44),Vector3(.12,.45,.12)),Atlas.PLANKS],
                    [AABB(Vector3(0,.45,.43),Vector3(1,.54,.14)),tex]]
            _:
                pieces.append([Blocks.selection_box(id),tex])
    var bounds: AABB = pieces[0][0]
    for entry: Array in pieces:
        bounds = bounds.merge(entry[0])
    var out: Array = []
    for entry: Array in pieces:
        var box: AABB = entry[0]
        var relative := box.get_center() - bounds.get_center()
        out.append([box.size * .34, relative * .34, entry[1]])
    return out
