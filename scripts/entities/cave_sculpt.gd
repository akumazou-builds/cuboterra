extends RefCounted
## Peças rígidas em unidades de bloco. Cada pivô recebe uma única malha indexada.
const Surface = preload("res://scripts/entities/boss_surface.gd")
const DARK := "211c2d"
const GOLD := "f5b74b"
const LIGHT := "fff1bb"
const IRON := "52627a"
const RIM := "9eafba"
const COPPER := "c56a38"
const MOSS := "528a42"
const AQUA := "50e2ce"
const FIRE := "ff5a24"
const SIDES := [-1.,1.]
var parts: Array[ArrayMesh] = []
var mat := StandardMaterial3D.new()
var batch: SurfaceTool


static var _skin: ImageTexture
static var _density := 0
var _family := ""
var _tile := 0


static func select_density(pixels: int) -> void:
    if _density == pixels:
        return
    var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/guardian_textures.json"))
    var image := Image.new()
    if image.load_png_from_buffer(Marshalls.base64_to_raw(sheets[str(pixels)])) != OK:
        push_error("Falha ao abrir os materiais dos guardiões.")
        return
    if _skin == null:
        _skin = ImageTexture.create_from_image(image)
    else:
        _skin.set_image(image)
    _density = pixels


func _finish_for(ink: String, w: float, h: float, d: float) -> int:
    if maxf(w,h)<.156 or ink in [LIGHT,AQUA,"fff787","ffdc99"]:
        return 0
    if minf(maxf(w,d),h)<.083:
        return 15
    if ink == GOLD:
        return 3
    match _family:
        "brota":
            if ink in ["613731","a26a3a","905333"]:
                return 5
            return 7 if ink in ["dd3559","903341","eb5842","ff8950"] else 6
        "vitral":
            return 1 if ink in [DARK,"24233d","1d203e"] else 4
        "baron":
            return 13 if ink in ["19273f","20334e","1b3148","143d51"] else 8
        "ardelume":
            return 11 if ink in ["38233b","502239","472238"] else 9
        "odran":
            return 14 if ink=="5f4886" else 10
    if ink in [IRON,"344055","3c465e","a24d32","884634","be6036"]:
        return 2
    return 12 if ink in ["302637","6b4435"] else 1


func _vertex(p: Vector3,u: float,v: float) -> void:
    var uv := Vector2(_tile%4,_tile>>2) + Vector2(.032+.936*u,.032+.936*v)
    batch.set_uv(uv*.25)
    batch.add_vertex(p)


func _face(u: Vector3,v: Vector3,t: Vector3,tint: Color) -> void:
    batch.set_color(tint)
    batch.set_normal(t.cross(v-u).normalized())
    _vertex(u-t,0,1)
    _vertex(v-t,1,1)
    _vertex(v+t,1,0)
    _vertex(u-t,0,1)
    _vertex(v+t,1,0)
    _vertex(u+t,0,0)


func _lid(p: Vector3,u: Vector3,v: Vector3,basis: Basis,w: float,d: float,tint: Color) -> void:
    batch.set_color(tint)
    batch.set_normal((v-p).cross(u-p).normalized())
    _vertex(p,.5,.5)
    _vertex(u,.5+(u-p).dot(basis.x)/w,.5+(u-p).dot(basis.z)/d)
    _vertex(v,.5+(v-p).dot(basis.x)/w,.5+(v-p).dot(basis.z)/d)


func _init() -> void:
    select_density(preload("res://scripts/voxel/texture_atlas.gd").display_size)
    mat.albedo_texture = _skin
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    mat.roughness = .82
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    batch = Surface.triangles(mat)


func cut() -> void:
    batch.index()
    parts.append(batch.commit())
    batch = Surface.triangles(mat)


