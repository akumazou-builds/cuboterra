extends "res://tools/check_brocaco.gd"
## Da saída do tesouro ao Jardim. A primeira posição é a única visita de teste.
const Realms = preload("res://scripts/living/realms.gd")
var visits := []


func run() -> void:
    if not isolated_profile():
        quit(3)
        return
    id = root.get_node("SaveManager").create_world("Descida QA",121126,Ids.MODE_SURVIVAL,0,5)
    if id.is_empty() or not await open_world():
        quit(2)
        return
    var room = game.root_grotto
    for hall: Dictionary in Realms.DATA.halls:
        var event: String = {"roots":"interior","crystal":"cathedral"}.get(hall.theme,hall.theme)
        room.connect(event+"_entered",record.bind(hall.theme))
    await stand(Vector3(-98.5,32.02,-12.5))
    await ticks(95)
    game.player.report_moved_cell=true
    var route := [Vector2i(-99,-28),Vector2i(-112,-28)]
    var z := -28
    for hall: Dictionary in Realms.DATA.halls:
        var dest := int(hall.at[2])
        while z-21 > dest+7:
            z-=21
            route.append(Vector2i(-112,z))
        z=dest+7
        route.append(Vector2i(-112,z))
        if hall.theme=="lake":
            route.append(Vector2i(-117,z))
            route.append(Vector2i(-117,dest-7))
            route.append(Vector2i(-112,dest-7))
            z=dest-7
    for point in route:
        if not await walk_toward(Vector3(point.x+0.5,0,point.y+0.5),.52):
            verify(false,"Passagem interrompida em "+str(point))
            break
    verify(visits==["roots","crystal","lake","rust","furnace","garden"],"Seis alas a pé em ordem")
    verify(game.player.global_position.y<8.3 and not game.player.flying,"Descida de 24 blocos sem voo")
    verify(is_instance_valid(game.odran_ritual.pedestal) and not game.odran_ritual.armed,"Jardim acessível, ritual ainda fechado")
    print("WALK failures=",failures)
    await finish()


func record(_region: Vector2i, _plan: Dictionary, theme: String) -> void:
    visits.append(theme)
    print("VISIT ",theme," ",game.player.global_position)
