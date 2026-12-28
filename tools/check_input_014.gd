extends SceneTree
## Eventos locais na janela da partida. Executar em perfil descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var failures := 0
var checks := 0
var game
var ui
var inv


func _initialize() -> void:
    run.call_deferred()


func check(condition: bool, label: String) -> void:
    checks += 1
    failures += int(not condition)
    print("PASS " if condition else "FAIL ",label)


func tick(n: int) -> void:
    for i in n:
        await physics_frame


func point(view: Control, mask := 0) -> void:
    var event := InputEventMouseMotion.new()
    event.position = view.get_global_rect().get_center()
    event.button_mask = mask
    root.push_input(event,true)


func button(view: Control, mouse: MouseButton, down: bool, shift := false) -> void:
    var event := InputEventMouseButton.new()
    event.position = view.get_global_rect().get_center()
    event.button_index = mouse
    event.shift_pressed = shift
    event.pressed = down
    root.push_input(event,true)


func click(view: Control, shift := false, right := false) -> void:
    var mouse := MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
    point(view)
    button(view,mouse,true,shift)
    button(view,mouse,false,shift)


func amount(item) -> int:
    return 0 if item==null else item.count


func movement() -> void:
    var p = game.player
    var fov: float = root.get_node("Settings").fov
    root.get_node("Settings").auto_jump = false
    for x in range(5,12):
        for z in range(-2,16):
            game.world.set_block(x,109,z,Ids.STONE)
    p.teleport(Vector3(8.5,110.001,12.5))
    p.rotation.y = 0
    await tick(4)
    Input.action_press("sprint")
    await tick(22)
    check(not p.sprinting and absf(p.camera.fov-fov)<.1,"Ctrl parado, sem corrida nem zoom")
    Input.action_release("sprint")
    Input.action_press("move_forward")
    await tick(16)
    check(not p.sprinting,"Ctrl tocado parado não arma a próxima caminhada")
    Input.action_press("sprint")
    await tick(22)
    check(p.sprinting and -p.velocity.z>4.85,"Ctrl com direção corre")
    Input.action_release("sprint")
    await tick(4)
    check(p.sprinting,"soltar Ctrl em movimento mantém a corrida por padrão")
    Input.action_press("sprint")
    Input.action_press("move_back")
    await tick(2)
    check(not p.sprinting,"direções opostas cancelam")
    Input.action_release("move_back")
    await tick(20)
    check(p.sprinting,"retomar com Ctrl mantido")
    Input.action_release("move_forward")
    await tick(1)
    check(not p.sprinting,"soltar direção cancela a corrida já na primeira atualização")
    await tick(40)
    check(not p.sprinting and absf(p.camera.fov-fov)<.1,"FOV em repouso")
    Input.action_press("move_forward")
    await tick(15)
    var settings = root.get_node("Settings")
    settings.keep_sprint = true
    Input.action_release("sprint")
    await tick(3)
    check(p.sprinting,"até parar preserva a corrida enquanto há direção")
    Input.action_release("move_forward")
    await tick(1)
    check(not p.sprinting,"parar cancela a corrida persistente")
    var takeoff: Vector3 = p.position
    p.flying = true
    Input.action_press("move_forward")
    Input.action_press("sprint")
    await tick(15)
    Input.action_release("sprint")
    await tick(15)
    check(p._flight_boost and -p.velocity.z>10.0,"Ctrl solto mantém velocidade no voo")
    Input.action_press("jump")
    Input.action_release("move_forward")
    await tick(10)
    check(p._flight_boost and p.velocity.y>5.,"subida contínua mantém impulso")
    Input.action_release("jump")
    await tick(3)
    check(not p._flight_boost,"parar o voo cancela impulso")
    p.flying = false
    p.teleport(takeoff)
    await tick(4)
    settings.keep_sprint = false
    Input.action_press("sprint")
    Input.action_press("move_forward")
    await tick(8)
    check(p.sprinting,"corrida ativa antes de abrir a interface")
    game.set_gameplay(false)
    check(not p.sprinting,"abrir interface interrompe a corrida")
    Input.action_release("move_forward")
    Input.action_release("sprint")
    await tick(5)


func chat_key(code: Key, shift := false) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.pressed = true
    event.shift_pressed = shift
    game.chat.handle_key(event)


func test_chat() -> void:
    var chat = game.chat
    chat._history.append("/help")
    chat.open("/ti")
    chat_key(KEY_UP)
    check(chat.input.text=="/help","histórico")
    chat_key(KEY_DOWN)
    check(chat.input.text=="/ti","restaura rascunho")
    chat_key(KEY_TAB)
    chat_key(KEY_TAB)
    var first: String = chat.input.text
    chat_key(KEY_TAB)
    check(first!="/ti" and first!=chat.input.text and first.begins_with("/ti"),"Tab percorre sugestões")
    chat_key(KEY_TAB,true)
    check(first==chat.input.text,"Shift+Tab volta uma sugestão")
    chat.close()
    check(chat._draft.is_empty() and chat._suggestions.is_empty(),"limpa ao sair")


