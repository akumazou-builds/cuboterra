extends RefCounted
## Cada região decide o plano pela seed. O worker escreve só na coluna que está gerando.
const Ids = preload("res://scripts/core/ids.gd")
const EnchanterHouses = preload("res://scripts/voxel/enchanter_houses.gd")
static var MILL: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/windmill.json")).full
const REGION := 256
const LOT := 14
const ROLES := ["Casa", "Fazenda", "Moinho", "Ferraria", "Mercado", "Taverna", "Padaria",
    "Celeiro", "Estábulo", "Carpintaria", "Sobrado", "Prefeitura", "Torre", "Apiário"]
const COUNTS := [Vector2i(2,4), Vector2i(5,9), Vector2i(10,17), Vector2i(18,30), Vector2i(31,48)]
const POP := [Vector2i(2,5), Vector2i(6,12), Vector2i(13,25), Vector2i(26,45), Vector2i(46,80)]

var _blocks: PackedByteArray
var _origin: Vector2i
var _base: Vector3i
var _front: Vector2i
var _side: Vector2i


static func _lot_offset(index: int) -> Vector2i:
    # Anéis concêntricos. Cada fileira é visitada uma única vez.
    var ring := 1
    while index >= 8 * ring:
        index -= 8 * ring
        ring += 1
    var edge := index % (2 * ring) - ring
    @warning_ignore("integer_division")
    var turn := index / (2 * ring)
    return [Vector2i(edge,-ring), Vector2i(ring,edge), Vector2i(-edge,ring), Vector2i(-ring,-edge)][turn]


static func plan(generator, region: Vector2i) -> Dictionary:
    if generator.legacy_biomes:
        return {}
    var salt: int = generator._hash3(region.x, region.y, 163)
    var initial := region == Vector2i.ZERO
    if not initial and salt % 100 >= 47:
        return {}
    var rng := RandomNumberGenerator.new()
    rng.seed = salt
    var roll := rng.randi_range(0,99)
    var size := 2 if initial else (0 if roll < 24 else (1 if roll < 54 else (2 if roll < 81 else (3 if roll < 95 else 4))))
    var count := maxi(3,rng.randi_range(COUNTS[size].x, COUNTS[size].y))
    var radius := (1 if count <= 8 else (2 if count <= 24 else 3)) * LOT + 7
    var place := Vector2i.ZERO
    var cost := 1 << 30
    var reach := radius + 10
    for attempt in range(9 if initial else 4):
        var bound := 97 if initial else REGION - reach
        var p := region * REGION + Vector2i(rng.randi_range(reach, bound), rng.randi_range(reach, bound))
        var h: int = generator.height_at(p.x,p.y)
        var penalty := maxi(0, 43-h)*8 + maxi(0,h-92)*5
        for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
            var test: Vector2i = p + direction * radius
            penalty += absi(generator.height_at(test.x,test.y) - h)
        if penalty < cost:
            place = p
            cost = penalty
    var surface: Vector2i = generator.column(place.x,place.y)
    if not initial and (cost > 38 or surface.x < 41 or surface.x > 102):
        return {}
    var center := Vector3i(place.x, clampi(surface.x+1, 42, 103), place.y)
    var slope := Vector2i(
        clampi(roundi((generator.height_at(place.x+radius,place.y)-surface.x)*14.0/radius),-2,2),
        clampi(roundi((generator.height_at(place.x,place.y+radius)-surface.x)*14.0/radius),-2,2))
    var homes: Array[Vector3i] = []
    var roles: Array[String] = []
    var plots: Dictionary = {}
    var rotation := rng.randi_range(0,3)
    var coast := -1
    var lowest := 41
    for i in range(count):
        var lot := _lot_offset(i)
        for turn in range(rotation):
            lot = Vector2i(-lot.y,lot.x)
        var front := Vector2i(-signi(lot.x),0) if absi(lot.x) > absi(lot.y) else Vector2i(0,-signi(lot.y))
        var anchor := center + Vector3i(lot.x * LOT, lot.x * slope.x + lot.y * slope.y, lot.y * LOT)
        plots[lot] = [anchor,front,i,rng.randi_range(0,9999)]
        homes.append(anchor + Vector3i(front.x*5,0,front.y*5))
        if i < ROLES.size():
            roles.append(ROLES[i])
        else:
            roles.append(["Casa","Sobrado","Casa","Fazenda","Celeiro"][rng.randi_range(0,4)])
        var elevation: int = generator.height_at(anchor.x,anchor.z)
        if elevation < lowest and i > 2:
            lowest = elevation
            coast = i
    if coast >= 0 and center.y <= 48:
        roles[coast] = "Cais"
    var population := rng.randi_range(POP[size].x,POP[size].y)
    # Só ocupar lotes livres quando faltam dormitórios. Não deslocar prédios antigos.
    var capacity := 0
    for role in roles:
        capacity += beds_for(role,3).size()
    var ring := (radius-7) / float(LOT)
    var limit := int((2*ring+1)*(2*ring+1))-1
    while capacity < population and roles.size() < limit:
        var lot := _lot_offset(roles.size())
        for turn in range(rotation):
            lot = Vector2i(-lot.y,lot.x)
        var front := Vector2i(-signi(lot.x),0) if absi(lot.x)>absi(lot.y) else Vector2i(0,-signi(lot.y))
        var anchor := center + Vector3i(lot.x*LOT,lot.x*slope.x+lot.y*slope.y,lot.y*LOT)
        plots[lot] = [anchor,front,roles.size(),salt%10000]
        homes.append(anchor + Vector3i(front.x*5,0,front.y*5))
        roles.append("Casa")
        capacity += 3
    var town := {"center":center,"homes":homes,"population":population,
        "biome":surface.y,"size":size,"radius":radius,"roles":roles,"plots":plots,"slope":slope}
    if generator.enchanter_layout == 1 and not initial and population >= 6 and roles[0] == "Casa":
        # Isto não consome a sequência de números da vila antiga.
        var specialist_roll: int = posmod(generator._hash3(region.x, region.y, 7193), 100)
        if surface.y == Ids.BIOME_SWAMP and specialist_roll < 30:
            town["enchanter_kind"] = "witch"
        elif specialist_roll < 16:
            town["enchanter_kind"] = "cleric" if specialist_roll < 8 else "mage"
        if town.has("enchanter_kind"):
            town["enchanter_lot"] = 0
            town["enchanter_variant"] = posmod(generator._hash3(region.x, region.y, 7199), 3)
    if generator.farm_water_layout == 1:
        town["farm_water"] = true
    return town