func block(x: float,y: float,z: float,w: float,h: float,d: float,ink: String,
        roll := 0., pitch := 0., yaw := 0.) -> void:
    var tint := Color(ink)
    var tile := _finish_for(ink,w,h,d)
    if tile != 0:
        tint = tint.lightened(.085)
    var basis := Basis.from_euler(Vector3(pitch,yaw,roll))
    var p := Vector3(x,y,z)
    var bevel := minf(minf(w,d)*.18,.058)
    var a := w*.5
    var b := d*.5
    var t := basis.y*(h*.5)
    var rim := PackedVector3Array()
    for q: Vector2 in [Vector2(-a+bevel,-b),Vector2(a-bevel,-b),Vector2(a,-b+bevel),
            Vector2(a,b-bevel),Vector2(a-bevel,b),Vector2(-a+bevel,b),Vector2(-a,b-bevel),Vector2(-a,-b+bevel)]:
        rim.append(p+basis.x*q.x+basis.z*q.y)
    for i in 8:
        var u := rim[i]
        var v := rim[(i+1)%8]
        var shade := tint.lightened(.09) if i%2==1 else tint
        _tile = 0 if i%2 else tile
        _face(u,v,t,shade)
        _tile = tile
        _lid(p+t,u+t,v+t,basis,w,d,tint.lightened(.07))
        _lid(p-t,v-t,u-t,basis,w,d,tint.darkened(.18))


func jewel(x: float,y: float,z: float,r: float,ink: String) -> void:
    block(x,y,z,r*1.3,r*1.3,r*.45,DARK,PI/4)
    block(x,y,z-r*.19,r*1.12,r*1.12,r*.35,GOLD,PI/4)
    block(x,y,z-r*.39,r*.87,r*.87,r*.31,ink,PI/4)
    block(x-r*.11,y+r*.15,z-r*.57,r*.27,r*.27,r*.09,LIGHT,PI/4)


func eyes(y: float,z: float,spread: float,ink: String,scale := 1.) -> void:
    for side in SIDES:
        block(side*spread,y,z,.215*scale,.125*scale,.07,DARK,side*.16)
        block(side*spread,y-.005,z-.038,.143*scale,.052*scale,.04,ink,side*.16)
        block(side*spread,y-.004,z-.061,.051*scale,.052*scale,.022,LIGHT)


func brota() -> void:
    _family = "brota"
    # Orquídea carnívora em tronco de salgueiro, raízes em espiral.
    for i in 8:
        var a := i*PI/4
        block(sin(a)*.41,.13,cos(a)*.41,.23,.24,.72,"613731",0.,-.2,a)
        block(sin(a)*.68,.095,cos(a)*.68,.16,.16,.32,"a26a3a",0.,.24,a)
    block(0,.26,0,.72,.43,.67,"384c2b")
    cut()
    for j in 5:
        block(.065*sin(j*1.7),.16+j*.208,0,.57-.05*j,.33,.47,"45602f" if j%2 else "628b36",.14*cos(j*1.7))
        for s in SIDES:
            block(.24*s,.27+j*.19,.04,.11,.34,.29,"9bca44",-.87*s)
    cut()
    block(0,0,0,1.04,.55,.77,"903341")
    block(0,.11,-.035,.94,.35,.87,"eb5842")
    block(0,-.06,-.415,.87,.24,.21,"3b192b")
    block(0,-.205,-.403,.88,.115,.23,"ff8950")
    for j in 6:
        block((j-2.5)*.128,-.039,-.535,.072,.115+.082*(1 if j in [0,5] else 0),.069,"ffe5ad",0.,.18)
    eyes(.153,-.48,.21,"bfff58")
    for s in SIDES:
        block(s*.477,.075,-.19,.18,.16,.42,"ffb735",s*.19)
        block(s*.47,-.21,.08,.53,.13,.41,MOSS,s*.41)
    cut()
    for j in 4:
        block(0,.08+j*.13,-.13-j*.134,.48-.065*j,.2,.36,"ffb630" if j==3 else "dd3559",0.,.62)
        block(0,.12+j*.13,-.29-j*.134,.117,.18,.11,"ffa34a",0.,.62)
    cut()
    for j in 4:
        block(0,.09*j,-.31-j*.18,.51-.09*j,.13,.39,"6ab63a" if j%2 else MOSS,0.,.34)
        block(0,.064+.09*j,-.36-j*.18,.071,.055,.32,"b4e257",0.,.34)
    cut()
    for j in 4:
        block(.045*j,.1*sin(j),-.23*j,.24-.035*j,.18,.32,"905333")
    cut()


