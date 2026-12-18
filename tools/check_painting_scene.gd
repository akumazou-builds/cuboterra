extends SceneTree
## Mundo descartável: da ação do jogador ao diálogo, parede, save e reabertura.
const Stack = preload("res://scripts/player/item_stack.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const Catalog = preload("res://scripts/systems/village_painting_catalog.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> bool:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)
    return ok

func ready_world() -> bool:
    var until := Time.get_ticks_msec() + 45000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            return true
        await process_frame
    return false

func run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME")
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.size = Vector2i(1280,720)
    var manager := root.get_node("SaveManager")
    var game := root.get_node("Game")
    var id: String = manager.create_world("QA quadros",121126,Ids.MODE_CREATIVE,0,4)
    if not check(game.start_world(id) and await ready_world(), "cria mundo descartável e chega ao jogo"):
        quit(1)
        return
    var scene = current_scene
    var art = scene.interaction.paintings
    var town := Villages.plan(scene.world.generator, Vector2i.ZERO)
    if not check(not town.is_empty(), "vila da seed existe"):
        quit(1)
        return
    # A cena sinaliza started antes de ativar todos os chunks. Visite a
    # praça da vila e deixe o streaming real ativar os lotes ao redor.
    var center: Vector3i = town.center
    scene.player.teleport(Vector3(center) + Vector3(0.5, 1.0, 0.5))
    var native_count := 0
    var until := Time.get_ticks_msec() + 12000
    while native_count == 0 and Time.get_ticks_msec() < until:
        await process_frame
        for data: Dictionary in art.frames.values():
            native_count += int(data.village)
    check(native_count > 0, "visitar a vila carrega pinturas nas casas: %d" % native_count)
    var face := Vector3i.BACK
    # Mantenha a parede de teste em um chunk ativo. A divisa entre
    # chunks já é coberta pela fixture de geometria em quatro faces.
    var wall := Vector3i((center.x >> 4)*16+4, center.y+16, (center.z >> 4)*16+4)
    until = Time.get_ticks_msec() + 8000
    while not scene.world.is_simulation_active(wall.x,wall.z) and Time.get_ticks_msec() < until:
        await process_frame
    if not check(scene.world.is_simulation_active(wall.x,wall.z), "chunk da parede de teste ativo"):
        quit(1)
        return
    var key := Vector4i(wall.x,wall.y,wall.z,2)
    for x in 8:
        for y in 6:
            var p := wall + Vector3i(x,y,0)
            scene.world.set_block(p.x,p.y,p.z,Ids.PLANKS)
            scene.world.set_block(p.x,p.y,p.z+1,Ids.AIR)
    scene.inventory.slots[scene.interaction.active_slot()] = Stack.new(Ids.PAINTING, 2)
    scene.player.sneaking = true
    var target := {"pos":wall,"normal":face,"id":Ids.PLANKS}
    if not check(art.use(scene.interaction,target,Ids.PAINTING) and paused and is_instance_valid(art._picker),
            "usar quadro agachado abre escolha de arte"):
        quit(1)
        return
    var dlg: AcceptDialog = art._picker
    var options: OptionButton = dlg.find_children("*","OptionButton",true,false)[0]
    check(options.item_count == 52, "parede 8×6 oferece todos os 52")
    for i in options.item_count:
        if options.get_item_text(i).begins_with(str(TranslationServer.translate("Trilha das Três Luzes"))):
            options.select(i)
            break
    dlg.get_ok_button().pressed.emit()
    await process_frame
    check(not paused and art.frames.has(key), "botão Pendurar coloca o quadro e retoma a jogabilidade")
    if art.frames.has(key):
        check(art.frames[key].preset == "path_three_lanterns" and art.frames[key].image.get_size() == Vector2i(128,96), "nova arte de 128×96 selecionada")
        var p := wall + Vector3i(7,5,0)
        var far := {"pos":p,"normal":face,"id":Ids.PLANKS}
        scene.inventory.slots[scene.interaction.active_slot()] = Stack.new(Ids.SHIELD)
        check(art.use(scene.interaction,far,Ids.SHIELD) and not scene.inventory.get_stack(scene.interaction.active_slot()).art.is_empty(),
            "dá para copiar a arte pela célula mais distante")
        scene.chat._command("setblock %d %d %d stone" % [p.x, p.y, p.z + 1])
        check(art.frames.has(key) and scene.world.get_block(p.x, p.y, p.z + 1) == Ids.AIR,
            "comando preserva mesmo a borda do mural, longe da âncora")
        var source := wall + Vector3i.UP * 7
        scene.world.set_block(source.x, source.y, source.z, Ids.BRICKS)
        scene.chat._command("clone %d %d %d %d %d %d %d %d %d" % [
            source.x, source.y, source.z, source.x, source.y, source.z, p.x, p.y, p.z + 1])
        check(art.frames.has(key) and scene.world.get_block(p.x, p.y, p.z + 1) == Ids.AIR,
            "clone rejeita uma cópia na frente da última célula do mural")
        scene.world.set_block(p.x,p.y,p.z+1,Ids.STONE)
        check(not art.frames.has(key), "obstruir a última célula remove a peça inteira")
        scene.world.set_block(p.x,p.y,p.z+1,Ids.AIR)
    art.hang(key,face,Catalog.image("path_three_lanterns"),"path_three_lanterns")
    var saved := {}
    art.save_to(saved)
    art.remove_frame(key)
    art.restore(JSON.parse_string(JSON.stringify(saved)))
    check(art.frames.has(key) and art.frames[key].preset == "path_three_lanterns" and art.frames[key].image.get_size() == Vector2i(128,96), "restaura o mural no formato de entidade do save")
    if check(scene.save_game(), "grava chunks e entidades no mundo descartável"):
        scene._leave_to_menu()
        await scene_changed
        if check(game.start_world(id) and await ready_world(), "reabre o mesmo mundo desde o menu"):
            var restored = current_scene.interaction.paintings
            check(restored.frames.has(key) and restored.frames[key].preset == "path_three_lanterns",
                "confirma mural reaberto no mesmo mundo salvo")
    root.get_node("Sfx").stop_playback()
    print("PINTURAS_CENA %d/%d" % [checks-failures,checks])
    quit(failures)