func test_storage() -> void:
    game.set_gameplay(false)
    var pos := Vector3i(9,110,10)
    game.world.set_block(pos.x,pos.y,pos.z,Ids.CHEST)
    inv.slots.fill(null)
    ui.open(ui.MODE_CHEST,pos)
    await tick(5)
    var chest: Array = ui._chest_slots
    var views: Array = ui._extra_views
    chest[0] = Stack.new(Ids.STONE,9)
    ui.refresh()
    click(views[0],false,true)
    check(amount(ui.cursor)==5 and amount(chest[0])==4,"direito pega a metade maior de nove")
    click(ui._views[0],false,true)
    click(ui._views[0],false,true)
    check(amount(ui.cursor)==3 and amount(inv.slots[9])==2,"direito deposita uma unidade por clique")
    click(ui._views[1])
    check(ui.cursor==null and amount(inv.slots[10])==3,"esquerdo deposita o saldo")
    click(views[0],true)
    check(chest[0]==null and inv.count_of(Ids.STONE)==9 and ui.cursor==null,"Shift retira do baú")
    ui.cursor = null
    inv.slots.fill(null)
    chest.fill(null)
    inv.slots[9] = Stack.new(Ids.STONE,7)
    chest[2] = Stack.new(Ids.STONE,62)
    click(ui._views[0],true)
    check(amount(chest[2])==64 and amount(chest[0])==5 and inv.slots[9]==null,"Shift deposita e completa pilha do baú")
    chest[0] = Stack.new(Ids.STONE,9)
    for i in inv.SIZE:
        inv.slots[i] = Stack.new(Ids.STONE,64)
    inv.slots[20].count = 61
    click(views[0],true)
    check(amount(inv.slots[20])==64 and amount(chest[0])==6,"transfere só o espaço livre")
    click(views[0],true)
    check(amount(chest[0])==6 and ui.cursor==null,"mochila cheia não retira")
    inv.slots.fill(null)
    ui.cursor = null
    chest[0] = Stack.new(Ids.STONE,6)
    click(views[0])
    button(ui._views[0],MOUSE_BUTTON_RIGHT,true)
    point(ui._views[1],MOUSE_BUTTON_MASK_RIGHT)
    point(ui._views[0],MOUSE_BUTTON_MASK_RIGHT)
    point(ui._views[2],MOUSE_BUTTON_MASK_RIGHT)
    button(ui._views[2],MOUSE_BUTTON_RIGHT,false)
    check(amount(ui.cursor)==3 and amount(inv.slots[9])==1 and amount(inv.slots[10])==1 and amount(inv.slots[11])==1,"arraste direito não repete espaço")
    ui.close()
    await tick(2)


func test_furnace() -> void:
    var pos := Vector3i(9,110,8)
    game.world.set_block(pos.x,pos.y,pos.z,Ids.FURNACE)
    ui.open(ui.MODE_FURNACE,pos)
    await tick(5)
    inv.slots.fill(null)
    var oven: Array = ui._furnace.slots
    inv.slots[9] = Stack.new(Ids.COPPER_ORE,7)
    inv.slots[10] = Stack.new(Ids.COAL,4)
    oven[2] = Stack.new(Ids.COPPER_INGOT,5)
    ui.refresh()
    click(ui._views[0],true)
    click(ui._views[1],true)
    check(amount(oven[0])==7 and amount(oven[1])==4,"entrada e combustível nos espaços certos")
    check(ui._furnace.advance(10.0) and amount(oven[2])==6 and oven[2].id==Ids.COPPER_INGOT,"fundição de cobre")
    inv.slots[11] = Stack.new(Ids.DIAMOND,1)
    click(ui._views[2],true)
    check(amount(inv.slots[11])==1 and amount(oven[2])==6,"item incompatível permanece na mochila")
    for i in [2,1,0]:
        click(ui._extra_views[i],true)
    check(inv.count_of(Ids.COPPER_INGOT)==6 and inv.count_of(Ids.COAL)==3 and inv.count_of(Ids.COPPER_ORE)==6 and oven.count(null)==3 and ui.cursor==null,"Shift retira dos três espaços")
    ui.close()
    await tick(2)


func test_craft(mode: int) -> void:
    ui.open(mode)
    await tick(5)
    inv.slots.fill(null)
    ui._craft_slots[0] = Stack.new(Ids.LOG_OAK,3)
    ui.refresh()
    click(ui._extra_views[0],true)
    check(inv.count_of(Ids.LOG_OAK)==3 and ui.cursor==null,"Shift devolve os ingredientes")
    ui.cursor = null
    inv.slots.fill(null)
    ui._craft_slots[0] = Stack.new(Ids.LOG_OAK,3)
    ui.refresh()
    click(ui._craft_output,true)
    check(inv.count_of(Ids.PLANKS)==12 and ui._craft_slots[0]==null and ui.cursor==null,"Shift fabrica todos os lotes")
    ui.cursor = null
    for i in inv.SIZE:
        inv.slots[i] = Stack.new(Ids.PLANKS,64)
    inv.slots[0].count=59
    ui._craft_slots[0] = Stack.new(Ids.LOG_OAK,3)
    ui.refresh()
    click(ui._craft_output,true)
    check(amount(inv.slots[0])==63 and amount(ui._craft_slots[0])==2 and ui.cursor==null,"sem consumo parcial do próximo lote")
    inv.slots.fill(null)
    ui.close()
    await tick(2)


func run() -> void:
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("QA controles",121126,Ids.MODE_SURVIVAL,0,3)
    root.get_node("Game").start_world(id)
    await scene_changed
    game = current_scene
    while not game.started:
        await physics_frame
    inv = game.inventory
    ui = game.inv_ui
    await movement()
    test_chat()
    await test_storage()
    await test_furnace()
    await test_craft(ui.MODE_INVENTORY)
    await test_craft(ui.MODE_WORKBENCH)
    game.queue_free()
    await process_frame
    await process_frame
    saves.delete_world(id)
    root.get_node("Sfx").stop_playback()
    print("INPUT ",checks," checks, ",failures," failures")
    quit(int(failures>0))