func vitral() -> void:
    _family = "vitral"
    # Guardião flutuante com rosácea e duas asas de vidro em arco ogival.
    for s in SIDES:
        for i in 3:
            block(s*(.09+.10*i),.31+i*.12,.02,.14,.42+.1*i,.24,"47366f" if i%2 else "244877",s*.21)
            block(s*(.13+.10*i),.123+i*.07,0,.096,.105,.19,AQUA,PI/4)
    cut()
    block(0,.28,0,.68,.81,.54,"24233d")
    for s in SIDES:
        for j in 3:
            block(s*(.18+j*.081),.105+.185*j,-.254,.17,.43,.13,["4c6ac1","2aa7cd","66dfc8"][j],s*.53)
        block(s*.37,.45,0,.068,.7,.22,GOLD,s*.35)
    block(0,.024,-.31,.14,.14,.08,"a475fa",PI/4)
    cut()
    block(0,.116,0,.58,.46,.53,"1d203e")
    eyes(.105,-.28,.121,"65fffc",.84)
    for s in SIDES:
        block(s*.24,.22,-.18,.09,.48,.16,GOLD,-s*.24)
        block(s*.195,.006,-.25,.055,.37,.07,"47b1d8",s*.18)
        block(s*.165,.32,-.07,.185,.41,.22,"9267f7",-s*.35)
        block(s*.16,.11,-.31,.279,.043,.055,LIGHT,s*.28)
    block(0,.32,-.19,.35,.35,.2,"704bd5",PI/4)
    cut()
    jewel(0,0,-.065,.245,"ea579e")
    cut()
    for j in 4:
        var x := .1+j*.154
        var h := 1.16-j*.161
        block(x,.128+j*.069,0,.18,h,.165,DARK,-.2)
        for n in 3:
            block(x+.06*(n-1),.128+j*.069+(n-1)*h*.29,-.083,.125,h*.252,.07,["7351c9","db60ae","4ccedd"][(n+j)%3],-.2)
        block(x+.092,.12+j*.069+h*.55,0,.156,.156,.18,GOLD,PI/4)
    cut()


func baron() -> void:
    _family = "baron"
    # Caranguejo do cais. A base tem patas curtas e as comportas viram pinças.
    for s in SIDES:
        for j in 3:
            var z := .31*(j-1)
            block(s*.464,.369,z,.59,.173,.19,"206778",s*.19)
            block(s*.717,.226,z,.151,.495,.19,"308b8a",s*.29)
            block(s*.772,.073,z,.128,.14,.18,COPPER)
    cut()
    block(0,.47,0,1.24,.74,.84,"143d51")
    block(0,.68,.025,1.36,.45,.9,"247887")
    block(0,.896,.02,1.22,.078,.93,"56bdb2")
    for s in SIDES:
        for j in 3:
            block(s*(.37+j*.11),.31+j*.093,-.42,.111,.359,.113,"8edabc",s*.27)
        block(s*.47,.96,-.12,.21,.5,.21,"113747",s*-.24)
        block(s*.527,1.177,-.188,.283,.231,.239,DARK)
        block(s*.527,1.178,-.313,.15,.157,.056,"f7ea67")
        block(s*.52,1.178,-.352,.056,.114,.035,DARK)
    cut()
    block(0,.023,.014,1.31,.121,.698,"19273f")
    block(0,.21,.036,.77,.346,.57,"20334e")
    for s in SIDES:
        block(s*.42,.131,-.22,.55,.245,.21,"1b3148",s*.36)
        block(s*.43,.251,-.238,.56,.046,.224,GOLD,s*.36)
    jewel(0,.211,-.315,.16,AQUA)
    cut()
    for j in 8:
        var a := j*PI/4
        block(.233*sin(a),.233*cos(a),-.185,.202,.069,.073,COPPER,-a)
        block(.279*sin(a),.279*cos(a),-.185,.059,.158,.07,GOLD,-a)
    jewel(0,0,-.22,.131,"27c5d5")
    cut()
    block(-.167,.201,-.11,.44,.343,.39,"a43a2e",-.37)
    block(-.31,.42,-.23,.179,.53,.263,"f16636",.15)
    block(-.214,.663,-.23,.245,.119,.245,"ff9754",-.33)
    block(-.016,.362,-.255,.138,.314,.21,"f6853e",-.25)
    block(-.17,.175,-.319,.256,.074,.056,"ffba58")
    cut()


