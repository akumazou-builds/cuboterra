extends RefCounted
## Planta e economia compartilhadas com a edição WebGL.
const Realms = preload("res://scripts/living/realms.gd")
static var BELL: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/bell_mine.json"))
static var PLANS := _index_plans()


static func bell_layout() -> Dictionary:
    var layout := {}
    for label: String in ["key", "arena", "treasure", "gate", "seal", "shortcut"]:
        var point: Array = BELL[label]
        var cell := Vector3i(int(point[0]), int(point[1]), int(point[2]))
        if label in ["gate", "seal", "shortcut"]:
            var cells: Array[Vector3i] = []
            for dz in range(-1, 2):
                for dy in 3:
                    cells.append(cell + Vector3i(0, dy, dz))
            layout[label] = cells
        else:
            layout[label] = cell
    return layout


static func _index_plans() -> Dictionary:
    var plans := {}
    var sources := []
    for path in ["res://assets/living/square.json","res://assets/living/trail_plan.json","res://assets/living/gallery_plan.json"]:
        sources.append(JSON.parse_string(FileAccess.get_file_as_string(path)))
    sources.append(BELL.boxes)
    sources.append(Realms.DATA.boxes)
    for boxes: Array in sources:
        for r: Array in boxes:
            for cx in range(int(r[0]) >> 4,(int(r[3]) >> 4) + 1):
                for cz in range(int(r[2]) >> 4,(int(r[5]) >> 4) + 1):
                    plans.get_or_add(Vector2i(cx,cz),[]).append(r)
    return plans

static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/village.json"))
const HOMES := [Vector3i(0,65,32),Vector3i(16,65,32),Vector3i(8,65,40),Vector3i(3,65,32)]
const MARKET := Vector3i(8,65,29)
const STOCK := 4
const MASTERY := 2


static func in_square(x: int, z: int, pad: int) -> bool:
    return absi(x-8)<=16+pad and absi(z-35)<=13+pad


static func town() -> Dictionary:
    return {"center":MARKET,"radius":18,"population":DATA.people.size(),"homes":HOMES,
        "plots":{},"roles":["Carpintaria","Ferraria","Mercado","Serraria"]}


static func merchant(who: Dictionary) -> Vector3i:
    var person: Dictionary = DATA.people[who.index]
    who.full_name = person.name
    who.job = person.job
    who.tunic = [Color("#448b86"),Color("#98513a"),Color("#76964f"),Color("#a73827")][who.index]
    who.market = true
    who.age = "adulto"
    return Vector3i(person.at[0],person.at[1],person.at[2])


static func account(meta: Dictionary, owner: int, today: int) -> Dictionary:
    var ledger: Dictionary = meta.get_or_add("village_market",{})
    var record: Dictionary = ledger.get_or_add(str(owner),{"sales":0,"day":-1})
    if int(record.day) != today:
        record.day = today
        record.stock = []
        record.stock.resize(DATA.people[owner].offers.size())
        record.stock.fill(STOCK)
    return record


static func status(inv, record: Dictionary, offers: Array, index: int) -> String:
    if index == offers.size()-1 and int(record.sales)<MASTERY:
        return "Faça duas trocas"
    if int(record.stock[index]) < 1:
        return "Volte ao amanhecer"
    var row: Array = offers[index]
    var need := int(row[1])
    if inv.count_of(row[0]) < need:
        return "Faltam itens"
    if inv.can_add(row[2],row[3]):
        return ""
    # remove_item começa pelo último espaço. Uma pilha consumida
    # por completo abre uma vaga para qualquer oferta do catálogo.
    for i in range(inv.SIZE-1,-1,-1):
        var stack = inv.get_stack(i)
        if stack != null and stack.id == int(row[0]):
            if stack.count <= need:
                return ""
            break
    return "Libere espaço na mochila."


static func trade(inv, record: Dictionary, offers: Array, index: int) -> bool:
    if index<0 or index>=offers.size() or not status(inv,record,offers,index).is_empty():
        return false
    var row: Array = offers[index]
    var blocked: bool = inv.is_blocking_signals()
    inv.set_block_signals(true)
    var ok: bool = inv.remove_item(row[0],row[1])
    if ok:
        var left: int = inv.add_item(row[2],row[3])
        if left > 0:
            inv.remove_item(row[2],int(row[3])-left)
            inv.add_item(row[0],row[1])
            ok = false
        else:
            record.stock[index] = int(record.stock[index])-1
            record.sales = int(record.sales)+1
    inv.set_block_signals(blocked)
    if ok:
        inv.changed.emit()
    return ok
