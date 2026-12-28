extends RefCounted
## Peças da roupa e do cabelo, agrupadas por articulação. As cores ficam em
## linhas auxiliares da textura em uso. A primeira linha continua editável.
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Armor = preload("res://scripts/player/worn_armor.gd")
const PLATE := 10
const SKIN := 0
const HAIR := 1
const CLOTH := 3
const BOOT := 5
const GOLD := 6
const LINEN := 7
const RED := 8
const GLOVE := 9
const PANTS := 4
static var cache := {}


static func dye(image: Image, profile: Dictionary) -> void:
    var colors: Array = profile.colors.duplicate()
    colors.append_array(["f7dfae","be442c","52332d"])
    for palette in Armor.PALETTES:
        colors.append_array([palette[2],palette[4]])
    for i in colors.size():
        var col := Color.from_string(colors[i],Color.WHITE)
        if i == RED and profile.outfit in [2,4,5]:
            col = Color.from_string(colors[6],col)
        for band in 6:
            var tone: float = [-.51,-.31,-.16,0.,.16,.32][band]
            var ink := col.darkened(-tone) if tone<0. else col.lightened(tone)
            var src := Vector2i((i%8)*32+band*5,64+(i>>3)*32)
            image.fill_rect(Rect2i(src,Vector2i(5,32)),ink)
            for y in range(2,31,5):
                image.fill_rect(Rect2i(src+Vector2i(y%3,y),Vector2i(2,1)),ink.lightened(.045))


static func _box(parts: Array, size: Vector3, at: Vector3, dye_id: int, shade := 3, roll := 0.) -> void:
    parts.append([size,at,dye_id,shade,roll])


