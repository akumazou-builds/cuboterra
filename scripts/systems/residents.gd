extends Node3D
## A população é derivada da seed. Só há atores na área simulada da povoação.
const Villages = preload("res://scripts/voxel/villages.gd")
const Market = preload("res://scripts/living/village.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Resident = preload("res://scripts/systems/resident.gd")
const ENCHANTER_RARITY := 12
const JOBS := {"Casa":"Costureira", "Sobrado":"Tintureiro", "Fazenda":"Lavrador", "Moinho":"Moleiro",
    "Ferraria":"Ferreiro", "Mercado":"Mercador", "Taverna":"Taberneira", "Padaria":"Padeira",
    "Celeiro":"Lavrador", "Estábulo":"Tratador", "Carpintaria":"Carpinteiro", "Prefeitura":"Escrivã",
    "Torre":"Vigia", "Apiário":"Apicultor", "Cais":"Pescador"}
# Pares em torno dos caminhos, fora do poço, bancos e postes.
const MEETINGS := [
    Vector3i(-4,0,0), Vector3i(-2,0,1),
    Vector3i(1,0,-4), Vector3i(2,0,-2),
    Vector3i(1,0,3), Vector3i(-1,0,4)
]
const FIRST := ["Bento", "Malva", "Dália", "Lino", "Nilo", "Quim", "Bel", "Amora", "Tito", "Mira", "Rui", "Amélia", "Ciro"]
const FAMILY := ["Fagulha", "Pomar", "Serrim", "do Vale", "Trança", "de Melo", "Figo", "Pinhão", "Ribeira", "Candeia", "do Prado"]
var game: Node
var archers: Array[Node3D] = []
var knights: Array[Node3D] = []
var _buckets := {}
var people: Dictionary = {}
var info: Dictionary = {}
var _region := Vector2i(999999,999999)
var _zone := Vector2i(999999,999999)
var _near := Vector3i(999999,999999,999999)
var production = preload("res://scripts/systems/village_work.gd").new()
var closing := {}
var alarm_until := 0.0
var _rooms: Array[Dictionary] = []
var _enchanter: Dictionary = {}
var _pending: Array[int] = []
var _jobs: Array[Node3D] = []
var _refresh := true
var _phase := -1
var _voice := AudioStreamPlayer3D.new()
var _hello: AudioStreamWAV
var _talk_after := 0.0


static func _age(index: int) -> String:
    return "criança" if index % 7 == 4 else ("idoso" if index % 9 == 6 else "adulto")


static func profile(seed_value: int, region: Vector2i, index: int) -> Dictionary:
    var rng := RandomNumberGenerator.new()
    rng.seed = hash([seed_value, region, index])
    var age := _age(index)
    var mood := rng.randi_range(0,3)
    @warning_ignore("integer_division")
    var family: int = (index / 3 + absi(region.x + region.y + seed_value)) % FAMILY.size()
    var who: String = FIRST[(index + seed_value) % FIRST.size()] + " " + FAMILY[family]
    # Cores estáveis, sem consumir o gerador dos atributos e das rotas.
    var livery := ["315d80","8c393f","39735a","694478","975626"]
    var eyes := ["54352d","314f49","405b79","704329","485033"]
    return {"livery":Color(livery[hash([seed_value,region])%livery.size()]),
        "iris":Color(eyes[hash([seed_value,index,region])%eyes.size()]),"full_name":who, "index":index, "age":age, "job":"Aprendiz" if age == "criança" else "Lavrador",
        "height":rng.randf_range(1.06,1.27) if age == "criança" else rng.randf_range(1.55,1.95),
        "width":rng.randf_range(.36,.56), "skin":Color(["#c88b61","#8d5039","#f2b379","#a36e49","#f2c196"][rng.randi_range(0,4)]),
        "tunic":Color(["#ac4238","#52734a","#277875","#565c8b","#925873","#c88030"][rng.randi_range(0,5)]),
        "hair":Color("#e5d6bf") if age == "idoso" else Color(["#69361f","#302326","#b85232","#c69046"][rng.randi_range(0,3)]),
        "style":rng.randi_range(1 if age=="criança" else 0,3), "nose":rng.randf_range(.05,.11),
        "brow":float(mood-1)*.008, "temperament":["tímido","alegre","sério","curioso"][mood],
        "greeting":["Ah… olá!", "Que alegria te ver!", "Boa viagem.", "De onde você vem?"][mood]}


func setup(session: Node) -> void:
    game = session
    game.mobs.village = self
    game.world.block_changed.connect(_production_changed)
    game.world.simulation_activated.connect(_activated)
    game.world.surface_window_changed.connect(_window)
    _voice.bus = "SFX"
    _voice.unit_size = 3.0
    _voice.max_distance = 9
    _voice.volume_db = -6
    add_child(_voice)


func _production_changed(p: Vector3i, _old: int, id: int) -> void:
    if id != Ids.FULL_HIVE or not production.hives.has(p):
        return
    var actor = people.get(production.hives[p])
    if actor != null and actor.phase==1 and not actor.busy and actor._flee<=0 and actor.work_queue.is_empty() and actor.hp>0:
        actor.choose(1)


func close_later(p: Vector3i, attempts := 6) -> void:
    if closing.has(p):
        return
    closing[p] = true
    get_tree().create_timer(.65,false).timeout.connect(_close_door.bind(p,attempts))


func _close_door(p: Vector3i, attempts: int) -> void:
    closing.erase(p)
    if not game.world.is_simulation_active(p.x,p.z):
        return
    var id: int = game.world.get_block(p.x,p.y,p.z)
    if Ids.panel_base(id) not in [Ids.DOOR_OPEN,Ids.DOOR_X_OPEN]:
        return
    game.interaction._toggle_panel(p,id,false)
    if attempts>0 and game.world.get_block(p.x,p.y,p.z)==id:
        close_later(p,attempts-1)


func _window() -> void:
    _refresh = true


func _activated(key: Vector2i) -> void:
    if not info.is_empty() and Vector2i(info.center.x >> 4, info.center.z >> 4).distance_squared_to(key) <= 32:
        _refresh = true


func _process(_delta: float) -> void:
    if not game.started:
        return
    var at := Vector3i(game.player.position.floor())
    var zone := Vector2i(at.x >> 4,at.z >> 4)
    if _refresh or zone != _zone:
        _zone = zone
        _refresh = false
        _sync(at)
    if info.is_empty():
        return
    var hour: float = game.sky.time_of_day * 24.0
    var turn := 0 if game.weather.kind == 3 or hour < 5 or hour >= 19 else (1 if (hour >= 7 and hour < 12) or (hour >= 14 and hour < 18) else 2)
    if turn == 2 and hour >= 18.5:
        turn = 3 if hour < 18.75 else 4
    if turn != _phase:
        _phase = turn
        for person in people.values():
            _assign_turn(person)
    if not _pending.is_empty():
        _spawn(_pending.pop_back())
        if _pending.is_empty():
            _encounter()
    if not _jobs.is_empty():
        var next = _jobs.pop_front()
        if is_instance_valid(next) and not next.is_queued_for_deletion():
            next.plan()
    if alarm_until > 0.0:
        if not wanted():
            alarm_until = 0.0
        elif at != _near:
            for guard in knights + archers:
                guard.defend(game.player)
    if at != _near:
        _near = at
        _encounter()


func _sync(at: Vector3i) -> void:
    var living: bool = game.world.get("living") == true
    var region := Vector2i.ZERO if living else Vector2i(at.x >> 8, at.z >> 8)
    if region != _region:
        alarm_until = 0.0
        _region = region
        info = Market.town() if living else Villages.plan(game.world.generator, region)
        _clear()
    if info.is_empty():
        return
    var center: Vector3i = info.center
    if not game.world.is_simulation_active(center.x,center.z) or game.world.get_block(center.x,center.y-1,center.z) != Ids.COBBLE:
        _clear()
        return
    if knights.is_empty():
        _post_knights(center)
        if living:
            production.game = game
        else:
            _assign_rooms()
            production.index(game,info)
        var generator = game.world.generator
        var layout := int(generator.enchanter_layout) if "enchanter_layout" in generator else 0
        _enchanter = select_enchanter(game.world.seed_value, _region, info, production, _rooms, layout)
    _sync_archers(center)
    _pending.clear()
    for i in range(info.population):
        var door: Vector3i = _rooms[i].door if i < _rooms.size() else info.homes[i % info.homes.size()]
        var active: bool = game.world.is_simulation_active(door.x,door.z) and door.distance_squared_to(at) < 72*72
        if people.has(i):
            var cell := Vector3i(people[i].position.floor())
            if not active or not game.world.is_simulation_active(cell.x,cell.z):
                untrack(people[i])
                people[i].queue_free()
                people.erase(i)
        elif active:
            _pending.append(i)


func _post_knights(center: Vector3i) -> void:
    for side in [-1, 1]:
        var post := center + Vector3i(side * 3, 0, -side)
        var who := profile(game.world.seed_value, _region, 80 + knights.size())
        who.age = "adulto"
        who.height = 1.88
        who.width = 0.51
        who.job = "Cavaleiro"
        who.style = 3
        who.tunic = Color("#295780") if side < 0 else Color("#943a39")
        var knight := Resident.new()
        add_child(knight)
        knight.setup(self, who, post, post, post, post)
        knight.choose(1)
        knights.append(knight)


func _sync_archers(center: Vector3i) -> void:
    if int(info.get("size",0)) < 3:
        return
    for side in [-1, 1]:
        var post := center + Vector3i(side * 5, 4, 0)
        var present := false
        var active: bool = game.world.is_simulation_active(post.x, post.z) and game.world.get_block(post.x, post.y-1, post.z) == Ids.PLANKS
        for actor in archers:
            if actor.home != post:
                continue
            present = true
            if not active:
                untrack(actor)
                actor.queue_free()
                archers.erase(actor)
            break
        if not active or present or game.world.is_solid(post.x,post.y,post.z) or game.world.is_solid(post.x,post.y+1,post.z):
            continue
        var who := profile(game.world.seed_value, _region, 83 + side)
        who.job = "Arqueiro"
        who.age = "adulto"
        who.height = 1.78
        who.tunic = Color("#33755b")
        var archer := Resident.new()
        add_child(archer)
        archer.setup(self, who, post, post, post, post)
        archer.choose(1)
        archers.append(archer)


func _clear() -> void:
    for archer in archers:
        archer.queue_free()
    archers.clear()
    production.plots.clear()
    production.hives.clear()
    _rooms.clear()
    _enchanter.clear()
    for knight in knights:
        knight.queue_free()
    knights.clear()
    _buckets.clear()
    for actor in people.values():
        actor.queue_free()
    people.clear()
    _jobs.clear()
    _pending.clear()


static func _along(door: Vector3i, center: Vector3i) -> Vector3i:
    return Vector3i.RIGHT if (door.z - center.z) % Villages.LOT != 0 else Vector3i.BACK


static func meeting_point(town: Dictionary, index: int) -> Vector3i:
    var pair := index >> 1
    var side := index & 1
    var pairs := (int(town.population) + 1) >> 1
    var plaza_pairs := mini(MEETINGS.size() >> 1, maxi(1, pairs >> 1))
    if pair < plaza_pairs:
        return town.center + MEETINGS[index]
    # Até duas duplas por fachada nas vilas mais populosas.
    var slot := pair - plaza_pairs
    var lots: int = town.homes.size()
    var door: Vector3i = town.homes[slot % lots]
    var along := _along(door, town.center)
    var offset := -3 if slot + lots < pairs - plaza_pairs else -1
    if slot >= lots:
        offset = 1
    return door + along * (offset + 2 * side)


func _assign_turn(person: Node3D) -> void:
    var turn := _phase
    if turn >= 3:
        var group: int = (int(person.who.index) >> 1) % 3
        turn = 0 if group < _phase - 2 else 2
    if person.phase != turn:
        person.choose(turn)


# Uma vaga por cama, calculada na ativação da vila. Nunca procurar camas no mapa.
func _assign_rooms() -> void:
    _rooms.clear()
    var enchanter_lot := int(info.get("enchanter_lot", -1))
    for plot in info.plots.values():
        var anchor: Vector3i = plot[0]
        var front := Vector3i(plot[1].x,0,plot[1].y)
        var side := Vector3i(front.z,0,-front.x)
        var lot: int = plot[2]
        var role: String = info.roles[lot]
        var width := 3 if lot == enchanter_lot else Villages._width(role, plot[3])
        var first_room := _rooms.size()
        for bed: Vector3i in Villages.beds_for(role, width):
            var head := anchor + side*bed.x + front*bed.z + Vector3i.UP*bed.y
            var dir := -side*signi(bed.x)
            var approach := anchor+Vector3i.BACK*2
            if front.x == 0:
                approach += side * (1 - width)
            else:
                approach -= front*2
            _rooms.append({"lot": lot, "order": _rooms.size() - first_room, "approach": approach,
                "door": anchor + front * 5, "entry": anchor + front * 3, "head": head, "dir": dir, "aisle": head + dir * 2})
            if _rooms.size() >= info.population:
                return


## Um residente comum por vila rara, escolhido depois de reservar todos
## os trabalhadores. O cálculo só ocorre quando a vila é ativada.
static func select_enchanter(seed_value: int, region: Vector2i, town: Dictionary, workers,
        rooms: Array = [], layout: int = 0) -> Dictionary:
    if region == Vector2i.ZERO or town.is_empty():
        return {}
    var population := int(town.population)
    var lot_count: int = town.homes.size()
    if population <= 0 or lot_count == 0:
        return {}
    var kind := String(town.get("enchanter_kind", ""))
    if layout > 0 or not kind.is_empty():
        var lot := int(town.get("enchanter_lot", -1))
        if kind not in ["cleric", "mage", "witch"] or lot < 0 or lot >= lot_count:
            return {}
        if kind == "witch" and int(town.get("biome", -1)) != Ids.BIOME_SWAMP:
            return {}
        # A vaga é a cama real da casa temática, não a lotação por profissão.
        for index in range(mini(population, rooms.size())):
            if rooms[index].get("lot", -1) == lot and _can_enchant_resident(index, town, workers):
                return {"index": index, "role": kind}
        return {}

    # Mundos antigos usam a planta original e os especialistas moram em casas comuns.
    var roll := hash([seed_value, region, 70381])
    if roll % ENCHANTER_RARITY != 0:
        return {}
    var first := hash([seed_value, region, 25163]) % population
    if int(town.get("biome", -1)) == Ids.BIOME_SWAMP:
        kind = "witch"
    else:
        kind = "cleric" if roll % (2 * ENCHANTER_RARITY) == 0 else "mage"
    for offset in range(population):
        var index := (first + offset) % population
        if _can_enchant_resident(index, town, workers):
            return {"index": index, "role": kind}
    return {}


static func _can_enchant_resident(index: int, town: Dictionary, workers) -> bool:
    if _age(index) != "adulto" or workers.dairy == index or workers.forges.has(index) or workers.plots.has(index):
        return false
    # Lotação profissional residencial: nenhum ofício de edifício é substituído.
    return town.roles[index % town.homes.size()] in ["Casa", "Sobrado"]


func _spawn(index: int) -> void:
    var lot: int = index % info.homes.size()
    var door: Vector3i = info.homes[lot]
    var who := profile(game.world.seed_value,_region,index)
    if who.age != "criança":
        who.job = JOBS.get(info.roles[lot],"Lavrador")
    var plaza := meeting_point(info, index)
    var along := _along(door, info.center)
    @warning_ignore("integer_division")
    var member: int = index / info.homes.size()
    var work := door + along * (2 if member == 1 else -2 - member)
    if production.dairy == index:
        who.job = "Ordenhador"
        work = info.center + Vector3i(1,0,4)
    elif production.forges.has(index):
        who.job = "Ferreiro"
        work = production.forges[index][1]
    elif production.plots.has(index):
        var plot: Dictionary = production.plots[index]
        who.job = "Apicultor" if plot.apiary else "Lavrador"
        work = plot.entry
    elif index == int(_enchanter.get("index", -1)):
        who.enchanter = _enchanter.role
        match who.enchanter:
            "cleric":
                who.job = "Clérigo"
                who.tunic = Color("#275c60")
                who.livery = Color("#e3c388")
            "witch":
                who.job = "Bruxa"
                who.tunic = Color("#414c39")
                who.livery = Color("#bd80a7")
            _:
                who.job = "Mago"
                who.tunic = Color("#524376")
                who.livery = Color("#88cfbe")
        work = plaza
    elif who.job in ["Lavrador","Apicultor","Ferreiro"]:
        who.job = "Ajudante"
    door += along * member
    var actor := Resident.new()
    add_child(actor)
    if index < _rooms.size():
        actor.room = _rooms[index]
        door = actor.room.door
    if game.world.get("living") == true:
        work = Market.merchant(who)
    actor.setup(self,who,door,work,plaza,work if who.get("market",false) else door)
    _assign_turn(actor)
    people[index] = actor
    if index == production.dairy:
        var timer := Timer.new()
        actor.add_child(timer)
        timer.timeout.connect(_dairy_round.bind(actor))
        timer.start(12.0)


func _dairy_round(actor) -> void:
    if actor.phase != 1 or actor.hp <= 0 or actor.sleeping or actor._flee>0 or actor.busy or actor._returning:
        return
    actor.work_queue.clear()
    production.seek_cow(actor)
    if not actor.work_queue.is_empty():
        actor.route.clear()
        actor._segments = 0
        actor._stalls = 0
        actor.goal = actor.work_queue.front()[1]
        enqueue(actor)


func enqueue(actor: Node3D) -> void:
    if not _jobs.has(actor):
        if actor.knight or actor._flee > 0.0 or actor._returning:
            _jobs.push_front(actor)
        else:
            _jobs.append(actor)


func arrival(actor: Node3D) -> void:
    if actor.knight:
        return
    if actor.phase == 1 and not actor.work_queue.is_empty():
        production.arrive(actor)
        return
    if actor.phase == 2 and actor.visible:
        var pair: int = int(actor.who.index) ^ 1
        var friend = people.get(pair)
        if is_instance_valid(friend) and friend.visible and friend.position.distance_squared_to(actor.position) < 6.25:
            if actor.who.index < friend.who.index and actor._chat <= 0 and friend._chat <= 0 and not friend.sleeping:
                actor.say("Vai à praça depois do almoço?" if game.sky.time_of_day<.6 else "Já acenderam as lanternas?")
                friend.say("Se a chuva der trégua!" if game.weather.kind!=0 else "Já vou com você.")
            actor.converse(friend.position)
            friend.converse(actor.position)
            if not game.spectator and actor.position.distance_squared_to(game.player.position) < 49 and game.play_time >= _talk_after:
                speak(actor)
    if not game.spectator and game.play_time >= _talk_after and actor.position.distance_squared_to(game.player.position) < 15:
        actor.greet(game.player.eye_position())


# Índice local de células de 8 blocos. Só muda ao atravessar uma borda.
func untrack(actor: Node3D) -> void:
    var bucket: Dictionary = _buckets.get(actor.bucket, {})
    bucket.erase(actor)
    if bucket.is_empty():
        _buckets.erase(actor.bucket)
    for mob in game.mobs.mobs:
        if is_instance_valid(mob) and mob._villager == actor:
            mob.village_dirty = true


func track(actor: Node3D) -> void:
    var cell := Vector2i(floori(actor.position.x) >> 3, floori(actor.position.z) >> 3)
    if cell != actor.bucket or not _buckets.has(cell) or not _buckets[cell].has(actor):
        untrack(actor)
        actor.bucket = cell
        if not _buckets.has(cell):
            _buckets[cell] = {}
        _buckets[cell][actor] = true
    for mob in game.mobs.mobs:
        if is_instance_valid(mob) and mob.position.distance_squared_to(actor.position) <= 13 * 13:
            mob.village_dirty = true


func wanted() -> bool:
    return game.play_time < alarm_until and not game.spectator and not game.stats.dead


func report_attack(victim) -> void:
    alarm_until = game.play_time + 45.0
    for guard in knights + archers:
        if guard.hp > 0:
            guard.defend(game.player)
    if victim.hp > 0:
        victim.say("Socorro! Chamem a guarda!" if not victim.knight else "Pare! A vila está sob nossa proteção.")
    game.hud.add_message("A guarda da vila foi alertada.")


func alert(mob: Node3D) -> Node3D:
    if _buckets.is_empty():
        return null
    for archer in archers:
        archer.defend(mob)
    var nearest: Node3D
    var best := 12.0 * 12.0
    var x := floori(mob.position.x)
    var z := floori(mob.position.z)
    for bx in range((x - 12) >> 3, ((x + 12) >> 3) + 1):
        for bz in range((z - 12) >> 3, ((z + 12) >> 3) + 1):
            var key := Vector2i(bx, bz)
            if not _buckets.has(key):
                continue
            for actor in _buckets[key]:
                var distance: float = actor.position.distance_squared_to(mob.position)
                if distance < best:
                    best = distance
                    nearest = actor
                if distance < 49 and not actor.knight:
                    var ray: Vector3 = actor.position - mob.position
                    if actor.sleeping and not game.world.raycast(mob.position+Vector3.UP,ray,ray.length(),true).is_empty():
                        continue
                    actor.flee(mob.position)
    var center: Vector3 = Vector3(info.center)
    if nearest != null or mob.position.distance_squared_to(center) < 18 * 18:
        for knight in knights:
            knight.defend(mob)
    return nearest


func cell_blocked(pos: Vector3i) -> bool:
    for x in range((pos.x-1) >> 3, ((pos.x+1) >> 3) + 1):
        for z in range((pos.z-1) >> 3, ((pos.z+1) >> 3) + 1):
            for actor in _buckets.get(Vector2i(x,z), {}):
                if actor.body.intersects_cell(pos.x,pos.y,pos.z):
                    return true
    return false


func _encounter() -> void:
    if game.spectator:
        return
    var nearest: Node3D
    var best := 15.0
    for actor in people.values():
        var distance: float = actor.position.distance_squared_to(game.player.position)
        if actor.visible and not actor.sleeping and distance < best:
            nearest = actor
            best = distance
    if nearest != null and game.play_time > _talk_after:
        nearest.greet(game.player.eye_position())


func speak(actor: Node3D) -> void:
    if _hello == null:
        _hello = _make_voice()
    _talk_after = game.play_time + 3.0
    _voice.position = actor.position + Vector3.UP * actor.who.height * .81
    _voice.pitch_scale = 1.72 / actor.who.height
    _voice.stream = _hello
    _voice.play()


func _make_voice() -> AudioStreamWAV:
    var pcm := PackedByteArray()
    pcm.resize(7200)
    var angle := 0.0
    for i in range(3600):
        var t := i / 8000.0
        var u := fposmod(t,.225)/.225
        angle += TAU * ((158.0 if t < .225 else 209.0) + sin(PI*u)*30.0) / 8000.0
        var wave := sin(angle) + .32*sin(angle*2.0) + .46*sin(angle*(3 if t < .225 else 4)) + .18*sin(angle*7.0)
        pcm.encode_s16(i*2,roundi(13100.0 * wave * sin(PI*u)))
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = 8000
    stream.data = pcm
    return stream
