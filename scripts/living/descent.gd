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
static var _images: Array = []
static var _textures := {}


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
            return "Você restaurou o Jardim Petrificado."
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


## Marcos da trilha na espiral e nas duas curvas do tesouro. O ponto mais
## próximo permite retomar a rota depois de sair, morrer ou usar um atalho.
static func waypoint(p: Vector3, index: int, state: int) -> Vector3:
    var goal := target(index,state)
    var path: Array = DATA.approach.duplicate()
    if index or state>0:
        path.append(Village.BELL.key)
    if index or state>1:
        path.append(Village.BELL.arena)
    if index:
        path.append_array(DATA.turns)
    if p.x < -103 and p.z < -32 and p.y < 40:
        if not index:
            return point(DATA.turns.back())
        return goal if absf(p.z-goal.z)<14 else Vector3(-111.5,goal.y,goal.z)
    if not index and p.x < -96 and p.z < -17:
        return point(DATA.turns[1] if p.x < -102 else DATA.turns[0])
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
            if p.distance_squared_to(b)<6.25:
                chosen = point(path[i+2]) if i+2 < path.size() else goal
    return chosen
