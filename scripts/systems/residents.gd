extends Node3D
## A população é derivada da seed. Só há atores na área simulada da povoação.
const Villages = preload("res://scripts/voxel/villages.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Resident = preload("res://scripts/systems/resident.gd")
const JOBS := {"Casa":"Costureira", "Sobrado":"Tintureiro", "Fazenda":"Lavrador", "Moinho":"Moleiro",
    "Ferraria":"Ferreiro", "Mercado":"Mercador", "Taverna":"Taberneira", "Padaria":"Padeira",
    "Celeiro":"Lavrador", "Estábulo":"Tratador", "Carpintaria":"Carpinteiro", "Prefeitura":"Escrivã",
    "Torre":"Vigia", "Apiário":"Apicultor", "Cais":"Pescador"}
const FIRST := ["Bento", "Malva", "Dália", "Lino", "Nilo", "Quim", "Bel", "Amora", "Tito", "Mira", "Rui", "Amélia", "Ciro"]
const FAMILY := ["Fagulha", "Pomar", "Serrim", "do Vale", "Trança", "de Melo", "Figo", "Pinhão", "Ribeira", "Candeia", "do Prado"]
var game: Node
var people: Dictionary = {}
var info: Dictionary = {}
var _region := Vector2i(999999,999999)
var _zone := Vector2i(999999,999999)
var _near := Vector3i(999999,999999,999999)
var _pending: Array[int] = []
var _jobs: Array[Node3D] = []
var _refresh := true
var _phase := -1
var _voice := AudioStreamPlayer3D.new()
var _hello: AudioStreamWAV
var _talk_after := 0.0


static func profile(seed_value: int, region: Vector2i, index: int) -> Dictionary:
    var rng := RandomNumberGenerator.new()
    rng.seed = hash([seed_value, region, index])
    var age := "criança" if index%7 == 4 else ("idoso" if index%9 == 6 else "adulto")
    var mood := rng.randi_range(0,3)
    @warning_ignore("integer_division")
    var family: int = (index / 3 + absi(region.x + region.y + seed_value)) % FAMILY.size()
    var who: String = FIRST[(index + seed_value) % FIRST.size()] + " " + FAMILY[family]
    return {"full_name":who, "index":index, "age":age, "job":"Aprendiz" if age == "criança" else "Lavrador",
        "height":rng.randf_range(1.06,1.27) if age == "criança" else rng.randf_range(1.55,1.95),
        "width":rng.randf_range(.36,.56), "skin":Color(["#c88b61","#8d5039","#f2b379","#a36e49","#f2c196"][rng.randi_range(0,4)]),
        "tunic":Color(["#ac4238","#52734a","#277875","#565c8b","#925873","#c88030"][rng.randi_range(0,5)]),
        "hair":Color("#e5d6bf") if age == "idoso" else Color(["#69361f","#302326","#b85232","#c69046"][rng.randi_range(0,3)]),
        "style":rng.randi_range(1 if age=="criança" else 0,3), "nose":rng.randf_range(.05,.11),
        "brow":float(mood-1)*.008, "temperament":["tímido","alegre","sério","curioso"][mood],
        "greeting":["Ah… olá!", "Que alegria te ver!", "Boa viagem.", "De onde você vem?"][mood]}


func setup(session: Node) -> void:
    game = session
    game.world.simulation_activated.connect(_activated)
    game.world.surface_window_changed.connect(_window)
    _voice.bus = "SFX"
    _voice.unit_size = 3.0
    _voice.max_distance = 9
    _voice.volume_db = -6
    add_child(_voice)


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
    var turn := 0 if game.weather.kind == 3 or hour < 5 or hour >= 21 else (1 if (hour >= 7 and hour < 12) or (hour >= 14 and hour < 18) else 2)
    if turn != _phase:
        _phase = turn
        for person in people.values():
            person.choose(turn)
    if not _pending.is_empty():
        _spawn(_pending.pop_back())
        if _pending.is_empty():
            _encounter()
    elif not _jobs.is_empty():
        var next = _jobs.pop_front()
        if is_instance_valid(next) and not next.is_queued_for_deletion():
            next.plan()
    if at != _near:
        _near = at
        _encounter()


func _sync(at: Vector3i) -> void:
    var region := Vector2i(at.x >> 8, at.z >> 8)
    if region != _region:
        _region = region
        info = Villages.plan(game.world.generator, region)
        _clear()
    if info.is_empty():
        return
    var center: Vector3i = info.center
    if not game.world.is_simulation_active(center.x,center.z) or game.world.get_block(center.x,center.y-1,center.z) != Ids.COBBLE:
        _clear()
        return
    _pending.clear()
    for i in range(info.population):
        var door: Vector3i = info.homes[i % info.homes.size()]
        var active: bool = game.world.is_simulation_active(door.x,door.z) and door.distance_squared_to(at) < 72*72
        if people.has(i):
            var cell := Vector3i(people[i].position.floor())
            if not active or not game.world.is_simulation_active(cell.x,cell.z):
                people[i].queue_free()
                people.erase(i)
        elif active:
            _pending.append(i)


func _clear() -> void:
    for actor in people.values():
        actor.queue_free()
    people.clear()
    _jobs.clear()
    _pending.clear()


func _spawn(index: int) -> void:
    var lot: int = index % info.homes.size()
    var door: Vector3i = info.homes[lot]
    var who := profile(game.world.seed_value,_region,index)
    if who.age != "criança":
        who.job = JOBS.get(info.roles[lot],"Lavrador")
    # Duplas em lados opostos de uma roda. Evita o poço no canto noroeste.
    var plaza: Vector3i = info.center + Vector3i(index%8-3,0,(index >> 3) % 10-4)
    if plaza.x <= info.center.x - 2 and plaza.z <= info.center.z - 2:
        plaza.x += 7
    var direction: Vector3i = door - info.center
    var along := Vector3i.RIGHT if absi(direction.z)%14 != 0 else Vector3i.BACK
    var work: Vector3i = door + along * (1 if index%2 == 0 else -1)
    if index >= info.homes.size():
        door += along * (index / info.homes.size())
    var actor := Resident.new()
    add_child(actor)
    actor.setup(self,who,door,work,plaza,door)
    actor.choose(_phase)
    people[index] = actor


func enqueue(actor: Node3D) -> void:
    if not _jobs.has(actor):
        _jobs.append(actor)


func arrival(actor: Node3D) -> void:
    if actor.phase == 2 and actor.visible:
        var pair: int = int(actor.who.index) ^ 1
        var friend = people.get(pair)
        if is_instance_valid(friend) and friend.visible and friend.position.distance_squared_to(actor.position) < 6.25:
            actor.converse(friend.position)
            friend.converse(actor.position)
            if actor.position.distance_squared_to(game.player.position) < 49 and game.play_time >= _talk_after:
                speak(actor)
    if game.play_time >= _talk_after and actor.position.distance_squared_to(game.player.position) < 15:
        actor.greet(game.player.eye_position())


func _encounter() -> void:
    var nearest: Node3D
    var best := 15.0
    for actor in people.values():
        var distance: float = actor.position.distance_squared_to(game.player.position)
        if actor.visible and distance < best:
            nearest = actor
            best = distance
        if distance < 16*16:
            for mob in game.mobs.mobs:
                if is_instance_valid(mob) and mob.position.distance_squared_to(actor.position) < 36:
                    actor.flee(mob.position)
                    break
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
