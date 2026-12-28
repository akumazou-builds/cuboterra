extends RefCounted
## A mesma descida é recortada pelos geradores de colunas do Windows e Web.
## O índice só é consultado quando o jogador muda de célula.
static var DATA: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/realms.json"))
static var BY_CHUNK := _index_halls()


static func _index_halls() -> Dictionary:
    var cells := {}
    for i in DATA.halls.size():
        var at: Array = DATA.halls[i].at
        var origin := Vector2i(int(at[0]) >> 4,int(at[2]) >> 4)
        for dx in [-1,0]:
            for dz in [-1,0]:
                cells[origin + Vector2i(dx,dz)] = i
    return cells


static func plan(index: int, seed_value: int) -> Dictionary:
    var hall: Dictionary = DATA.halls[index]
    var feet := Vector3i(int(hall.at[0]),int(hall.at[1]),int(hall.at[2]))
    var sites := []
    var data := {"center":feet + Vector3i.UP*4,"radius":15,"style_seed":seed_value ^ (index*1357),
        "candidates":sites,"supports":{}}
    match hall.theme:
        "lake":
            data.lake_center = feet
            data.water_y = feet.y-1
            data._u = Vector2i.UP
            data._v = Vector2i.RIGHT
            data.dry_entry = feet + Vector3i.BACK*4
            for side in [-1,1]:
                for dz in [-2,-1,1,2]:
                    var wet := feet + Vector3i(side*2,-1,dz)
                    sites.append({"cell":wet + Vector3i(side,1,0),"water":wet})
        "roots", "crystal":
            for dx in [-6,-3,3,6]:
                for dz in [-6,-3,3,6]:
                    var cell := feet + Vector3i(dx,5,dz)
                    sites.append(cell)
                    data.supports[cell] = feet.y + 12
        "rust":
            for side in [-1,1]:
                for dz in [-5,-4,4,5]:
                    sites.append({"cell":feet + Vector3i(side*12,3,dz),"direction":Vector3i(side,0,0)})
        "furnace", "garden":
            for dx in [-6,-4,4,6]:
                for dz in [-6,6]:
                    var cell := feet + Vector3i(dx,0,dz)
                    sites.append({"cell":cell,"support":cell+Vector3i.DOWN})
            if hall.theme == "garden":
                data.ritual_sites = [feet+Vector3i(-5,0,0),feet+Vector3i(-5,0,2),feet+Vector3i(-5,0,-2)]
    return data
