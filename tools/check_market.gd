extends SceneTree
const Village = preload("res://scripts/living/village.gd")
const Inv = preload("res://scripts/player/inventory.gd")
var errors := 0


func check(value: bool, label: String) -> void:
    if not value:
        push_error(label)
        errors += 1


func _initialize() -> void:
    run.call_deferred()


func run() -> void:
    var meta := {}
    for i in Village.DATA.people.size():
        var inv := Inv.new()
        var record := Village.account(meta,i,1)
        var offers: Array = Village.DATA.people[i].offers
        check(not Village.trade(inv,record,offers,1),"Saldo insuficiente")
        inv.add_item(12,20)
        check(not Village.trade(inv,record,offers,1) and inv.count_of(12)==20,"Minério bruto não é moeda")
        check(offers[0][2]==260,"Venda rende lingote")
        inv.add_item(260,20)
        check(not Village.trade(inv,record,offers,4),"Bloqueio inicial")
        for j in 4:
            check(Village.trade(inv,record,offers,1),"Troca disponível")
        check(not Village.trade(inv,record,offers,1),"Estoque zerado")
        check(inv.count_of(offers[1][2])==4*int(offers[1][3]),"Itens entregues")
        check(Village.trade(inv,record,offers,4),"Especial disponível")
        var saved: Dictionary = JSON.parse_string(JSON.stringify(meta))
        check(Village.account(saved,i,1).stock[1]==0,"Estoque salvo")
        check(Village.account(saved,i,2).stock[1]==4,"Reposição")
        inv.clear()
        inv.add_item(260,2)
        inv.add_item(3,9999)
        record = Village.account(meta,i,2)
        check(not Village.trade(inv,record,offers,1) and inv.count_of(260)==2,"Mochila cheia")
        inv.remove_item(260,1)
        check(Village.trade(inv,record,offers,1),"Reutilizar vaga de pagamento")
    print("Mercado · ",Village.DATA.people.size()," moradores · ",errors," falhas")
    quit(int(errors>0))