func ferrum() -> void:
    _family = "ferrum"
    # Cavaleiro de forja. Escudos ligados por dobradiças externas, núcleo recuado.
    for s in SIDES:
        block(s*.3,.211,0,.38,.421,.51,IRON)
        block(s*.31,.101,-.112,.43,.186,.65,DARK)
        block(s*.314,.242,-.297,.39,.177,.22,"8491a6")
        block(s*.318,.153,-.418,.376,.06,.04,COPPER)
    cut()
    block(0,.528,0,1.04,1.05,.645,"293141")
    block(0,.183,-.014,1.088,.175,.689,"6b4435")
    block(0,.214,-.383,.316,.184,.082,GOLD)
    for s in SIDES:
        block(s*.454,.632,0,.165,.826,.742,IRON)
        block(s*.34,1.048,.03,.43,.193,.657,"80909d",s*.147)
        for j in 3:
            block(s*.402,.41+.25*j,-.413,.108,.109,.098,COPPER)
    cut()
    block(0,.201,0,.664,.52,.572,IRON)
    block(0,.418,0,.506,.163,.501,RIM)
    block(0,.196,-.288,.712,.19,.124,DARK)
    eyes(.196,-.338,.14,FIRE,1.05)
    block(0,.017,-.292,.497,.225,.15,"344356")
    for i in range(-2,3):
        block(i*.087,.011,-.375,.042,.151,.051,RIM)
    for s in SIDES:
        block(s*.427,.354,.019,.19,.528,.225,"ad5c35",s*-.48)
        block(s*.563,.625,.022,.142,.256,.156,GOLD,-s*.15)
        block(s*.205,.323,-.327,.451,.08,.092,"ba7340",s*.195)
    cut()
    block(0,0,0,.544,.558,.12,"4f251f")
    jewel(0,0,-.05,.295,FIRE)
    block(0,0,-.226,.128,.128,.057,LIGHT,PI/4)
    cut()
    block(0,-.145,0,.389,.82,.467,"344055")
    block(0,.224,0,.644,.369,.722,IRON)
    block(0,.408,0,.547,.103,.611,RIM)
    block(0,.107,0,.669,.09,.743,GOLD)
    block(0,-.582,-.158,.491,.486,.626,"3c465e")
    for j in range(-1,2):
        block(j*.148,-.579,-.49,.117,.34,.129,RIM)
        block(j*.148,-.56,-.56,.064,.106,.037,COPPER)
    cut()
    block(.211,.27,-.04,.43,.68,.14,IRON)
    block(.205,.288,-.121,.338,.548,.086,"374255")
    for y in [.051,.5]:
        block(.218,y,-.178,.396,.075,.057,"df8a46")
    for j in 3:
        block(.183,.196+j*.092,-.186,.211,.046,.044,RIM,.25)
    block(.39,.26,-.171,.059,.641,.095,GOLD)
    cut()