static func _grade(distance: int, rise: int) -> int:
    var cell := floori((distance + 7) / 14.0)
    var local := distance - cell * LOT
    return cell * rise + roundi(clampf((absf(local)-5.0)/4.0,0.0,0.5) * signi(local) * rise)


# A mesma decisão produz a via, o quintal e a transição para o relevo nos dois níveis.
static func surface(gen, center: Vector3i, slope: Vector2i, plots: Dictionary, radius: int, biome: int, x: int, z: int, h: int) -> Vector2i:
    var cell := Vector2i(floori((x+7)/14.0),floori((z+7)/14.0))
    var dist := maxi(absi(x),absi(z))
    var cross := maxi(absi(x-cell.x*LOT),absi(z-cell.y*LOT))
    var road := cross >= 6
    var plaza := cell == Vector2i.ZERO
    var y := center.y - 1 + _grade(x,slope.x) + _grade(z,slope.y)
    if dist > radius:
        var skirt: int = 5 + gen._hash3((x+center.x)>>2,(z+center.z)>>2,716)%4
        if dist > radius+skirt or h < gen.SEA_LEVEL:
            return Vector2i(-1, Ids.AIR)
        y = roundi(lerpf(y,h,float(dist-radius)/float(skirt+1)))
        road = false
    elif not plaza and not plots.has(cell) and cross < 5:
        # Quintais com relevo natural, sem apagar toda a vegetação da região.
        if cross < 3 and absi(h-y) < 3:
            return Vector2i(-1, Ids.AIR)
        y += clampi(h-y, cross-5, 5-cross)
    var paving := Ids.SAND if biome == Ids.BIOME_DESERT else Ids.GRASS
    var bridge: bool = h < gen.SEA_LEVEL and y > gen.SEA_LEVEL and not plaza
    if road or plaza:
        paving = Ids.COBBLE if plaza or gen._hash3(x,z,98)%5 == 0 else Ids.DIRT
    if bridge:
        paving = Ids.PLANKS
    return Vector2i(y, paving)


# Captura em coordenadas da página. Não cria blocos de simulação nem entidades.
var _capture := false
var _pieces := {}

