extends RefCounted
## Modelos de mão opcionais. UV do atlas e canais de cor do material voxel.
## Não altera malha de drops, armas, paleta criativa nem lógica dos itens.

const Ids = preload("res://scripts/core/ids.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Items = preload("res://scripts/systems/item_database.gd")

static var _source: Image
static var _cache: Dictionary = {}
static var _unit: Array = []


static func mesh_for(id: int) -> ArrayMesh:
    if _cache.has(id) and Atlas.display_image() == _source:
        return _cache[id]
    var parts := _parts(id)
    if parts.is_empty():
        return null
    var atlas := Atlas.display_image()
    if atlas != _source:
        _source = atlas
        _cache.clear()
    var tile := Items.icon_tile(id)
    var uv := _sample(atlas, tile, parts)
    if uv.is_empty():
        return null
    var mesh := _build(parts, uv)
    _cache[id] = mesh
    return mesh


static func _parts(id: int) -> Array:
    match id:
        Ids.WINDMILL:
            return _windmill()
        Ids.WIND_GENERATOR, Ids.HYDRO_GENERATOR, Ids.ELECTRIC_LAMP:
            return _energy_part(id)
        Ids.TORCH:
            var shaft := Color("76402a")
            var pitch := Color("32232a")
            var brass := Color("c87630")
            var flare := [
                [Vector3(.058,.42,.058),Vector3(0,.068,0),shaft],
                [Vector3(.068,.145,.07),Vector3.ZERO,pitch],
                [Vector3(.08,.034,.079),Vector3(0,-.13,0),brass],
                [Vector3(.095,.113,.094),Vector3(0,.258,0),pitch],
                [Vector3(.113,.028,.115),Vector3(0,.217,0),brass],
                [Vector3(.139,.029,.141),Vector3(0,.307,0),brass],
                [Vector3(.108,.11,.106),Vector3(0,.365,0),Color("ef6023")],
                [Vector3(.075,.102,.081),Vector3(.01,.415,.002),Color("ffb634")],
                [Vector3(.043,.074,.044),Vector3(.019,.475,0),Color("ffdf7a")],
                [Vector3(.033,.074,.036),Vector3(-.05,.418,-.015),Color("ff891e")],
                [Vector3(.045,.075,.016),Vector3(0,.368,.052),Color("fff8b9")],
            ]
            for k in [-1.,1.]:
                flare.append([Vector3(.074,.019,.075),Vector3(0,k*.074,0),brass])
                flare.append([Vector3(.019,.089,.106),Vector3(k*.043,.265,0),shaft])
            return flare
        Ids.ARROW:
            var shaft := Color("a77044")
            return [
                [Vector3(.021,.505,.021),Vector3(0,.079,0),shaft],
                [Vector3(.034,.036,.034),Vector3(0,.297,0),Color("544038")],
                [Vector3(.081,.039,.049),Vector3(0,.329,0),Color("898994")],
                [Vector3(.051,.038,.034),Vector3(0,.365,0),Color("b4c6d4")],
                [Vector3(.022,.035,.024),Vector3(0,.399,0),Color("e4ebeb")],
                [Vector3(.086,.067,.013),Vector3(0,-.117,0),Color("ece2c7")],
                [Vector3(.057,.031,.012),Vector3(0,-.068,0),Color("bdb0a3")],
                [Vector3(.012,.076,.061),Vector3(0,-.109,0),Color("bbbdbf")],
            ]
        Ids.POTION_HEAL:
            return _bottle(.182, .135, .294, Color("#c4506a"), 0)
        Ids.POTION_BREATH:
            return _bottle(.143, .107, .332, Color("#4187aa"), 1)
        Ids.POTION_WARD:
            return _bottle(.211, .151, .263, Color("#b88b43"), 2)
        Ids.GLASS_BOTTLE:
            return _bottle(.145, .118, .305, Color("#a7bfc9"), -1)
        Ids.HONEY_BOTTLE:
            return _bottle(.185, .142, .29, Color("#d69b3f"), -1)
        Ids.MILK:
            return _bottle(.166, .122, .302, Color("#edede2"), -1)
        Ids.HG_BOOK, Ids.ENCHANT_PROTECTION_BOOK, Ids.ENCHANT_RENEWAL_BOOK, Ids.ENCHANT_MINOR_PROTECTION_BOOK, Ids.ENCHANT_MINOR_RENEWAL_BOOK:
            return _book(id)
        Ids.PHILOSOPHER_STONE:
            return _nugget(Vector3(.217, .253, .142), Color("#a12b65"), Color("#ffd583"), true)
        Ids.DIAMOND:
            return _nugget(Vector3(.190, .214, .122), Color("#59bbc6"), Color("#c7f2f1"), false)
        Ids.DEBORITE:
            return _nugget(Vector3(.184, .205, .148), Color("#4b395f"), Color("#9c72be"), false)
        Ids.COAL:
            return _nugget(Vector3(.178, .163, .145), Color("#34303a"), Color("#5c5860"), false)
        Ids.NUT:
            return _nugget(Vector3(.137, .158, .12), Color("#805233"), Color("#bb8d5f"), false)
        Ids.BRICK, Ids.IRON_INGOT, Ids.GOLD_INGOT, Ids.COPPER_INGOT, Ids.PLATINUM_INGOT, Ids.TULAMEENITE_INGOT, Ids.DEBORITE_INGOT:
            return _ingot(id)
        Ids.APPLE:
            return [
                [Vector3(.145, .045, .133), Vector3(0, -.055, 0), Color("#8d2a44")],
                [Vector3(.184, .111, .163), Vector3(0, .015, 0), Color("#bf4350")],
                [Vector3(.148, .037, .145), Vector3(0, .078, 0), Color("#e77c57")],
                [Vector3(.041,.023,.017),Vector3(-.041,.045,.081),Color("ffcb85")],
                [Vector3(.019,.021,.016),Vector3(-.059,.025,.081),Color("ffe8bf")],
                [Vector3(.053,.026,.089),Vector3(-.036,.094,0),Color("c64a37")],
                [Vector3(.022, .053, .020), Vector3(.018, .112, 0), Color("#514132")],
                [Vector3(.072, .019, .035), Vector3(.052, .119, .003), Color("#6d9c59")],
            ]
        Ids.BREAD:
            var loaf := [
                [Vector3(.235,.046,.135),Vector3(0,-.037,0),Color("77432e")],
                [Vector3(.281,.065,.164),Vector3(0,.004,0),Color("aa6938")],
                [Vector3(.255,.044,.153),Vector3(0,.05,0),Color("cc8c49")],
                [Vector3(.216,.022,.125),Vector3(0,.078,0),Color("e2aa60")],
            ]
            for i in range(-1,2):
                var slash := Basis(Vector3.UP,-.41)
                loaf.append([Vector3(.034,.009,.105),Vector3(i*.065,.09,0),Color("8f4527"),slash])
                loaf.append([Vector3(.021,.008,.096),Vector3(i*.065+.005,.097,.003),Color("ffe2a6"),slash])
            return loaf
        Ids.MUSHROOM_STEW:
            return _stew()
        Ids.APPLE_PIE:
            return _pie(false)
        Ids.BERRY_TART:
            return _pie(true)
        Ids.BERRIES:
            return [
                [Vector3(.091, .085, .105), Vector3(-.044, .022, -.014), Color("#8b3581")],
                [Vector3(.102, .087, .099), Vector3(.047, .006, 0), Color("#aa4e91")],
                [Vector3(.092, .084, .093), Vector3(-.005, .071, .035), Color("#d16e9f")],
                [Vector3(.089, .018, .062), Vector3(.01, .111, -.002), Color("#5b8c4c")],
            ]
        Ids.WOOL:
            return [
                [Vector3(.190, .156, .149), Vector3(0, .015, 0), Color("#cdbdb4")],
                [Vector3(.143, .055, .132), Vector3(-.012, .105, 0), Color("#e2dccd")],
                [Vector3(.041, .082, .044), Vector3(.083, .039, -.067), Color("#a89fa1")],
            ]
    var raw := id == Ids.RAW_MEAT or id >= Ids.CUT_FIRST and id < Ids.CUT_FIRST + Ids.MEAT_NAMES.size()
    var cooked := id == Ids.COOKED_MEAT or id >= Ids.ROAST_FIRST and id < Ids.ROAST_FIRST + Ids.MEAT_NAMES.size()
    if raw or cooked:
        var rind := Color("#a45756") if raw else Color("#8b4a30")
        var flesh := Color("#d57669") if raw else Color("#b86c42")
        return [
            [Vector3(.214, .085, .135), Vector3(-.025, .004, 0), rind],
            [Vector3(.163, .035, .099), Vector3(-.029, .058, -.010), flesh],
            [Vector3(.080, .053, .083), Vector3(.109, .002, .003), Color("#ded0a8")],
        ]
    return []


static func _bottle(width: float, depth: float, height: float, liquid: Color, kind: int) -> Array:
    var bottom := -.112
    var finish := bottom + height
    var glass := Color("#83a5b1")
    var glint := Color("#e4ebdf")
    var parts := [
        [Vector3(width * .74, height * .09, depth * .78), Vector3(0, bottom + height * .045, 0), liquid.darkened(.27)],
        [Vector3(width, height * .44, depth), Vector3(0, bottom + height * .305, 0), liquid],
        [Vector3(width * .81, height * .15, depth * .78), Vector3(0, bottom + height * .594, 0), glass],
        [Vector3(width * .45, height * .22, depth * .51), Vector3(0, bottom + height * .763, 0), glass],
        [Vector3(width * .61, height * .072, depth * .69), Vector3(0, finish - height * .117, 0), glint],
        [Vector3(width * .48, height * .118, depth * .54), Vector3(0, finish - height * .051, 0), Color("#b87b52")],
        [Vector3(.011, height * .29, .007), Vector3(-width * .33, bottom + height * .375, -depth * .5), glint],
    ]
    if kind >= 0:
        var z := -depth * .5 - .003
        var mark := Color("#fff1c7")
        var center_y := bottom + height * .33
        match kind:
            0:
                parts.append([Vector3(.052, .015, .009), Vector3(0, center_y, z), mark])
                parts.append([Vector3(.015, .049, .009), Vector3(0, center_y, z - .003), mark])
            1:
                parts.append([Vector3(.044, .012, .009), Vector3(0, center_y + .016, z), mark])
                parts.append([Vector3(.037, .012, .009), Vector3(.013, center_y, z), mark])
                parts.append([Vector3(.025, .012, .009), Vector3(-.013, center_y - .016, z), mark])
            2:
                parts.append([Vector3(.048, .014, .009), Vector3(0, center_y + .019, z), mark])
                parts.append([Vector3(.033, .019, .009), Vector3(0, center_y + .004, z), mark])
                parts.append([Vector3(.016, .018, .009), Vector3(0, center_y - .012, z), mark])
    return parts


static func _book(id: int) -> Array:
    var index := id - Ids.ENCHANT_PROTECTION_BOOK
    var cover := Color("#785945")
    var stamp := Color("#ddd4ad")
    var width := .204
    if id != Ids.HG_BOOK:
        cover = [Color("#426e9a"), Color("#4c7a58"), Color("#795744"), Color("#777449")][index]
        stamp = [Color("#9ed7eb"), Color("#a5dd88"), Color("#bdc5c7"), Color("#ced292")][index]
        if index >= 2:
            width = .171
    return [
        [Vector3(width * .90, .218, .064), Vector3(.006, .020, 0), Color("#ead8b2")],
        [Vector3(width, .242, .018), Vector3(0, .026, -.039), cover],
        [Vector3(width, .242, .018), Vector3(0, .026, .040), cover.darkened(.20)],
        [Vector3(.028, .246, .094), Vector3(-width * .43, .026, 0), cover.darkened(.36)],
        [Vector3(.054, .048, .009), Vector3(.022, .036, -.052), stamp],
        [Vector3(.024, .032, .011), Vector3(.022, .026, -.056), stamp.lightened(.10)],
    ]


static func _nugget(size: Vector3, core: Color, glint: Color, banded: bool) -> Array:
    var parts := [
        [Vector3(size.x * .69, size.y * .22, size.z * .71), Vector3(0, -size.y * .27, 0), core.darkened(.23)],
        [Vector3(size.x, size.y * .49, size.z), Vector3(0, size.y * .044, 0), core],
        [Vector3(size.x * .71, size.y * .22, size.z * .70), Vector3(-size.x * .073, size.y * .38, 0), core.lightened(.17)],
        [Vector3(size.x * .28, size.y * .064, size.z * .34), Vector3(-size.x * .10, size.y * .49, 0), glint],
        [Vector3(size.x * .14, size.y * .22, .010), Vector3(-size.x * .19, size.y * .13, -size.z * .5), glint],
    ]
    if banded:
        parts.append([Vector3(size.x * .96, .024, size.z * 1.07), Vector3(0, -size.y * .145, 0), glint])
    return parts


static func _energy_part(id: int) -> Array:
    var dark := Color("302c2c")
    var metal := Color("747d7d")
    var silver := Color("a7b4ab")
    var copper := Color("d89652")
    var bronze := Color("a66a43")
    var timber := Color("805537")
    var wood := Color("b18350")
    match id:
        Ids.WIND_GENERATOR:
            var parts := [
                [Vector3(.18,.18,.16),Vector3.ZERO,metal],
                [Vector3(.19,.025,.17),Vector3(0,.083,0),silver],
                [Vector3(.19,.023,.17),Vector3(0,-.084,0),dark],
                [Vector3(.15,.15,.023),Vector3(0,0,-.087),bronze],
                [Vector3(.09,.09,.03),Vector3(0,0,-.111),copper],
                [Vector3(.048,.048,.082),Vector3(0,0,-.159),silver],
                [Vector3(.046,.046,.009),Vector3(0,0,-.20),dark],
            ]
            for x in [-1.,1.]:
                for y in [-1.,1.]:
                    parts.append([Vector3(.021,.02,.008),Vector3(x*.061,y*.061,-.103),silver])
            return parts
        Ids.HYDRO_GENERATOR:
            var parts := [
                [Vector3(.16,.16,.10),Vector3(0,0,.057),metal],
                [Vector3(.047,.047,.10),Vector3.ZERO,copper],
            ]
            for i in 8:
                var basis := Basis(Vector3.BACK,TAU*i/8.0)
                parts.append([Vector3(.033,.123,.036),basis*Vector3(0,.075,0),timber,basis])
                parts.append([Vector3(.051,.028,.079),basis*Vector3(0,.13,0),wood,basis])
                parts.append([Vector3(.081,.023,.022),basis*Vector3(0,.12,-.043),bronze,basis])
                parts.append([Vector3(.081,.023,.022),basis*Vector3(0,.12,.043),bronze,basis])
            return parts
        Ids.ELECTRIC_LAMP:
            var parts := [
                [Vector3(.135,.15,.135),Vector3.ZERO,Color("e2a74f")],
                [Vector3(.139,.111,.139),Vector3.ZERO,Color("f8db8b")],
                [Vector3(.15,.026,.15),Vector3(0,.078,0),bronze],
                [Vector3(.16,.024,.16),Vector3(0,-.08,0),bronze],
                [Vector3(.095,.026,.095),Vector3(0,.104,0),copper],
            ]
            for x in [-1.,1.]:
                for z in [-1.,1.]:
                    parts.append([Vector3(.016,.15,.016),Vector3(x*.067,0,z*.067),metal])
            return parts
    return []


static func _windmill() -> Array:
    var rotor: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/trail_models.json")).rotor
    var parts := []
    var turn := Basis(Vector3.UP,-PI*.5)
    for row: Array in rotor.slice(0,8)+rotor.slice(-2):
        var size := Vector3(row[3],row[4],row[5])*.082
        var pos := Vector3(row[0],row[1],row[2])*.082
        parts.append([size,turn*pos-Vector3.UP*.088,Color(row[7]),turn])
    return parts


# Tortas baixas com massa assada, borda ondulada e recheio visível.
# As cores são amostradas no próprio ícone do atlas.
# Uma banda de massa por gomo. As nervuras da saia e os beliscões da
# borda seguem o mesmo passo, com a parte mais clara voltada para cima.
static func _pie(berry: bool) -> Array:
    var crust := Color("935435")
    var gold := Color("e1b670") if not berry else Color("c99254")
    var light := Color("e8cf93") if not berry else Color("efb969")
    var fill := Color("602643") if berry else Color("973d2f")
    var result := [
        [Vector3(.208,.019,.208),Vector3(0,-.045,0),Color("5a3126")],
        [Vector3(.226,.045,.226),Vector3(0,-.017,0),crust],
        [Vector3(.242,.032,.242),Vector3(0,.014,0),Color("bc8547")],
        [Vector3(.221,.036,.221),Vector3(0,.035,0),fill],
    ]
    for i in 20:
        var turn := Basis(Vector3.UP,TAU*i/20.)
        var rib := turn * Basis(Vector3.RIGHT,.29)
        result.append([Vector3(.032,.058,.014),turn*Vector3(0,-.008,.119),crust if i%2 else Color("bc8547"),rib])
        result.append([Vector3(.045,.031,.035),turn*Vector3(0,.033,.128),gold,turn])
        result.append([Vector3(.037,.020,.033),turn*Vector3(0,.055,.129),gold if i%2 else light,turn])
        result.append([Vector3(.016,.006,.022),turn*Vector3(-.005,.067,.132),light,turn])
    if berry:
        # Frutas agrupadas em dois níveis, com um ponto de luz na casca.
        var fruit := [Color("943557"),Color("671832"),Color("cd5485"),Color("441b31")]
        for i in 13:
            var a := TAU * (float(i)/9. if i<9 else float(i-9)/4.+.08)
            var center := Vector3(cos(a),0,sin(a))*(.084 if i<9 else .038)
            center.y = (.066 if i<9 else .092)+.002*(i%3)
            var tint: Color = fruit[(i*3+i/5)%4]
            result.append([Vector3(.046,.036,.046),center,fill.darkened(.1)])
            result.append([Vector3(.048,.025,.049),center+Vector3(0,.012,0),tint])
            result.append([Vector3(.037,.013,.033),center+Vector3(0,.027,0),tint.lightened(.085)])
            result.append([Vector3(.013,.005,.012),center+Vector3(-.008,.035,.004),Color("ec9faf")])
        for side in [-1.,1.]:
            var leaf := Basis(Vector3.UP,side*.81)*Basis(Vector3.RIGHT,.58)
            var base := Vector3(.026,.111,-.041)
            result.append([Vector3(.047,.012,.062),base+leaf*Vector3(0,0,-.029),Color("477439"),leaf])
            result.append([Vector3(.026,.012,.023),base+leaf*Vector3(0,0,-.064),Color("77963c"),leaf])
            result.append([Vector3(.009,.006,.052),base+leaf*Vector3(0,.008,-.032),Color("9eac57"),leaf])
    else:
        # Massa trançada em diagonal. O brilho passa por cima em cruzamentos alternados.
        var weave := Basis(Vector3.UP,PI*.25)
        for side in 2:
            var turn := weave*Basis(Vector3.UP,PI*.5*side)
            for i in 4:
                var length := .233 if i in [1,2] else .179
                var at := Vector3((i-1.5)*.053,.055+side*.003,0)
                result.append([Vector3(.015,.007,length),turn*at,gold,turn])
                for j in 4:
                    if (i+j+side)%2 != 0:
                        continue
                    var cross := turn*Vector3(at.x,.062,(j-1.5)*.053)
                    result.append([Vector3(.016,.004,.032),cross,light,turn])
        for x in range(-1,2):
            for z in range(-1,2):
                var at := weave*Vector3(x*.053,.054,z*.053)
                result.append([Vector3(.032,.004,.032),at,Color("8f3527"),weave])
                result.append([Vector3(.013,.003,.008),at+Vector3(-.006,.003,.002),Color("d37245"),weave])
    return result


static func _stew() -> Array:
    var parts := [
        [Vector3(.136,.031,.136),Vector3(0,-.05,0),Color("203138")],
        [Vector3(.204,.054,.204),Vector3(0,-.018,0),Color("30505a")],
        [Vector3(.241,.039,.241),Vector3(0,.019,0),Color("588c8a")],
        [Vector3(.21,.018,.21),Vector3(0,.036,0),Color("76442e")],
    ]
    for i in 16:
        var turn := Basis(Vector3.UP,TAU*i/16.)
        parts.append([Vector3(.049,.016,.022),turn*Vector3(0,.044,.118),Color("cccfb5"),turn])
    for i in 3:
        var a := Basis(Vector3.UP,i*2.1)
        parts.append([Vector3(.042,.02,.037),a*Vector3(0,.05,.056),Color("b17c5c"),a])
        parts.append([Vector3(.024,.008,.023),a*Vector3(0,.062,.056),Color("cccfb5"),a])
        parts.append([Vector3(.021,.012,.019),a*Vector3(.049,.045,.021),Color("6d8e42"),a])
    return parts


static func _ingot(id: int) -> Array:
    var tint := Color("#b4b7bc")
    match id:
        Ids.GOLD_INGOT:
            tint = Color("#e0b34f")
        Ids.COPPER_INGOT:
            tint = Color("#ef8742")
        Ids.PLATINUM_INGOT:
            tint = Color("#6bd4a2")
        Ids.TULAMEENITE_INGOT:
            tint = Color("#e58f85")
        Ids.DEBORITE_INGOT:
            tint = Color("#a653dd")
        Ids.BRICK:
            tint = Color("#ad6357")
    return [
        [Vector3(.226,.016,.137), Vector3(0,-.030,0), tint.darkened(.42)],
        [Vector3(.205,.013,.121), Vector3(0,.019,0), tint.lightened(.1)],
        [Vector3(.218,.010,.014), Vector3(0,.012,.063), tint.lightened(.46)],
        [Vector3(.057,.009,.098), Vector3(-.051,.057,.001), tint.lightened(.48)],
        [Vector3(.221, .054, .133), Vector3(0, -.010, 0), tint.darkened(.21)],
        [Vector3(.188, .041, .105), Vector3(0, .035, 0), tint],
        [Vector3(.122, .011, .023), Vector3(-.018, .057, -.020), tint.lightened(.20)],
    ]


## Escolha limitada a um ladrilho ao equipar pela primeira vez. Usa texels
## opacos do atlas ativo; nunca passa um material novo aos nós das mãos.
static func _sample(image: Image, tile: int, parts: Array) -> Dictionary:
    var pixels := image.get_width() >> 4
    var origin := Vector2i((tile & 15) * pixels, (tile >> 4) * pixels)
    var scores: Dictionary = {}
    var uv: Dictionary = {}
    for part in parts:
        scores[part[2]] = INF
    for y in range(pixels):
        for x in range(pixels):
            var pixel := origin + Vector2i(x, y)
            var ink := image.get_pixelv(pixel)
            if ink.a < .96:
                continue
            for tint: Color in scores:
                var rd := tint.r - ink.r
                var gd := tint.g - ink.g
                var bd := tint.b - ink.b
                var score := rd * rd + gd * gd + bd * bd
                if score < float(scores[tint]):
                    scores[tint] = score
                    uv[tint] = (Vector2(pixel) + Vector2(.5, .5)) / Vector2(image.get_size())
    return uv


static func _build(parts: Array, uv: Dictionary) -> ArrayMesh:
    if _unit.is_empty():
        var basis_cube := BoxMesh.new()
        basis_cube.size = Vector3.ONE
        _unit = basis_cube.get_mesh_arrays()
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var coords := PackedVector2Array()
    var colors := PackedColorArray()
    var indices := PackedInt32Array()
    var cube_vertices: PackedVector3Array = _unit[Mesh.ARRAY_VERTEX]
    var cube_normals: PackedVector3Array = _unit[Mesh.ARRAY_NORMAL]
    for part in parts:
        var size: Vector3 = part[0]
        var center: Vector3 = part[1]
        var texel: Vector2 = uv[part[2]]
        if part.size() == 3 and minf(size.x,size.z)>.081 and size.y>.014:
            _chamfer(size,center,texel,vertices,normals,coords,colors,indices)
            continue
        var start := vertices.size()
        var basis: Basis = part[3] if part.size()>3 else Basis.IDENTITY
        for i in range(cube_vertices.size()):
            var normal := basis * cube_normals[i]
            vertices.append(center + basis * (cube_vertices[i] * size))
            normals.append(normal)
            coords.append(texel)
            var shade := 1.0 if normal.y > .5 else (.62 if normal.y < -.5 else (.83 if absf(normal.x) > .5 else .91))
            colors.append(Color(1, .35, shade, 0))
        for i: int in _unit[Mesh.ARRAY_INDEX]:
            indices.append(start + i)
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = coords
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh


# Oito lados para o corpo dos alimentos, frascos e lingotes. Os detalhes
# pequenos continuam cúbicos para manter o contorno do pixel.
static func _chamfer(size: Vector3, at: Vector3, uv: Vector2, v: PackedVector3Array,
        n: PackedVector3Array, u: PackedVector2Array, c: PackedColorArray, idx: PackedInt32Array) -> void:
    const RING := [Vector2(-.63,-1),Vector2(.63,-1),Vector2(1,-.63),Vector2(1,.63),
        Vector2(.63,1),Vector2(-.63,1),Vector2(-1,.63),Vector2(-1,-.63)]
    for i in 10:
        var start := v.size()
        var norm := Vector3.UP if i==8 else Vector3.DOWN
        if i<8:
            var d: Vector2 = RING[i]+RING[(i+1)%8]
            norm = Vector3(d.x,0,d.y).normalized()
        var shade := .85+.15*norm.y-.09*norm.x+.033*norm.z
        for j in (4 if i<8 else 8):
            var corner: Vector2 = RING[(i+int(j>=2))%8] if i<8 else RING[j if i==8 else 7-j]
            var sign_y := (1. if j in [1,2] else -1.) if i<8 else norm.y
            v.append(at+Vector3(corner.x,sign_y,corner.y)*size*.5)
            n.append(norm)
            u.append(uv)
            c.append(Color(1,.35,shade,0))
            if j>=2:
                # O lado precisa da ordem oposta à tampa superior (Godot usa faces horárias).
                idx.append_array(PackedInt32Array([start,start+j,start+j-1] if i<8 else [start,start+j-1,start+j]))
