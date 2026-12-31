extends SceneTree
## Fabricação, volume, tombamento e recarga em um mundo isolado.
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
    for input in [15,256,15,256,258,256,15,256,15]:
        grid.append(Stack.new(input,1))
    var kit = Craft.take_grid(grid,3,null)
    check(kit and kit.id==Ids.WINDMILL and kit.count==1 and grid.count(null)==9,"bancada fabrica uma torre e consome os nove ingredientes")
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("Moinho QA",121126,Ids.MODE_SURVIVAL,0,6)
    var game = await enter(id)
    var at := Vector3i(8,65,7)
    var w = game.world
    game.player.rotation.y = 0.
    for x in range(2,15):
        for z in range(-1,9):
            w.set_block(x,64,z,Ids.GRASS)
            for y in range(65,82):
                w.set_block(x,y,z,Ids.AIR)
    w.set_block(at.x,64,at.z,Ids.GRASS)
    var slot: int = game.interaction.active_slot()
    game.inventory.slots[slot] = kit
    game.interaction.target = {"id":Ids.GRASS,"pos":at+Vector3i.DOWN,"normal":Vector3i.UP}
    w.set_block(9,75,8,Ids.STONE)
    check(not game.interaction._try_place(kit) and game.inventory.get_stack(slot)==kit,"bloqueio não consome o moinho")
    w.set_block(9,75,8,Ids.AIR)
    var start := Time.get_ticks_msec()
    check(game.interaction._try_place(kit) and not game.inventory.get_stack(slot),"colocação em Sobrevivência")
    check(game.windmills.has_mill(at) and game.windmills.active.size()==1,"base funcional e rotor")
    print("STAMP ms=",Time.get_ticks_msec()-start)
    check(game.windmills.reserved(Vector3i(8,74,8)) and w.get_block(8,66,7)==0,"soleira aberta e giro protegido")
    check(w.get_block(8,81,3)==Ids.TIMBER and w.get_block(10,66,1)==Ids.WORKBENCH,"torre completa de 17 camadas e bancada interna")
    check(game.windmills.owners.size()==602,"602 blocos sólidos e decorativos da planta")
    check(w.get_block(8,66,3)==Ids.AIR and w.get_block(8,65,3)==Ids.COBBLE,"sala caminhável sobre piso de pedra")
    game.save_game()
    game = await enter(id)
    check(game.windmills.has_mill(at) and game.windmills.mounts.size()==1,"mesmo moinho restaurado após recarga")
    var before: int = game.drops.get_child_count()
    game.interaction._break_block(at+Vector3i.RIGHT*2)
    check(game.drops.get_child_count()==before+1 and game.meta.windmills.is_empty() and not game.windmills.reserved(at),"quebra única libera o volume e remove o registro")
    game.save_game()
    game = await enter(id)
    check(game.windmills.mounts.is_empty() and game.world.get_block(at.x,at.y,at.z)==Ids.AIR and game.world.get_block(8,81,3)==Ids.AIR,"torre removida não reaparece")
    print("MILLS failures=",failures)
    quit(int(failures>0))
