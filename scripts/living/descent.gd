extends RefCounted
## Uma leitura do manifesto. Não há um segundo inventário nem novas concessões.
const Realms = preload("res://scripts/living/realms.gd")
const Village = preload("res://scripts/living/village.gd")
const Brocaco = preload("res://scripts/core/brocaco_progress.gd")
const Rite = preload("res://scripts/core/odran_ritual_progress.gd")
const Odran = preload("res://scripts/core/odran_progress.gd")
const Victories = [
    preload("res://scripts/core/dona_brota_progress.gd"),
    preload("res://scripts/core/vitral_progress.gd"),
    preload("res://scripts/core/barao_progress.gd"),
    preload("res://scripts/core/ferrum_progress.gd"),
    preload("res://scripts/core/ardelume_progress.gd")
]
const MINE_ID := "-1,-1"
const ACTIONS := ["Buscar a chave","Desafiar","Selo no pedestal","Selo registrado"]
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/descent.json"))
static var _textures := {}
static var _images: Array = []
static var _home_texture: Texture2D
static var _exit_paths := {}


static func home_icon() -> Texture2D:
    if _home_texture == null:
        var image := Image.create(16,16,false,Image.FORMAT_RGBA8)
        for y in 16:
            for x in 16:
                var key: String = DATA.homeIcon[y][x]
                if DATA.ink.has(key):
                    image.set_pixel(x,y,Color(DATA.ink[key]))
        _home_texture = ImageTexture.create_from_image(image)
    return _home_texture


static func portrait(index: int) -> Texture2D:
    if not _textures.has(index):
        if _images.is_empty():
            _images = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/portraits.json"))
        var img := Image.new()
        if img.load_png_from_buffer(Marshalls.base64_to_raw(_images[index])) != OK:
            return null
        _textures[index] = ImageTexture.create_from_image(img)
    return _textures[index]


static func region(hall: Dictionary) -> Vector2i:
    return Vector2i(int(hall.at[0]) >> 7, int(hall.at[2]) >> 7)


## 0 = chave ou ritual fechado, 1 = duelo, 2 = saque, 3 = concluído.
static func read(meta: Dictionary) -> Array:
    var mask := Rite.mask(meta)
    var keys: Variant = meta.get("brocaco_keys",{})
    var result := [int(keys is Dictionary and keys.get(MINE_ID)==true)]
    if Brocaco.is_pending(meta,MINE_ID):
        result[0] = 2
    if mask & 1:
        result[0] = 3
    for i in Victories.size():
        var taken := bool(mask & (2 << i))
        var won: bool = Victories[i].is_defeated(meta,region(Realms.DATA.halls[i]))
        result.append(3 if taken else (2 if won else 1))
    var garden := region(Realms.DATA.halls[5])
    result.append(3 if Odran.is_defeated(meta,garden) else int(Rite.is_armed(meta,garden)))
    return result


static func next(states: Array) -> int:
    var pending := states.find(2)
    if pending >= 0:
        return pending
    for i in 6:
        if states[i] != 3:
            return i
    return 6


static func boss(index: int) -> String:
    return "Brocaço" if index == 0 else Realms.DATA.halls[index-1].boss


static func room(index: int) -> String:
    return "Mina do Sino Partido" if index == 0 else Realms.DATA.halls[index-1].name


static func action(index: int, state: int) -> String:
    if index==6 and state!=1:
        return "Pórtico restaurado" if state==3 else "Abrir o ritual"
    return ACTIONS[state]


static func clue(index: int, state: int) -> String:
    if index==6:
        if state==3:
            return "O Jardim floresceu. Na praça da vila, abra o diário e toque o sino."
        return "O ritual está aberto. Use o altar leste do Jardim." if state else "Registre os seis selos e use o altar oeste do Jardim."
    if state==2:
        return "Use o pedestal dourado com espaço livre na mochila."
    if state==3:
        return "O selo já conta para o ritual, mesmo fora da mochila."
    if index==0:
        return "Entre pelo portão aberto e atravesse a arena." if state else "Desça a espiral da mina. A chave fica a oeste da Galeria Perdida."
    return "Do tesouro, vire ao norte, a oeste e ao norte de novo." if index==1 else "Siga para norte pela passagem entre os salões."


