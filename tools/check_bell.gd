extends "res://tools/check_brocaco.gd"
## Integração do primeiro selo ao Mundo Vivo. Só inicia em perfis descartáveis.
const Living = preload("res://scripts/living/village.gd")
const Descent = preload("res://scripts/living/descent.gd")
const ROOM := Vector2i(-1,-1)


func status() -> String:
    return str(game.meta.get("brocaco", {}).get("-1,-1", ""))


func arena_cell() -> Vector3i:
    return Living.bell_layout().arena


func run() -> void:
    if not isolated_profile():
        quit(3)
        return
    root.get_node("Settings").set_language("pt_BR")
    var save = root.get_node("SaveManager")
    id = save.create_world("Sino QA",121126,Ids.MODE_SURVIVAL,0,6)
    if id.is_empty() or not await open_world():
        quit(2)
        return
    var rooms := Living.bell_layout()
    verify(Descent.read(game.meta)==[0,1,1,1,1,1,0],"Diário novo sem selos")
    var mine = game.mine_encounter
    var w = game.world
    verify(w.living and mine != null,"Mundo Vivo com controlador da mina")
    equip()
    # Entrada de teste na Galeria Perdida. O percurso até a chave é a pé.
    game._visit_landmark(KEY_G)
    for i in 360:
        if w.get_block(-81,32,-12) == Ids.BEDROCK and w.get_block(-98,32,-12) == Ids.COBBLE:
            break
        await physics_frame
    print("SINO ",mine.layouts.keys()," gates=",mine.barriers.get(ROOM,[]).size()," player=",game.player.position)
    verify(w.is_solid(-81,32,-12) and w.get_block(-81,32,-12)==Ids.BEDROCK,"Portão real fechado")
    verify(mine.barriers.get(ROOM,[]).size()==27,"Três grades de nove células")
    verify(is_instance_valid(mine._bell) and mine._bell.visible,"Sino pendurado na viga")
    if is_instance_valid(mine._bell):
        w.set_block(-87,39,-12,Ids.AIR)
        verify(not mine._bell.visible,"Sino sem suporte desaparece")
        w.set_block(-87,39,-12,Ids.TIMBER)
        verify(mine._bell.visible,"Sino volta com o suporte")
    if failures:
        await finish()
        return
    verify(await walk_toward(Vector3(-73.5,32,-10.5),.5),"Da galeria ao pedestal")
    await click_at(Vector3(rooms.key)+Vector3(.5,.28,.5))
    verify(Descent.read(game.meta)[0]==1,"Diário acompanha a chave")
    verify(w.get_block(-81,32,-12)==Ids.AIR and w.is_solid(-93,32,-12),"Chave abre só a primeira grade")
    verify(await walk_toward(Vector3(-82.5,32,-11.5),.45),"Passagem para a arena")
    await ticks(5)
    verify(is_instance_valid(mine.boss) and game.mobs.encounter_actor==mine.boss,"Brocaço na mira normal")
    if failures or not await fight():
        verify(false,"Combate pela entrada real")
        await finish()
        return
    verify(not w.is_solid(-93,32,-12) and not w.is_solid(-87,32,-21),"Vitória libera tesouro e atalho")
    await approach_and_click(rooms.treasure)
    verify(status()=="pending" and game.inventory.count_of(SEAL)==0,"Mochila cheia preserva selo")
    verify(await reopen(),"Reabertura com recompensa pendente")
    verify(Descent.read(game.meta)[0]==2,"Diário reencontra o selo do Brocaço")
    verify(status()=="pending" and not game.world.is_solid(-81,32,-12),"Portão continua aberto")
    game.inventory.slots[1]=null
    game.inventory.changed.emit()
    await approach_and_click(rooms.treasure)
    await approach_and_click(rooms.treasure)
    verify(status()=="claimed" and game.inventory.count_of(SEAL)==1,"Selo único no inventário")
    verify(await reopen(),"Reabertura depois da coleta")
    verify(status()=="claimed" and game.inventory.count_of(SEAL)==1,"Selo e inventário persistiram")
    await stand(feet(rooms.arena))
    verify(not is_instance_valid(game.mine_encounter.boss),"Sem segundo Brocaço")
    print("BELL failures=",failures)
    if not failures:
        await after_bell()
    await finish()


func after_bell() -> void:
    pass