static func mesh(kind: String, side := 1, variant := 0) -> ArrayMesh:
    var key := "%s/%d/%d" % [kind,side,variant]
    if cache.has(key):
        return cache[key]
    var boxes: Array = []
    match kind:
        "coat":
            # Gola de viagem, lenço e broche no ombro.
            _box(boxes,Vector3(.43,.105,.37),Vector3(0,1.34,.008),RED,1)
            _box(boxes,Vector3(.466,.072,.387),Vector3(0,1.334,.006),RED,3)
            _box(boxes,Vector3(.357,.075,.058),Vector3(.004,1.293,-.167),RED,3,.09)
            _box(boxes,Vector3(.109,.09,.068),Vector3(.147,1.302,-.183),BOOT,1,.785)
            _box(boxes,Vector3(.075,.075,.070),Vector3(.147,1.303,-.19),GOLD,4,.785)
            _box(boxes,Vector3(.038,.038,.075),Vector3(.147,1.303,-.196),CLOTH,3,.785)
            for i in 8:
                _box(boxes,Vector3(.088,.065,.036),Vector3(.143-i*.044,1.235-i*.045,-.15),BOOT,2)
                _box(boxes,Vector3(.075,.054,.028),Vector3(.14-i*.044,1.235-i*.045,-.16),BOOT,4)
            for s in [-1,1]:
                _box(boxes,Vector3(.044,.04,.04),Vector3(s*.104,1.09+s*.104,-.166),GOLD,3)
                _box(boxes,Vector3(.072,.4,.04),Vector3(s*.167,1.12,.141),BOOT,2)
            # Costas, capuz dobrado e duas pontas de tecido.
            _box(boxes,Vector3(.404,.146,.128),Vector3(0,1.247,.163),RED,2)
            _box(boxes,Vector3(.293,.098,.108),Vector3(.018,1.154,.178),RED,3)
            _box(boxes,Vector3(.162,.072,.088),Vector3(.036,1.087,.177),RED,2)
            _box(boxes,Vector3(.076,.076,.023),Vector3(.036,1.127,.236),GOLD,4,PI/4.)
            _box(boxes,Vector3(.037,.037,.027),Vector3(.036,1.127,.238),RED,1,PI/4.)
            _box(boxes,Vector3(.518,.095,.321),Vector3(0,.877,0),BOOT,1)
            _box(boxes,Vector3(.528,.054,.335),Vector3(0,.88,0),BOOT,3)
            _box(boxes,Vector3(.123,.087,.037),Vector3(0,.878,-.179),GOLD,4)
            _box(boxes,Vector3(.077,.045,.04),Vector3(0,.878,-.182),BOOT,0)
            _box(boxes,Vector3(.048,.018,.041),Vector3(.027,.878,-.186),GOLD,4)
            _box(boxes,Vector3(.141,.145,.102),Vector3(-.178,.837,-.159),BOOT,2)
            _box(boxes,Vector3(.15,.069,.107),Vector3(-.178,.879,-.171),BOOT,4)
            _box(boxes,Vector3(.032,.03,.024),Vector3(-.178,.852,-.225),GOLD,3)
            _box(boxes,Vector3(.505,.05,.30),Vector3(0,.772,0),CLOTH,1)
        "face":
            for s in [-1,1]:
                _box(boxes,Vector3(.062,.112,.083),Vector3(s*.237,-.042,0),SKIN,3)
                _box(boxes,Vector3(.028,.057,.047),Vector3(s*.262,-.04,-.012),SKIN,2)
            _box(boxes,Vector3(.06,.052,.029),Vector3(0,-.062,-.23),SKIN,3)
        "beard":
            for s in [-1,1]:
                _box(boxes,Vector3(.097,.041,.05),Vector3(s*.046,-.113,-.233),HAIR,2,-.14*s)
                if variant>=2:
                    _box(boxes,Vector3(.082,.112,.055),Vector3(s*.139,-.158,-.219),HAIR,2)
                    _box(boxes,Vector3(.084,.063,.168),Vector3(s*.201,-.13,-.146),HAIR,3)
            if variant>=2:
                _box(boxes,Vector3(.293,.059,.124),Vector3(0,-.211,-.184),HAIR,3)
            if variant==3:
                _box(boxes,Vector3(.176,.077,.123),Vector3(.008,-.249,-.193),HAIR,2)
        "hair":
            _box(boxes,Vector3(.507,.104,.49),Vector3(0,.212,.017),HAIR,2)
            _box(boxes,Vector3(.434,.05,.401),Vector3(.016,.277,.047),HAIR,4)
            _box(boxes,Vector3(.487,.268,.092),Vector3(0,.079,.211),HAIR,1)
            for s in [-1,1]:
                _box(boxes,Vector3(.055,.141,.379),Vector3(.224*s,.134,.032),HAIR,2)
                _box(boxes,Vector3(.047,.142,.106),Vector3(s*.224,.036,-.141),HAIR,1)
                _box(boxes,Vector3(.074,.101,.153),Vector3(s*.219,.198,-.149),HAIR,3)
                _box(boxes,Vector3(.086,.125,.139),Vector3(s*.21,.036,.175),HAIR,2)
            for i in 5:
                _box(boxes,Vector3(.1,.064,.177),Vector3(-.186+i*.09,.24+.025*(i%2),-.152),HAIR,2+i%3)
        "fringe":
            for i in 6:
                var length: float = [.153,.105,.085,.12,.174,.131][i]
                _box(boxes,Vector3(.084,length,.079),Vector3(-.195+i*.078,.246-length*.5,-.223-.006*(i%2)),HAIR,2+i%3)
        "back":
            for i in 5:
                _box(boxes,Vector3(.102,.38+.05*(i%2),.107),Vector3(-.188+i*.094,.01,.223+.009*(i%2)),HAIR,1+i%3)
        "bun":
            _box(boxes,Vector3(.176,.178,.148),Vector3(0,.202,.306),HAIR,3)
            _box(boxes,Vector3(.113,.102,.132),Vector3(.02,.287,.30),HAIR,4)
            _box(boxes,Vector3(.187,.048,.156),Vector3(0,.193,.31),GOLD,3)
        "braid":
            for i in 7:
                _box(boxes,Vector3(.093,.084,.101),Vector3(.018 if i%2 else -.018,.093-i*.063,.31),HAIR,2+i%2)
            _box(boxes,Vector3(.117,.05,.112),Vector3(0,-.257,.311),GOLD,3)
        "boot":
            _box(boxes,Vector3(.272,.049,.381),Vector3(0,-.075,-.006),BOOT,0)
            _box(boxes,Vector3(.262,.075,.099),Vector3(0,-.025,-.143),BOOT,3)
            _box(boxes,Vector3(.269,.076,.315),Vector3(0,.096,.025),BOOT,2)
            _box(boxes,Vector3(.274,.025,.325),Vector3(0,.117,.025),BOOT,4)
            _box(boxes,Vector3(.053,.044,.034),Vector3(side*.067,.097,-.146),GOLD,3)
        "cuff":
            _box(boxes,Vector3(.19,.118,.211),Vector3(0,0,0),BOOT,2)
            for s in [-1,1]:
                _box(boxes,Vector3(.198,.025,.218),Vector3(0,s*.052,0),GOLD,3)
            _box(boxes,Vector3(.046,.046,.02),Vector3(0,0,-.107),GOLD,3,PI/4.)
        "brace":
            if variant>0:
                var plate := PLATE+2*(variant-1)
                _box(boxes,Vector3(.169,.166,.174),Vector3(0,.004,-.077),plate,1)
                _box(boxes,Vector3(.137,.018,.135),Vector3(0,.091,-.076),plate,3)
                _box(boxes,Vector3(.042,.014,.127),Vector3(0,.105,-.076),plate,4)
                _box(boxes,Vector3(.048,.018,.049),Vector3(0,.117,-.075),GOLD,3)
                _box(boxes,Vector3(.029,.011,.029),Vector3(0,.131,-.075),plate+1,3)
                for z in [-.154,.002]:
                    _box(boxes,Vector3(.176,.193,.015),Vector3(0,.011,z),GOLD,3)
            _box(boxes,Vector3(.154,.157,.174),Vector3(0,0,-.074),BOOT,2)
            for z in [-.155,.005]:
                _box(boxes,Vector3(.16,.163,.024),Vector3(0,0,z),BOOT,1)
                _box(boxes,Vector3(.161,.166,.012),Vector3(0,0,z-.002),GOLD,3)
            for s in [-1,1]:
                _box(boxes,Vector3(.013,.014,.114),Vector3(.061*s,.078,-.075),BOOT,4)
                for z in [-.117,-.037]:
                    _box(boxes,Vector3(.014,.009,.014),Vector3(.06*s,.086,z),GOLD,3)
            _box(boxes,Vector3(.062,.009,.062),Vector3(0,.081,-.077),GOLD,3,.0)
            _box(boxes,Vector3(.04,.011,.04),Vector3(0,.082,-.077),CLOTH,4)
        "hand":
            var tone := GLOVE if variant else SKIN
            _box(boxes,Vector3(.104,.121,.122),Vector3(.012*side,0,-.012),tone,3)
            # O indicador mais alto cerca o cabo. Polegar do lado interno.
            for i in 4:
                _box(boxes,Vector3(.075,.029,.075),Vector3(-.016*side,.046-i*.031,-.067+.004*i),tone,4 if i==0 else 3)
                _box(boxes,Vector3(.028,.027,.034),Vector3(-.046*side,.046-i*.031,-.054),tone,2)
            _box(boxes,Vector3(.049,.059,.08),Vector3(-.052*side,.036,-.002),tone,4)
            _box(boxes,Vector3(.039,.042,.048),Vector3(-.065*side,.028,-.037),tone,3)
    var v := PackedVector3Array()
    var uv := PackedVector2Array()
    var tint := PackedColorArray()
    var inds := PackedInt32Array()
    for piece: Array in boxes:
        var matrix := Basis(Vector3.BACK,piece[4])
        var at: Vector3 = piece[1]
        var pixel := Vector2((piece[2]%8)*32+piece[3]*5+.5,64+(piece[2]>>3)*32+.5)
        for f in 6:
            var start := v.size()
            for i in 4:
                v.append(at+matrix*((Geo.FACE_VERTS[f][i]-Vector3.ONE*.5)*piece[0]))
                if kind=="hand" and piece==boxes[0]:
                    var origin := Vector2(224.5 if variant else 32.5,.5)
                    uv.append((origin+Geo.FACE_UVS[f][i]*31.)/256.)
                else:
                    uv.append((pixel+Geo.FACE_UVS[f][i]*Vector2(4.,30.))/256.)
                tint.append(Color(1.,.12,Geo.FACE_SHADE[f],0.))
            inds.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
    cache[key] = Geo._finish(v,uv,tint,inds)
    return cache[key]