static func point(a: Array) -> Vector3:
    return Vector3(a[0]+.5,a[1],a[2]+.5)


static func target(index: int, state: int) -> Vector3:
    if index == 0:
        return point(Village.BELL[["key","arena","treasure","treasure"][state]])
    var hall: Dictionary = Realms.DATA.halls[index-1]
    var offset: Array = [-5,0] if index==6 and not state else DATA.pages[index].get("prize" if state==2 else "altar")
    return point(hall.at)+Vector3(offset[0],0,offset[1])


## A ida e a volta passam pelos mesmos cotovelos. O anel de manutenção
## contorna a arena depois da vitória. A margem oeste evita o poço do Barão.
static func _passage(bypass: bool) -> Array:
    var path: Array = DATA.approach.duplicate()
    if bypass:
        path.append_array(DATA.bypass)
        path.append_array(DATA.turns.slice(1))
    else:
        path.append(Village.BELL.arena)
        path.append_array(DATA.turns)
    return path


static func _halls(path: Array, count: int) -> void:
    for i in count:
        if i == 2:
            path.append_array(DATA.lakeBank)
        else:
            var at: Array = Realms.DATA.halls[i].at
            path.append([at[0],at[1],at[2]+8])
            path.append(at)
            path.append([at[0],at[1],at[2]-8])


static func homeward(p: Vector3, unlocked: bool, home: Array) -> Vector3:
    var bypass := unlocked and (p.z < -17.0 or p.x < -94.0 or p.x > -78.0)
    if not _exit_paths.has(bypass):
        var path := _passage(bypass)
        _halls(path, Realms.DATA.halls.size())
        path.reverse()
        path.append_array(DATA.plazaRoad)
        _exit_paths[bypass] = path
    return _follow(p, _exit_paths[bypass], point(home))


static func home_hint(at: Vector3) -> String:
    if at.z > 0:
        return "Siga para a praça"
    if at.x > -60:
        return "Suba a espiral"
    if at.z < -145 and at.z > -173:
        return "Contorne o lago"
    if at.z < -24:
        return "Volte pelos salões"
    return "Atalho do sino" if at.z < -18 else "Galeria Perdida"


static func waypoint(p: Vector3, index: int, state: int) -> Vector3:
    var goal := target(index,state)
    if index == 0:
        if p.x < -103 and p.z < -32 and p.y < 40:
            return point(DATA.turns.back())
        if p.x < -96 and p.z < -17:
            return point(DATA.turns[1] if p.x < -102 else DATA.turns[0])
        var path: Array = DATA.approach.duplicate()
        if state > 1:
            path.append(Village.BELL.arena)
        return _follow(p,path,goal)
    var route := _passage(p.x > -78 or (p.z < -17 and p.z > -25))
    _halls(route,index-1)
    var at: Array = Realms.DATA.halls[index-1].at
    if index != 3 and absf(p.z-goal.z)<6. and absf(p.y-at[1])<4.:
        return goal
    if p.z < goal.z and p.y < 40:
        # Um selo pode ter ficado no pedestal de um salão já visitado.
        route = []
        _halls(route,Realms.DATA.halls.size())
        route = route.filter(func(node: Array): return node[2] < at[2]-12)
        route.reverse()
        if index == 3:
            route.append_array([DATA.lakeBank[3],DATA.lakeBank[2],DATA.lakeBank[1]])
    if index != 3 and absf(goal.x-at[0]-.5)>1.:
        route.append([at[0],at[1],goal.z-.5])
    return _follow(p,route,goal)


static func _follow(p: Vector3, path: Array, goal: Vector3) -> Vector3:
    var best := INF
    var chosen := goal
    for i in path.size():
        var a := point(path[i])
        var b := point(path[i+1]) if i+1 < path.size() else goal
        var near := Geometry3D.get_closest_point_to_segment(p,a,b)
        var dist := near.distance_squared_to(p)
        if dist <= best:
            best = dist
            chosen = a if near.is_equal_approx(a) and dist > 25. else b
            if p.distance_squared_to(b)<1.44:
                chosen = point(path[i+2]) if i+2 < path.size() else goal
    return chosen
