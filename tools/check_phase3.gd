extends SceneTree
## Canal isolado que cruza x = 0. Cada passo consome um lote real da água.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
var failures := 0
var folder := "user://phase3_%d" % Time.get_ticks_usec()

func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func channel(saved: bool):
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    w.world_dir = folder
    w._solid_tbl = preload("res://scripts/voxel/block_database.gd").SOLID
    for x in [-1, 0]:
        var ch := Chunk.new(x, 0)
        ch.allocate()
        if saved:
            ch.blocks = Storage.read_chunk(folder, x, 0)
        else:
            ch.blocks.fill(Ids.STONE)
            for dx in range(16):
                if x * 16 + dx >= -4:
                    for y in range(64, 68):
                        ch.blocks[dx + (8 << 4) + (y << 8)] = Ids.AIR
        ch.compute_heights()
        ch.build_simulation_index(saved)
        ch.state = 1
        ch.simulating = true
        w.chunks[Vector2i(x, 0)] = ch
        w._queue_loaded_simulation(ch)
    return w


func settle(w, title: String) -> void:
    var peak := 0
    for step in range(100):
        w._resume_simulation()
        peak = maxi(peak, w._water_pending.size())
        if w._resume_jobs.is_empty() and w._water_pending.is_empty():
            check(true, "%s em %d passos, pico de %d células" % [title, step, peak])
            return
        w._update_water(w.WATER_TICK)
    check(false, title)


func check_streaming() -> void:
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    w.render_distance = 6
    for i in range(40):
        w.focus = Vector3(-1200 if i%2==0 else 1200,64,1200)
        w._update_chunk_set()
    check(w._pending_gen.size()==w.chunks.size() and w._pending_gen.size()<200,"40 saltos sem acumular pedidos de geração abandonados")
    w._order_jobs()
    var first: Vector2i = w._pending_gen.front()
    check(first == w._last_focus_chunk,"prioridade do centro preservada")
    var revision: int = w.chunk_priority.revision
    w.chunk_priority.reset(w.focus)
    check(w.chunk_priority.revision==revision,"sem reordenação se o rumo já é neutro")
    w.chunk_priority.record(w.focus+Vector3.RIGHT*12,1.0)
    check(w.chunk_priority.revision>revision,"mudança de rumo atualiza prioridade")
    w.free()


func check_visibility() -> void:
    var surface = load("res://scripts/voxel/distant_surface.gd").new()
    surface._mask = Image.create(35,35,false,Image.FORMAT_L8)
    surface._mask_rows.resize(35)
    var affected := {}
    surface._mask_pages(Vector2i(-17,-17),affected)
    surface._mask_pages(Vector2i(2000,2000),affected)
    check(affected.has(Vector2i(-3,-3)) and affected.has(Vector2i(0,0)) and affected.has(Vector2i(125,125)) and affected.size()<=32,
        "visibilidade só visita as janelas antiga e nova no salto")
    surface._mask_center = Vector2i(-17,-17)
    var low := Vector3(-64,35,-64)
    var high := Vector3(0,90,0)
    for z in range(-5,1):
        for x in range(-5,1):
            surface._write_mask_cell(Vector2i(x,z),true)
    check(surface._covered(low,high),"setor inteiramente coberto, inclusive colunas 32 e 34")
    surface._write_mask_cell(Vector2i(-2,-2),false)
    check(not surface._covered(low,high),"lacuna interna mantém o setor")
    surface._write_mask_cell(Vector2i(-2,-2),true)
    surface._write_mask_cell(Vector2i(0,0),false)
    check(not surface._covered(low,high),"a borda mantém a copa visível")
    check(not surface._covered(low,high+Vector3(20,0,0)),"limite da máscara não descarta terreno")
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    w._last_focus_chunk = Vector2i.ZERO
    w._view_planes.append(Plane(Vector3.RIGHT,0))
    check(w._urgent(Vector2i(1,1),80) and w._urgent(Vector2i(-5,0),80),"fila rápida para vizinhança e volumes visíveis")
    check(not w._urgent(Vector2i(5,0),80),"geração oculta permanece na fila normal")
    surface.world = w
    surface._origin = Vector2i.ZERO
    surface._priority_chunk = Vector2i.ZERO
    surface._ahead = Vector2(0,-1)
    surface._queue_page(Vector2i(0,1),Vector3i(0,4,1),true)
    surface._queue_page(Vector2i(0,-2),Vector3i(0,4,-2),true)
    check(surface._priority.back()==Vector2i(0,-2),"antecipação da mata na rota")
    surface._queue_page(Vector2i(1,-2),Vector3i(1,8,-2),true)
    check(surface._priority.back()==Vector2i(1,-2),"região vazia vem antes de refinamento")
    surface.free()
    w.free()


func run() -> void:
    check_streaming()
    check_visibility()
    var w = channel(false)
    w.set_block(-4, 64, 8, Ids.WATER)
    for ch in w.chunks.values():
        check(Storage.write_chunk(folder, ch.cx, 0, ch.blocks), "gravação antes do primeiro passo")
    settle(w, "expansão")
    check(w.get_block(3,64,8) == Ids.FLOW_LAST and w.get_block(4,64,8) == Ids.AIR, "alcance de sete blocos")
    check(w.water_current(Vector3(-0.5,64.1,8.5)).x > 0, "corrente na borda negativa")
    check(not w.water_contains(Vector3(3.5,64.2,8.5)), "acima do fluxo raso")
    w.set_block(-4,64,8,Ids.AIR)
    settle(w, "retração")
    for ch in w.chunks.values():
        check(ch.flowing.is_empty(), "sem fluxo residual no chunk %d" % ch.cx)
    w.set_block(-4,67,8,Ids.WATER)
    settle(w, "queda")
    check(w.water_current(Vector3(-3.5,66.2,8.5)).y < 0, "corrente vertical")
    w.free()
    w = channel(true)
    settle(w, "retomada após leitura")
    check(w.get_block(3,64,8) == Ids.FLOW_LAST, "fonte salva antes do primeiro passo volta a fluir")
    var key := Vector2i(-1, 0)
    var ch = w.chunks[key]
    check(ch.open_sources.is_empty(), "fonte estabilizada sai do índice")
    ch.simulating = false
    w.set_block(-4,63,8,Ids.AIR)
    settle(w, "chunk suspenso")
    check(w.get_block(-4,63,8) == Ids.AIR, "sem simulação fora da área ativa")
    ch.simulating = true
    w._queue_loaded_simulation(ch)
    settle(w, "reativação")
    check(w.get_block(-4,63,8) == Ids.FLOW_FALLING, "queda retomada após retirar o apoio")
    w.set_block(-4,63,8,Ids.CEMENT)
    check(w.get_block(-4,63,8) == Ids.CONCRETE, "cimento endurece na queda")
    settle(w, "após concretagem")
    for i in range(w.WATER_UPDATES_PER_TICK + 1):
        var cell := Vector3i(i & 15, 80, i >> 4)
        w.set_block(cell.x, cell.y, cell.z, Ids.AIR)
        w._queue_water_cell(cell)
        w._queue_water_cell(cell)
    check(w._water_pending.size() == 129, "fila sem duplicatas")
    w._update_water(w.WATER_TICK)
    check(w._water_pending.size() == 1, "limite de 128 células por passo")
    w._update_water(w.WATER_TICK)
    check(w._water_pending.is_empty(), "processamento do lote restante")
    w.free()
    quit(int(failures > 0))