func skyline(info: Dictionary, origin: Vector2i) -> Dictionary:
    _capture = true
    _origin = origin
    _pieces = {}
    _orient(info.center,Vector2i.DOWN)
    _plaza()
    if info["size"] >= 3:
        _watch_posts()
    for plot in info.plots.values():
        _orient(plot[0],plot[1])
        _build_plot(info, plot)
    _street_lights(info)
    _capture = false
    return _pieces


func stamp(gen, blocks: PackedByteArray, heights: PackedInt32Array, origin: Vector2i) -> void:
    var info := plan(gen,Vector2i(origin.x >> 8,origin.y >> 8))
    if info.is_empty():
        return
    var center: Vector3i = info.center
    var offset := origin - Vector2i(center.x,center.z)
    var radius: int = info.radius
    if maxi(offset.x,offset.y) > radius+8 or mini(offset.x,offset.y) < -radius-23:
        return
    _blocks = blocks
    _origin = origin
    var plots: Dictionary = info.plots
    var slope: Vector2i = info.slope
    for col in range(256):
        var x := offset.x + (col & 15)
        var z := offset.y + (col >> 4)
        var h: int = heights[col]
        var floor_cell := surface(gen,center,slope,plots,radius,info.biome,x,z,h)
        var y := floor_cell.x
        if y < 0:
            continue
        var paving := floor_cell.y
        var bridge := paving == Ids.PLANKS
        if not bridge or (x%4 == 0 and z%4 == 0):
            for layer in range(maxi(1,mini(y,h)-2),y):
                blocks[col+(layer<<8)] = Ids.TIMBER if bridge else Ids.DIRT
        blocks[col+(y<<8)] = paving
        for layer in range(y+1,mini(128,maxi(h,y)+18)):
            blocks[col+(layer<<8)] = Ids.AIR
    if maxi(absi(offset.x+8),absi(offset.y+8)) <= 15:
        _orient(center,Vector2i.DOWN)
        _plaza()
        if info["size"] >= 3:
            _watch_posts()
    for cell: Vector2i in plots:
        var d := cell * LOT - offset
        if d.x < -6 or d.y < -6 or d.x > 21 or d.y > 21:
            continue
        var plot: Array = plots[cell]
        _orient(plot[0],plot[1])
        _build_plot(info, plot)

    _street_lights(info)


func _street_lights(info: Dictionary) -> void:
    var radius: int = info.radius
    var center: Vector3i = info.center
    var slope: Vector2i = info.slope
    var x0 := -radius
    var z0 := -radius
    var x1 := radius
    var z1 := radius
    if not _capture:
        x0 = maxi(x0,_origin.x-center.x)
        z0 = maxi(z0,_origin.y-center.z)
        x1 = mini(x1,_origin.x-center.x+15)
        z1 = mini(z1,_origin.y-center.z+15)
    _orient(center,Vector2i.DOWN)
    for x in range(x0,x1+1):
        if posmod(x,14) not in [2,7]:
            continue
        for z in range(z0,z1+1):
            if posmod(z,14) not in [2,7] or (posmod(z,14)==2 and posmod(x,14)==2):
                continue
            var y := _grade(x,slope.x)+_grade(z,slope.y)
            _put(x,y,z,Ids.FENCE)
            _put(x,y+1,z,Ids.FENCE)
            _put(x,y+2,z,Ids.LANTERN)


func _orient(anchor: Vector3i, front: Vector2i) -> void:
    _base = anchor
    _front = front
    _side = Vector2i(front.y,-front.x)


# Consulta apenas o lote do recipiente na primeira abertura ou quebra.
func storage_role(gen, pos: Vector3i, id: int) -> String:
    var town := plan(gen, Vector2i(pos.x >> 8, pos.z >> 8))
    if town.is_empty():
        return ""
    var delta: Vector3i = pos - town.center
    var lot := Vector2i(floori((delta.x + 7) / 14.0), floori((delta.z + 7) / 14.0))
    if not town.plots.has(lot):
        return ""
    var plot: Array = town.plots[lot]
    var role: String = town.roles[plot[2]]
    _orient(plot[0], plot[1])
    var rel := pos - _base
    var local := Vector3i(rel.x*_side.x + rel.z*_side.y, rel.y, rel.x*_front.x + rel.z*_front.y)
    var storage := _storage(role, _width(role, plot[3]))
    return role if storage.get(local) == id else ""


static func _width(role: String, style: int) -> int:
    return 3 if role in ["Moinho","Torre"] else 3 + style%2


