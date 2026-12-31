extends SceneTree
## Pás individuais em uma fachada e rede elétrica do farol em mundo descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, what: String) -> void:
    print("PASS " if ok else "FAIL ",what)
    failures += int(not ok)


func enter(id: String):
    root.get_node("Game").start_world(id)
    await scene_changed
    while not current_scene.started:
        await physics_frame
    return current_scene


func run() -> void:
    var profile := OS.get_user_data_dir().replace("\\","/")
    if not ("/qa/perf/data-" in profile or profile.begins_with("/tmp/")):
        quit(2)
        return
    var grid := []
    for input in [15,15,0,256,15,0,260,0,0]:
        grid.append(Stack.new(input,1) if input else null)
    var kit = Craft.take_grid(grid,3,null)
    check(kit and kit.id==Ids.WINDMILL and kit.count==1 and grid.count(null)==9,"uma pá por receita")
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("Pás e farol QA",121126,Ids.MODE_SURVIVAL,0,6)
    var game = await enter(id)
    var at := Vector3i(8,77,7)
    var w = game.world
    var slot: int = game.interaction.active_slot()
    game.inventory.slots[slot]=Stack.new(Ids.WINDMILL,5)
    for x in range(2,15):
        for y in range(71,84):
            w.set_block(x,y,8,0)
    w.set_block(8,77,7,Ids.TIMBER)
    w.set_block(9,79,8,Ids.STONE)
    var t = {"id":Ids.TIMBER,"pos":at,"normal":Vector3i.BACK}
    game.interaction.target=t
    check(not game.interaction._try_place(game.inventory.get_stack(slot)) and game.inventory.get_stack(slot).count==5,"obstáculo não gasta a pá")
    w.set_block(9,79,8,Ids.AIR)
    for n in range(1,4):
        check(game.interaction._try_place(game.inventory.get_stack(slot)) and game.windmills.blade_count(at)==n and game.inventory.get_stack(slot).count==5-n,"encaixe %d/4" % n)
    var pose=game.windmills.active[at].basis
    game.windmills._process(.3)
    check(pose==game.windmills.active[at].basis and w.get_block(8,77,7)==Ids.TIMBER,"apoio intacto e três pás paradas")
    game.save_game()
    game=await enter(id)
    w=game.world
    game.interaction.target=t
    check(game.windmills.blade_count(at)==3 and game.windmills.reserved(Vector3i(8,77,8)),"três pás recarregadas")
    check(game.interaction._try_place(game.inventory.get_stack(slot)) and game.windmills.blade_count(at)==4,"quarto encaixe")
    pose=game.windmills.active[at].basis
    game.windmills._process(.3)
    check(pose!=game.windmills.active[at].basis,"rotor gira com quatro")
    check(not game.interaction._try_place(game.inventory.get_stack(slot)) and game.inventory.get_stack(slot).count==1,"quinta pá rejeitada")
    check(game.windmills.detach(at) and game.windmills.paid(at)==3,"retira uma pá")
    game.interaction._break_block(at)
    check(game.windmills.blade_count(at)==0 and not game.windmills.reserved(Vector3i(8,77,8)),"remover o apoio libera o eixo")
    game.player.teleport(Vector3(73.5,62.01,35.5))
    for i in 480:
        await physics_frame
        if w.is_simulation_active(78,35) and i>30:break
    var beacon=game.lighthouse
    if not beacon:
        quit(2)
        return
    print("POWER ",w.get_block(75,63,33)," ",w.get_block(78,82,35)," ",game.energy.tracked_count()," ",game.energy.role_at(beacon.LAMP)," wind ",game.energy._read_output(Vector3i(71,64,33),1))
    check(beacon.powered and w.get_block(78,82,35)==255 and w.get_block(76,64,33)==255,"lâmpadas da linha e motor alimentados")
    pose=beacon.head.basis
    beacon._process(.2)
    check(beacon.head.basis!=pose and beacon.beam.visible,"feixe gira")
    game.cycle_energy_module(beacon.SWITCH)
    for i in 4: await physics_frame
    pose=beacon.head.basis
    beacon._process(.2)
    check(not beacon.powered and not beacon.beam.visible and pose==beacon.head.basis,"chave desliga motor e luz")
    game.save_game()
    game=await enter(id)
    w=game.world
    beacon=game.lighthouse
    for i in 30: await physics_frame
    check(beacon.opened and not beacon.powered,"chave aberta persistida")
    game.cycle_energy_module(beacon.SWITCH)
    for i in 5: await physics_frame
    check(beacon.powered,"religar na alavanca")
    var cable := Vector3i(78,73,33)
    var parts: int = beacon.cables.multimesh.instance_count
    game.interaction._break_block(cable)
    for i in 4: await physics_frame
    check(not beacon.powered and w.get_block(76,64,33)==255,"romper o cabo apaga apenas a parte alta")
    check(w.get_block(78,73,33)==66 and beacon.cables.multimesh.instance_count<parts,"corte preserva os tijolos e remove o fio")
    slot=game.interaction.active_slot()
    game.inventory.slots[slot]=Stack.new(Ids.ENERGY_MODULE,2)
    w.set_block(78,73,33,Ids.AIR)
    game.interaction.target={"id":66,"pos":cable+Vector3i.LEFT,"normal":Vector3i.RIGHT}
    check(not game.interaction._try_place(game.inventory.get_stack(slot)) and game.inventory.get_stack(slot).count==2,"o módulo não cria uma parede ausente")
    w.set_block(78,73,33,66)
    game.interaction.target={"id":66,"pos":cable,"normal":Vector3i.BACK}
    check(game.interaction._try_place(game.inventory.get_stack(slot)) and game.inventory.get_stack(slot).count==1,"encaixa um módulo na parede")
    for i in 4: await physics_frame
    check(beacon.powered and beacon.cables.multimesh.instance_count==parts,"repor o cabo reconecta a lente")
    print("MILLS failures=",failures)
    quit(int(failures>0))
