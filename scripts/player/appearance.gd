extends RefCounted
## A primeira linha do PNG contém oito peças de 32 px. Os demais pixels são reservados.
const Geo = preload("res://scripts/voxel/voxel_geometry.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const PATH := "user://personagem.cfg"
const DEFAULT := ["d5966a","56352d","448e83","226963","57485b","633931","e6b969"]
const LABELS := ["Pele","Cabelo","Olhos","Túnica","Calça","Botas","Bordado"]
const CUTS := ["Raspado","Curto","Franja","Longo","Coque","Trança"]
const BEARDS := ["Sem barba","Bigode","Barba curta","Barba cheia"]
const PARTS := ["Rosto","Pele","Mangas","Túnica","Calça","Botas","Cabelo","Luvas"]
const OUTFITS := ["Túnica","Gibão","Avental","Colete","Faixa","Casaco"]
const PRESETS := [
    ["Camponês","a56536","584333","ebc979",1,0,0],
    ["Lenhador","983e35","393c48","e3ad66",1,3,3],
    ["Ferreiro","445366","453831","c29a6a",0,3,2],
    ["Caçador","465534","4c3e30","baa56e",5,0,3],
    ["Cavaleiro","495e83","373847","d5ac54",1,2,1],
    ["Mercador","823650","4a333f","efb950",4,1,4],
    ["Pescador","356b78","3e444e","dbcfb5",0,2,5],
    ["Explorador","77723c","624336","d5894c",2,0,4],
    ["Nobre","593675","3d3148","efcb71",3,1,5],
    ["Alquimista","28555a","302e43","b8be64",4,0,2],
    ["Arqueiro","346143","373c37","c99656",5,0,1],
    ["Viajante","226963","57485b","e6b969",2,0,0]
]
static var meshes := {}

static func defaults() -> Dictionary:
    return {"colors":DEFAULT.duplicate(),"outfit":0,"cut":2,"beard":0,"gloves":false,"paint":{}}

static func read_profile() -> Dictionary:
    var p := defaults()
    var cfg := ConfigFile.new()
    if cfg.load(PATH) != OK:
        return p
    for i in DEFAULT.size():
        var value = cfg.get_value("skin",str(i),DEFAULT[i])
        if value is String and value.length()==6 and Color.html_is_valid(value):
            p.colors[i] = value
    for key in ["cut","beard","outfit"]:
        var n = cfg.get_value("skin",key,p[key])
        if n is int and n>=0 and n<int({"cut":CUTS.size(),"beard":BEARDS.size(),"outfit":OUTFITS.size()}[key]):
            p[key] = n
    var saved_gloves: Variant = cfg.get_value("skin", "gloves", false)
    p.gloves = saved_gloves is bool and saved_gloves
    var paint = cfg.get_value("skin","paint",{})
    if paint is Dictionary:
        for k in paint:
            if k is int and k>=0 and k<8192 and paint[k] is Color:
                p.paint[k] = Color(paint[k],1.0)
    return p

static func save_profile(p: Dictionary) -> Error:
    var cfg := ConfigFile.new()
    for i in DEFAULT.size():
        cfg.set_value("skin",str(i),p.colors[i])
    for key in ["cut","beard","outfit","gloves","paint"]:
        cfg.set_value("skin",key,p[key])
    var err := cfg.save(PATH+".tmp")
    if err != OK:
        return err
    return DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH+".tmp"),ProjectSettings.globalize_path(PATH))

static func mesh(tile: int, front: int = -1) -> ArrayMesh:
    var key := Vector2i(tile,front)
    if not meshes.has(key):
        var t := tile-Atlas.PLAYER_FACE
        var arrays := Geo.cube_mesh(t,t,t,1.0,0.0,front-Atlas.PLAYER_FACE).surface_get_arrays(0)
        var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
        for i in uv.size():
            uv[i] *= Vector2(2,4)
        arrays[Mesh.ARRAY_TEX_UV] = uv
        var result := ArrayMesh.new()
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        meshes[key] = result
    return meshes[key]