# Mesmas posições para geração e saque. A consulta não reconstrói o prédio.
static func _storage(role: String, w: int) -> Dictionary:
    var result := {}
    if role in ["Cais", "Mercado"]:
        for x in [-3,-2,-1,1,2,3]:
            result[Vector3i(x,0,0)] = Ids.BARREL if role == "Cais" else Ids.CRATE
    elif role not in ["Fazenda","Apiário"]:
        result[Vector3i(w-1,0,2)] = Ids.BARREL
        if role in ["Torre","Moinho","Prefeitura","Sobrado"]:
            result[Vector3i(w-1,4,1)] = Ids.CHEST
        elif role == "Casa":
            result[Vector3i(-w+1,0,-2)] = Ids.CHEST
        else:
            result[Vector3i(-w+1,0,1)] = Ids.CRATE
    return result


func _put(x:int,y:int,z:int,id:int) -> void:
    var lx := _base.x + x*_side.x + z*_front.x - _origin.x
    var lz := _base.z + x*_side.y + z*_front.y - _origin.y
    var height := _base.y + y
    if _capture:
        var pos := Vector3i(lx,height,lz)
        if id == Ids.AIR:
            _pieces.erase(pos)
        else:
            _pieces[pos] = id
        return
    if lx >= 0 and lx < 16 and lz >= 0 and lz < 16 and height > 0 and height < 128:
        _blocks[lx+(lz<<4)+(height<<8)] = id


func _watch_posts() -> void:
    for side in [-1,1]:
        var px: int = side * 5
        for x in range(px-1, px+2):
            for z in range(-1,2):
                if x != px and z != 0:
                    for y in range(-1,3):
                        _put(x,y,z,Ids.TIMBER)
                _put(x,3,z,Ids.PLANKS)
        _put(px,2,0,Ids.LANTERN)
        for z in [-1,1]:
            _put(px,4,z,Ids.FENCE)
            _put(px+side,4,z,Ids.FENCE)


func _plaza() -> void:
    # Poço coberto, bancos e luminárias em torno do eixo livre.
    for x in range(-1,2):
        for z in range(-1,2):
            _put(x-3,0,z-3,Ids.WATER if x == 0 and z == 0 else Ids.COBBLE)
            _put(x-3,4-absi(x),z-3,Ids.ROOF_TILE)
    for side in [-1,1]:
        for y in range(1,3):
            _put(-3+side,y,-3,Ids.TIMBER)
        for z in [-5,5]:
            for y in range(3):
                _put(side*5,y,z,Ids.FENCE)
            _put(side*5,3,z,Ids.LANTERN)
        _put(side*4,0,2,Ids.BENCH)
        _put(side*4,0,3,Ids.BENCH)


# Cabeceiras em coordenadas do lote. Os pés apontam para o corredor central.
static func beds_for(role: String, w: int) -> Array:
    if role in ["Fazenda","Apiário","Cais","Mercado"]:
        return []
    if role in ["Torre","Moinho","Prefeitura","Sobrado"]:
        return [Vector3i(w-1,4,2),Vector3i(w-1,4,0),Vector3i(w-1,0,1)]
    if role in ["Celeiro","Estábulo"]:
        return [Vector3i(w-1,0,1)]
    return [Vector3i(1-w,0,2),Vector3i(w-1,0,1),Vector3i(w-1,0,-1)]


func _bed(x: int, y: int, z: int, toward: int) -> void:
    var direction := Vector3i(_side.x,0,_side.y) * toward
    _put(x,y,z,Ids.BED)
    _put(x+toward,y,z,Ids.BED_END+Ids.BED_DIR.find(direction))


func _build_plot(info: Dictionary, plot: Array) -> void:
    var role := String(info.roles[plot[2]])
    if int(info.get("enchanter_lot", -1)) == int(plot[2]):
        var kind := String(info.get("enchanter_kind", ""))
        if kind in ["cleric", "mage"]:
            EnchanterHouses.build(kind, int(info["enchanter_variant"]), _put, _bed)
            return
    _build(role, info.biome, plot[3])
    if role == "Fazenda" and info.get("farm_water", false):
        # Duas fontes contidas em terra, sem molhar o corredor de trabalho central.
        for side in [-3, 3]:
            _put(side, -2, 0, Ids.DIRT)
            _put(side, -1, 0, Ids.WATER)
            _put(side, 0, 0, Ids.AIR)


