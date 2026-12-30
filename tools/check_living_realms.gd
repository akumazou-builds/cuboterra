extends "res://tools/check_bell.gd"
## Mesmo mundo de sobrevivência após o Brocaço. Troca de sala por teleporte
## para isolar streaming. Usa interação normal e dano acelerado na abertura.
const Gallery = preload("res://tools/check_gallery_route.gd")
const Realms = preload("res://scripts/living/realms.gd")
const Rite = preload("res://scripts/core/odran_ritual_progress.gd")
const NODES := ["dona_brota","vitral","barao","ferrum","ardelume","odran"]


func use_at(point: Vector3, delta: Vector3) -> void:
    await stand(point + delta + Vector3.UP * 0.02)
    await click_at(point + Vector3.UP * 0.18)
    await ticks(8)


func after_bell() -> void:
    for i in range(10,24):
        game.inventory.slots[i]=null
    game.inventory.changed.emit()
    verify(Rite.mask(game.meta)==1,"Registro da mina após recarga")
    for i in Realms.DATA.halls.size():
        var hall: Dictionary = Realms.DATA.halls[i]
        verify(Descent.next(Descent.read(game.meta))==i+1,"Guia indica "+hall.boss)
        var at: Array = hall.at
        var pos := Vector3(at[0]+0.5,at[1]+0.02,at[2]+7.5)
        var node = game.get(NODES[i]+"_encounter")
        verify(node!=null,"Controlador "+hall.boss)
        if not node:
            continue
        game.player.teleport(pos)
        for t in 550:
            await physics_frame
            if game.root_grotto.theme == StringName(hall.theme) and game.root_grotto._near and (
                    is_instance_valid(game.odran_ritual.pedestal) if i==5 else not node.arena.is_empty()):
                break
        print("HALL ",hall.theme," active=",game.root_grotto.theme," pos=",game.player.position," views=",game.root_grotto.views.size()," center=",game.root_grotto.plan.get("center"))
        verify(game.root_grotto.theme==StringName(hall.theme),"Tema "+hall.boss)
        if i==5:
            var ritual = game.odran_ritual
            verify(is_instance_valid(ritual.pedestal),"Altar do Jardim")
            if not is_instance_valid(ritual.pedestal):
                continue
            await use_at(ritual.pedestal.global_position,Vector3.BACK*2)
            verify(Descent.read(game.meta)[6]==1,"Diário reconhece ritual aberto")
            verify(ritual.armed,"Ritual dos seis selos")
        verify(not node.arena.is_empty(),"Arena "+hall.boss)
        if node.arena.is_empty():
            continue
        var marker = node.marker if i==0 else node.pedestal
        if not is_instance_valid(marker):
            verify(false,"Pedestal "+hall.boss)
            continue
        var pos_marker: Vector3 = marker.global_position
        var approach: Vector3 = [Vector3.FORWARD*2,Vector3.LEFT*2,Vector3.RIGHT*1.5,Vector3.BACK*2,Vector3.RIGHT*2,Vector3.RIGHT*2][i]
        verify(pos_marker.distance_to(Descent.target(i+1,1))<.1,"Altar no diário "+hall.boss)
        print("ALTAR ",pos_marker," boss=",node.arena.boss," bounds=",node.arena.bounds)
        await use_at(pos_marker,approach)
        verify(is_instance_valid(node.boss),"Ativação "+hall.boss)
        if not is_instance_valid(node.boss):
            continue
        var actor = node.boss
        var before: float = actor.hp
        actor.hurt(2.,game.player.global_position)
        verify(actor.duel!=null and actor.phase != &"exposed" and (actor.hp==before if i==3 else actor.hp<before),"Regra inicial "+hall.boss)
        if i==1:
            var lit: int = actor.duel.step
            look_at_point(actor.duel.weak_center())
            actor.hurt(3.,game.player.global_position)
            verify(actor.duel.step==lit+1,"Luz de Vitral muda ao acertar o cristal")
        var phases := {}
        for tick in 540:
            await physics_frame
            if not is_instance_valid(actor) or actor.hp<=0.0:
                break
            phases[actor.phase]=1
            if i==3 and actor.phase==&"exposed":
                look_at_point(actor.global_position+Vector3.UP*2.1)
                actor.hurt(10.,game.player.global_position)
                verify(actor.hp==before,"Elmo bloqueia mesmo de peito aberto")
                look_at_point(actor.duel.weak_center())
                actor.hurt(100.,game.player.global_position)
            elif i!=3 and tick >= 145 and tick%15==0:
                actor.hurt(150.0,game.player.global_position)
        print("FASES ",phases.keys())
        verify(not is_instance_valid(actor) or actor.hp<=0.0,"Vitória "+hall.boss)
        await ticks(90)
        if i==5:
            verify(is_instance_valid(node.restoration),"Pórtico restaurado")
            continue
        if not is_instance_valid(node.reward_pedestal):
            verify(false,"Recompensa "+hall.boss)
            continue
        var reward: Vector3 = node.reward_pedestal.global_position
        verify(Descent.read(game.meta)[i+1]==2 and reward.distance_to(Descent.target(i+1,2))<.1,"Selo pendente no diário "+hall.boss)
        print("SELO ",reward)
        var offset := Vector3.RIGHT*2 if i==2 else Vector3.BACK*2
        await use_at(reward,offset)
        verify(game.inventory.count_of(390+i)==1 and (Rite.mask(game.meta)&(2<<i))!=0,"Coleta "+hall.boss)
    verify(Rite.mask(game.meta)==63,"Seis selos registrados no mesmo mundo")
    if failures==0:
        verify(await reopen(),"Reabertura após Odran")
        await ticks(45)
        verify(Descent.read(game.meta)==[3,3,3,3,3,3,3],"Diário completo após recarga")
        verify(Rite.mask(game.meta)==63 and is_instance_valid(game.odran_encounter.restoration),"Pórtico persiste")
        var trail = game.lantern_trail
        root.get_node("Settings").auto_jump = true
        game.player.set_physics_process(false)
        trail._toggle_guide(true)
        verify(trail.following and trail.returning,"Guia da vila disponível após Odran")
        var back := await Gallery.walk(game,true)
        verify(back and not trail.following and Rite.mask(game.meta)==63,"Do Jardim à praça a pé sem perder os selos")
        game.player.set_physics_process(true)
        trail.open()
        var ring: Button = trail._journal.find_child("Track",true,false)
        verify(not ring.disabled,"A praça libera o sino depois da restauração")
        ring.pressed.emit()
        await process_frame
        verify(not paused and trail.vigil.is_processing() and trail.vigil._lamps.size()==6,"Vigília dos Sete com seis lanternas e sino")
        verify(not trail.ring_bell() and Rite.mask(game.meta)==63,"Batidas simultâneas não duplicam nem gastam selos")
    print("REALMS failures=",failures)