func ardelume() -> void:
    _family = "ardelume"
    # Salamandra de obsidiana. Guélras incandescentes, duas barbatanas e cauda de brasa.
    block(0,.278,0,.27,.489,.356,"472238",0.,-.23)
    block(0,.12,-.089,.301,.207,.371,"822f37")
    for j in range(-1,2):
        block(j*.101,.057,-.29,.068,.103,.167,"ffbc6f",0.,-.2)
    cut()
    block(0,.14,0,.923,.544,1.13,"38233b")
    block(0,-.047,-.08,.873,.216,1.02,"9c3932")
    for j in 5:
        block(0,.371,.405-.209*j,.86-j*.055,.13,.177,"77323b",0.,.22)
        block(0,.451,.401-.209*j,.32,.052,.091,FIRE)
        for s in SIDES:
            block(s*.46,.14,.405-.21*j,.133,.18,.125,"ff8432",0.,.33)
    cut()
    block(0,.138,-.169,.88,.422,.659,"502239")
    block(0,.04,-.474,.629,.198,.39,"9e3734")
    for s in SIDES:
        for j in 3:
            block(s*(.47+.081*j),.027+.087*j,-.084+j*.077,.151,.482,.174,["d3411d","fa7521","ffbc41"][j],s*(-.96+.25*j),.31)
        block(s*.282,.43,.046,.15,.452,.163,"d98350",-.46*s,.62)
        block(s*.382,.588,.187,.097,.231,.106,LIGHT,-.43*s,.64)
        block(s*.174,.12,-.666,.104,.061,.046,DARK)
        block(s*.3,.317,-.406,.361,.116,.225,"c94a2e",s*.22)
    eyes(.2,-.502,.289,"ffbf33",1.13)
    cut()
    block(0,-.048,-.235,.60,.185,.696,"9e382b")
    block(0,.041,-.289,.503,.077,.583,"ff6c19")
    for j in range(-2,3):
        block(j*.114,.081,-.519,.057,.135,.064,"ffdc99")
    cut()
    block(0,.04,.274,.462,.377,.683,"60283c")
    for j in 3:
        block(0,.235,.136+j*.181,.237,.222,.108,"f46224",0.,.5)
    cut()
    block(0,0,.26,.211,.216,.64,"7b2a34")
    block(0,.068,.51,.241,.297,.254,FIRE,PI/4)
    block(0,.234,.569,.147,.264,.155,"ffd254",0.,.38)
    cut()
    for j in 4:
        block(-.088-.049*j,.144,.379-.23*j,.123,.363+.1*j,.17,"bd3220",.38,.52)
        block(-.125-.054*j,.293+.05*j,.463-.23*j,.099,.157,.145,"ff9520",.38,.52)
    cut()


func odran() -> void:
    _family = "odran"
    # Rei espectral do Jardim. A coroa alta flutua sobre o capuz e o manto se divide em fitas.
    for j in range(-3,4):
        block(j*.158,.367+.036*(j%2),.147,.205,.63-.065*absf(j),.398,"39224b",-.059*j)
        block(j*.161,.085+.038*absf(j),.096,.118,.168,.137,"2a9997",PI/4)
    cut()
    block(0,.565,.05,.835,1.094,.576,"1e1831")
    block(0,.921,.066,1.17,.298,.572,"492e67")
    for s in SIDES:
        block(s*.368,.493,-.19,.203,1.08,.226,"47356e",s*.154)
        block(s*.268,.48,-.323,.069,.991,.084,GOLD,s*.148)
        block(s*.423,.891,.176,.15,.79,.132,"cf8e34",s*.61)
        block(s*.486,.749,.209,.12,.761,.103,"733977",s*.89)
    cut()
    block(0,.135,0,.627,.623,.526,"38234c")
    block(0,.116,-.269,.497,.454,.146,"100f21")
    eyes(.124,-.344,.11,AQUA,.83)
    block(0,.396,-.102,.654,.114,.59,GOLD)
    for j in range(-2,3):
        var y := .536+.072*absf(j)
        block(j*.14,y,-.293,.097,.18+absf(j)*.055,.121,"ffcd58",-.12*j)
        block(j*.148,y+.123+.03*absf(j),-.292,.083,.083,.102,LIGHT,PI/4)
    for s in SIDES:
        block(s*.297,.099,-.29,.093,.603,.13,"ca843a",s*.097)
        block(s*.312,-.218,-.287,.093,.149,.094,AQUA,PI/4)
        block(s*.19,.304,-.376,.393,.052,.058,"fdc658",s*.24)
    jewel(0,.413,-.404,.096,"46ddc7")
    cut()
    for j in 6:
        var a := j*TAU/6.
        jewel(.201*sin(a),.201*cos(a),-.042,.084,["ed7736","87c647","c680ff","43c4dc","dc7353","ffbc38"][j])
    jewel(0,0,-.059,.112,AQUA)
    cut()
    block(0,-.169,0,.263,.637,.311,"331c4d")
    block(0,.19,0,.41,.34,.513,"5f4886",PI/4)
    block(0,.377,0,.14,.287,.172,GOLD)
    block(0,-.399,-.078,.288,.122,.364,GOLD)
    block(0,-.589,-.133,.22,.273,.236,"3d888a")
    for j in range(-1,2):
        block(.078*j,-.729,-.243,.049,.171,.071,"76ffdc")
    cut()
    block(.063,.059,.016,.287,1.039,.113,"572d72",.138)
    block(.201,.068,-.04,.062,1.04,.079,"cb8746",.138)
    jewel(.114,-.289,-.052,.085,AQUA)
    cut()