func _build(role:String, biome:int, style:int) -> void:
    var woods := biome in [Ids.BIOME_FOREST,Ids.BIOME_DENSE_FOREST]
    var arid := biome in [Ids.BIOME_SAVANNA,Ids.BIOME_DESERT]
    var wall := Ids.BEIGE_PLASTER if arid or style%3 == 0 else Ids.PLASTER
    var frame := Ids.CHERRY_LOG if biome == Ids.BIOME_CHERRY else Ids.TIMBER
    var roof := Ids.THATCH if arid or style%4 == 0 else Ids.ROOF_TILE
    if biome == Ids.BIOME_MEADOW:
        roof = Ids.THATCH
        wall = Ids.PLASTER
    if biome == Ids.BIOME_LAVENDER:
        roof = Ids.ROOF_TILE
        wall = Ids.PLASTER
        frame = Ids.CHERRY_LOG
    if biome == Ids.BIOME_SWAMP:
        roof = Ids.THATCH
        wall = Ids.PLANKS
        frame = Ids.LOG_PINE
    if biome == Ids.BIOME_AUTUMN:
        frame = Ids.LOG_OAK
        roof = Ids.ROOF_TILE
    if biome == Ids.BIOME_FUNGI:
        roof = Ids.MUSHROOM_CAP
        frame = Ids.MUSHROOM_STEM
    if woods:
        frame = Ids.LOG_PINE
        wall = Ids.PLANKS
    if biome == Ids.BIOME_MOUNTAINS:
        wall = Ids.COBBLE
        roof = Ids.LOG_PINE
    var w := _width(role, style)
    var storage := _storage(role, w)
    for pos: Vector3i in storage:
        _put(pos.x,pos.y,pos.z,storage[pos])
    if role in ["Fazenda","Apiário","Cais","Mercado"]:
        _yard(role,roof)
        return
    var top := 4 if role not in ["Sobrado","Prefeitura","Torre","Moinho"] else 7
    var open := role in ["Estábulo","Celeiro"]
    if role == "Moinho":
        _mill_shell()
    else:
        _house_shell(w,top,open,role,frame,wall,roof,style)
    if top == 7:
        # A parte alta da escada aponta para -Z no mundo em todas as fachadas.
        for step in range(4):
            var sx := -w+1 if _front.x == 0 else _side.y * (1-step)
            var sz := _front.y * (1-step) if _front.x == 0 else -2
            for y in range(step):
                _put(sx,y,sz,Ids.PLANKS)
            _put(sx,step,sz,Ids.STAIRS)
            if step < 3:
                _put(sx,3,sz,Ids.AIR)
        # Alas de dormir e de escrita. A faixa central liga escada e baú.
        _put(w-1,4,-1,Ids.POT)
        _put(-1,4,0,Ids.TABLE)
        _put(-1,4,1,Ids.CHAIR)
        for x in range(1-w,w):
            _put(x,7,0,frame)
        _put(0,6,0,Ids.LANTERN)
        for z in range(-1,3):
            _put(0,3,z,Ids.BRICKS if z in [-1,2] else Ids.TIMBER)
        _put(-1,0,0,Ids.TABLE)
        _put(-1,0,1,Ids.CHAIR)
    else:
        _put(-1,0,0,Ids.TABLE)
        _put(-1,0,-1,Ids.CHAIR)
    if role == "Casa":
        _put(-w+1,1,-2,Ids.CABINET)
        _put(w-1,1,2,Ids.BOOKCASE)
    for bed: Vector3i in beds_for(role,w):
        _bed(bed.x,bed.y,bed.z,-signi(bed.x))
    if role in ["Ferraria","Padaria","Taverna"]:
        _put(0,0,-2,Ids.FURNACE)
        for y in range(top+w+2):
            _put(1,y,-2,Ids.BRICKS)
        _put(-w+1,0,-1,Ids.WORKBENCH)
    elif role == "Carpintaria":
        _put(0,0,-2,Ids.WORKBENCH)
    elif open:
        for x in range(-w+1,w):
            _put(x,0,-2,Ids.HAY)