static func compose(p: Dictionary) -> Image:
    var img := Image.create(256,256,false,Image.FORMAT_RGBA8)
    var c := PackedColorArray()
    for code in p.colors:
        c.append(Color(code))
    for i in 8:
        var base: Color = c[[0,0,3,3,4,5,1,5][i]]
        var x := i*32
        img.fill_rect(Rect2i(x,0,32,32),base)
        for row in 32:
            for col in 32:
                var shade := ((col*19+row*31+col*row*7)%13)*.005
                if i==6:
                    shade += ((col/3)*7%5)*.032
                elif i in [2,3,4]:
                    shade += .09 if col in [1,2,28,29] else 0.0
                img.set_pixel(x+col,row,base.darkened(shade+row*.002))
        if i in [2,3,5,7]:
            img.fill_rect(Rect2i(x,26,32,5),c[5].darkened(.22))
            img.fill_rect(Rect2i(x,27,32,1),c[6])
            for stitch in range(2,31,5):
                img.fill_rect(Rect2i(x+stitch,29,2,1),c[6].darkened(.18))
        if i in [2,3]:
            for side in [3,27]:
                img.fill_rect(Rect2i(x+side,0,2,26),base.darkened(.24))
                for stitch in range(1,26,4):
                    img.fill_rect(Rect2i(x+side,stitch,1,2),base.lightened(.27))
    var ink := c[1].darkened(.55)
    for x in [6,21]:
        img.fill_rect(Rect2i(x-1,11,7,2),c[1].darkened(.15))
        img.fill_rect(Rect2i(x,14,5,1),c[0].darkened(.25))
        img.fill_rect(Rect2i(x-1,20,4,2),c[0].lerp(Color("c45638"),.36))
        img.fill_rect(Rect2i(x,15,5,4),Color("fff2db"))
        var iris: int = x+2 if x==6 else x
        img.fill_rect(Rect2i(iris,15,3,4),c[2])
        img.fill_rect(Rect2i(iris+1,15,2,3),ink)
        img.set_pixel(iris,15,Color.WHITE)
    img.fill_rect(Rect2i(14,19,4,3),c[0].darkened(.12))
    img.fill_rect(Rect2i(13,24,6,1),c[0].darkened(.52))
    img.fill_rect(Rect2i(19,23,1,1),c[0].darkened(.44))
    img.fill_rect(Rect2i(14,25,4,1),c[0].lightened(.24))
    if p.beard>0:
        img.fill_rect(Rect2i(10,22,12,2),c[1])
    if p.beard>=2:
        for n in 6:
            img.fill_rect(Rect2i(n*2,21+n,32-n*4,11-n),c[1])
        img.fill_rect(Rect2i(12,24,8,2),ink)
    for i in 9:
        img.fill_rect(Rect2i(102+i,i,3,2),c[6])
        img.fill_rect(Rect2i(119-i,i,3,2),c[6])
    for y in [12,17,22]:
        img.fill_rect(Rect2i(111,y,2,2),c[6])
    img.fill_rect(Rect2i(108,26,8,5),c[6])
    img.fill_rect(Rect2i(110,27,4,3),c[5])
    match p.outfit:
        1:
            for row in 4:
                img.fill_rect(Rect2i(103,11+row*4,18,2),c[5])
                img.fill_rect(Rect2i(117,11+row*4,3,2),c[6])
        2:
            for x in [102,119]:
                img.fill_rect(Rect2i(x,0,3,12),c[5])
            img.fill_rect(Rect2i(101,10,22,22),c[5])
            img.fill_rect(Rect2i(106,17,12,6),c[5].darkened(.16))
            img.fill_rect(Rect2i(106,17,12,1),c[6])
        3:
            for x in [96,117]:
                img.fill_rect(Rect2i(x,1,11,24),c[5])
                img.fill_rect(Rect2i(x+4,3,1,20),c[6])
        4:
            for x in 32:
                img.fill_rect(Rect2i(96+x,3+x*2/3,1,5),c[6])
                img.set_pixel(96+x,3+x*2/3,c[5])
        5:
            img.fill_rect(Rect2i(109,0,6,32),c[3].darkened(.4))
            for row in 5:
                img.fill_rect(Rect2i(111,4+row*5,2,2),c[6])
    for k in p.paint:
        img.set_pixel(k%256,k/256,p.paint[k])
    return img


# Os quadros auxiliares ficam na segunda linha apenas na textura de jogo.
# Uma pintura nos olhos pode representar uma máscara. Nesse caso, preserve-a.
static func prepare_blink(image: Image, profile: Dictionary) -> bool:
    for x in [6,21]:
        for y in range(15,19):
            for dx in 5:
                if profile.paint.has(y*256+x+dx):
                    return false
    var face := image.get_region(Rect2i(0,0,32,32))
    var skin := image.get_region(Rect2i(32,0,32,32))
    for frame in 2:
        var start := Vector2i(frame*32,32)
        image.blit_rect(face,Rect2i(0,0,32,32),start)
        for x in [6,21]:
            var rows := 2 if frame==0 else 4
            image.blit_rect(skin,Rect2i(x,15,5,rows),start+Vector2i(x,15))
            image.fill_rect(Rect2i(start.x+x,49,5,1),face.get_pixel(x,11))
    return true