func drill() -> void:
    _family = "drill"
    # Tatuzão de mina. Oito faixas de chapa se fecham sobre uma caldeira rebitada.
    block(0,-.045,0,1.182,.772,1.256,"302637")
    for j in 4:
        var z := .447-.298*j
        block(0,.364,z,.923,.282,.27,"884634")
        block(0,.523,z,.56,.101,.226,"d38144")
        for s in SIDES:
            block(s*.524,.267,z,.365,.326,.27,"a24d32",s*-.649)
            block(s*.615,.022,z,.158,.194,.272,"533341")
            block(s*.656,.195,z-.049,.095,.116,.141,"eaae50")
    for s in SIDES:
        block(s*.405,.62,.349,.199,.603,.211,IRON,s*-.14)
        block(s*.445,.905,.349,.235,.108,.239,COPPER)
        block(s*.445,.964,.349,.142,.019,.146,DARK)
        block(s*.69,-.179,0,.12,.118,1.172,COPPER)
    cut()
    block(0,.053,-.081,.899,.569,.46,"473343")
    block(0,.10,-.268,.823,.21,.138,DARK)
    block(0,.273,-.19,.913,.132,.396,"be6036")
    for s in SIDES:
        block(s*.292,.223,-.343,.353,.066,.124,"eead56",s*.165)
        block(s*.438,.048,-.104,.158,.356,.306,COPPER)
        block(s*.483,.052,-.264,.115,.132,.071,"ffce6d")
        block(s*.385,-.158,-.311,.092,.294,.137,LIGHT,-s*.285)
    block(0,.023,-.297,.405,.43,.164,IRON,PI/4)
    cut()
    for j in 6:
        var radius := .575-.079*j
        block(0,0,-.127*j-.083,radius,radius,.24,"a95a34" if j%2 else "de8d43",j*.43)
        for sign_x in SIDES:
            block(sign_x*radius*.43*cos(j*.58),sign_x*radius*.43*sin(j*.58),-.126*j-.16,.091,.167,.135,"ffe394",j*.58)
    block(0,0,-.781,.132,.132,.18,RIM,PI/4)
    cut()
    block(0,-.106,0,.36,.563,.397,IRON)
    block(0,-.342,-.039,.41,.267,.466,"2a2130")
    block(0,-.274,-.059,.427,.071,.482,GOLD)
    for j in range(-1,2):
        block(j*.131,-.397,-.225,.097,.15,.181,"8d94a4")
    cut()
    for s in SIDES:
        block(s*.28,.1,-.366,.13,.079,.036,LIGHT)
    cut()