func _mill_shell() -> void:
    # O lote preserva os dois andares habitáveis, as camas e o estoque do moleiro.
    # A planta da torre aponta para +X. O lote aponta para +Z no referencial local.
    for row: Array in MILL.blocks:
        var x := -int(row[2])
        var y := int(row[1])-1
        var z := int(row[0])+4
        if y in [4,5,6] and absi(x)<=2 and absi(z)<=2:
            continue
        if int(row[3])==Ids.WORKBENCH:
            # Bancada sob a janela do fundo, sem interferir com a escada.
            _put(0,0,-2,Ids.WORKBENCH)
            continue
        if y in [0,1,2] and absi(x)<=3 and absi(z)<=3:
            continue
        _put(x,y,z,int(row[3]))
    # O sobrado da vila tem o piso um bloco abaixo da viga original.
    for x in range(-2,3):
        for z in range(-2,3):
            _put(x,3,z,Ids.PLANKS)
    _put(0,2,3,Ids.LANTERN)
    if _capture:
        for side in [-1,1]:
            for step in range(1,6):
                _put(step*side,8,5,Ids.TIMBER)
                _put(0,8+step*side,5,Ids.TIMBER)
                if step>=2:
                    _put(step*side,8+side,5,Ids.PLASTER)
                    _put(-side,8+step*side,5,Ids.PLASTER)


func _house_shell(w: int,top: int,open: bool,role: String,frame: int,wall: int,roof: int,style: int) -> void:
    for x in range(-w,w+1):
        for z in range(-3,4):
            _put(x,-1,z,Ids.COBBLE if role=="Ferraria" else Ids.PLANKS)
            if absi(x) < w and absi(z) < 3:
                if top == 7:
                    _put(x,3,z,Ids.PLANKS)
                continue
            for y in range(top):
                if z == 3 and absi(x) <= (1 if open else 0) and y < 3:
                    continue
                var id := wall
                if y == 0:
                    id = Ids.COBBLE
                if y == top-1 or y == 3 or (absi(x)==w and absi(z)==3):
                    id = frame
                elif y in [1,2,5] and (absi(x)==w and z==0 or absi(z)==3 and absi(x)==w-1):
                    id = Ids.GLASS
                _put(x,y,z,id)
    if not open:
        _put(0,0,3,Ids.DOOR_OPEN if _front.x == 0 else Ids.DOOR_X_OPEN)
        _put(0,1,3,Ids.DOOR_TOP_OPEN if _front.x == 0 else Ids.DOOR_X_TOP_OPEN)
    for x in range(-w-1,w+2):
        var ridge := w+1-absi(x)
        for z in range(-4,5):
            if role == "Torre":
                _put(x,top,z,Ids.COBBLE)
                if (absi(z)==4 or absi(x)==w+1) and (x+z)%2==0:
                    _put(x,top+1,z,Ids.COBBLE)
                continue
            _put(x,top+ridge-1,z,roof)
            if absi(z)==3:
                for y in range(ridge-1):
                    _put(x,top+y,z,frame if x==0 else wall)
    for side in [-1,1]:
        for y in range(4):
            _put(side*w,y,4,frame)
        _put(side*w,4,4,roof)
        _put(side*(w-1),0,4,Ids.POT)
        if role == "Prefeitura":
            for level in range(3,6):
                _put(side*w,level,4,Ids.CHERRY_LEAVES if style%2 else Ids.MUSHROOM_CAP)
    for x in range(-w+1,w):
        _put(x,3,4,frame)
    _put(0,2,4,Ids.LANTERN)


func _yard(role:String, roof:int) -> void:
    for x in range(-4,5):
        for z in range(-4,5):
            if absi(x)==4 or absi(z)==4:
                if z != 4 or absi(x)>1:
                    _put(x,0,z,Ids.FENCE)
            elif role=="Fazenda" and x!=0:
                _put(x,-1,z,Ids.DIRT)
                _put(x,0,z,Ids.WHEAT)
            elif role=="Apiário" and absi(x)==2:
                _put(x,0,z,Ids.HIVE if z%3==0 else Ids.FLOWER_YELLOW)
            elif role in ["Cais","Mercado"]:
                _put(x,-1,z,Ids.PLANKS)
                if absi(x)==3 and absi(z)==2:
                    for y in range(3):
                        _put(x,y,z,Ids.TIMBER)
                if absi(z)<=2:
                    _put(x,3,z,roof if x%2==0 else Ids.PLASTER)
    if role in ["Fazenda","Apiário"]:
        _put(2,0,5,Ids.BARREL)
    if _front.x == 0 and role in ["Fazenda","Apiário"]:
        _put(0,0,4,Ids.GATE_OPEN)
    _put(3,1,4,Ids.LANTERN)
