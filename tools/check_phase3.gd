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


func check_route() -> void:
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    var p = w.chunk_priority
    var pos := Vector3.ZERO
    var front := Vector2i(5,0)
    var back := -front
    p.reset(pos)
    p.set_view(Vector3.LEFT)
    check(p.chunk_score(back)>p.chunk_score(front),"parado, olhar desempata a fila")
    for i in 160:
        pos.x += 0.625
        p.record(pos,0.125)
    check(p.chunk_score(front)>p.chunk_score(back),"andar de costas segue o deslocamento")
    check(p.chunk_score(Vector2i(-3,0))>p.chunk_score(front),"vizinhança imediata protegida")
    pos.x -= 0.625
    p.record(pos,0.125)
    check(p.chunk_score(back)>p.chunk_score(front) and p.displacement.x>0,
        "meia-volta em uma amostra preserva o histórico de 60 segundos")
    p.set_view(Vector3.RIGHT)
    p.record(pos,0.125)
    check(p.travel==Vector2.ZERO and p.chunk_score(front)>p.chunk_score(back),"parada retoma prioridade da câmera")
    pos += Vector3(0,1,-16)
    p.record(pos,0.125)
    check(p.fast_travel and p.travel==Vector2.UP,"voo rápido segue o rumo real")
    check(p.section_order(124.0,69,false).slice(0,3)==[4,3,2],"sobrevoo começa no teto ocupado")
    check(p.section_order(20.0,69,true).slice(0,3)==[4,3,2],"topo distante antes de encostas")
    check(p.section_order(20.0,69,false).slice(0,3)==[1,2,0],"caverna prioriza os pés e a subida")
    pos.y -= 1.0
    p.record(pos,0.125)
    check(p.section_order(31.0,69,false).slice(0,3)==[1,0,2],"descida mantém a seção dos pés")
    p.reset(Vector3(512,95,0))
    check(not p.fast_travel and p.travel==Vector2.ZERO and p.displacement==Vector3.ZERO,
        "teletransporte descarta o rumo anterior")
    w.focus = Vector3(0,95,0)
    w._last_focus_chunk = Vector2i.ZERO
    w.render_pace = 0
    w.render_distance = 16
    for key: Vector2i in [back,front]:
        var ch := Chunk.new(key.x,key.y)
        ch.root = Node3D.new()
        ch.root.hide()
        ch.ymax = 69
        ch.surface_only = true
        w.chunks[key] = ch
        w._mesh_uploads[key] = {}
        for sy in [2,3,4]:
            w._mesh_uploads[key][sy] = {"o":null,"t":null,"sy":sy,"bytes":1}
            w._pending_bytes += 1
    w._upload_visible_meshes()
    check(w._mesh_uploads[front].keys()==[2] and not w.chunks[front].root.visible and w._pending_bytes==4,
        "orçamento de duas seções começa pelo topo sem abrir buraco no horizonte")
    w._upload_visible_meshes()
    check(w.chunks[front].surface_ready and w.chunks[front].root.visible and w._mesh_uploads[back].size()==2,
        "finaliza a coluna antes de avançar para a próxima")
    w._upload_visible_meshes()
    check(w._mesh_uploads.is_empty() and not w._uploads_dirty and w._pending_bytes==0,"fila termina sem perder bytes")
    for ch in w.chunks.values():
        ch.root.free()
    w.free()


func check_camera_window() -> void:
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    var cam := Camera3D.new()
    w.add_child(cam)
    cam.current = true
    w._last_focus_chunk = Vector2i(-3,2)
    w.render_distance = 16
    var center: Vector2i = w._last_focus_chunk
    for z in range(-16,17):
        for x in range(-16,17):
            var key := center + Vector2i(x,z)
            if key != center and w._in_render_range(key):
                w._mesh_uploads[key] = {}
    var missed := 0
    var filtered := 0
    for tick in 48:
        cam.position = Vector3(-40+sin(tick)*6,95-tick,40)
        cam.rotation = Vector3(-0.4+0.008*tick,0.11*sin(tick*0.3)+(PI if tick>=24 else 0.0),0)
        cam.fov = 76.0 if tick<12 or tick>=36 else 109.0
        w._refresh_view()
        var candidates: Dictionary = w._uploads_near_view()
        filtered += int(candidates.size()<w._mesh_uploads.size())
        for key: Vector2i in w._mesh_uploads:
            if not candidates.has(key) and w._chunk_in_view(key,127,w._view_planes):
                missed += 1
    check(filtered>0 and missed==0,"giros, meia-volta e mudanças de FOV preservam todos os chunks do teste completo")
    var ch := Chunk.new(center.x,center.y)
    ch.root = Node3D.new()
    w.add_child(ch.root)
    ch.state = 1
    w.chunks[center] = ch
    var layer := [PackedVector3Array([Vector3.ZERO]),null,null,PackedInt32Array()]
    w._apply_mesh({"key":center,"chunk_id":ch.get_instance_id(),"mask":1,"surface_only":false,
        "sections":[{"sy":0,"o":layer,"t":null}]})
    check(w._uploads_near_view().has(center) and w._pending_bytes==36,"nova malha entra na seleção durante o giro")
    w._lan_overlay_enabled = true
    w._mark_section(ch,0)
    check(not w._uploads_near_view().has(center) and w._pending_bytes==0,"edição LAN cancela o envio antigo e seus bytes")
    w.free()


func check_visibility() -> void:
    var surface = load("res://scripts/voxel/distant_surface.gd").new()
    var back = surface.BackFaces.new()
    back.mesh = BoxMesh.new()
    back.configure(Vector2i(-1,1),Vector2(-64,32))
    surface.camera_cell_changed.connect(back.update_side)
    surface.camera_cell_changed.emit(Vector2(-88,56))
    check(not back.visible,"ambos os eixos de costas para a célula da câmera")
    surface.camera_cell_changed.emit(Vector2(-72,56))
    check(back.visible,"primeiro eixo sobrepõe a célula da câmera")
    surface.camera_cell_changed.emit(Vector2(-88,24))
    check(back.visible,"segundo eixo muda de lado")
    back.covered = true
    surface.camera_cell_changed.emit(Vector2(4096,-4096))
    check(not back.visible,"teletransporte respeita a cobertura local")
    back.covered = false
    back.update_side(Vector2(4096,-4096))
    check(back.visible,"reativação do lote após sair da máscara")
    back.free()
    var flower = load("res://scripts/voxel/distant_surface_job.gd").new().flower_mesh()
    check(flower.surface_get_array_len(0)==8 and flower.surface_get_array_index_len(0)==12,"flor com dois planos e quatro triângulos")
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
    check(surface._coverage(low,high)==surface.Coverage.FULL,"setor inteiramente coberto, inclusive colunas 32 e 34")
    surface._write_mask_cell(Vector2i(-2,-2),false)
    check(surface._coverage(low,high)==surface.Coverage.PARTIAL,"lacuna interna mantém o setor")
    surface._write_mask_cell(Vector2i(-2,-2),true)
    surface._write_mask_cell(Vector2i(0,0),false)
    check(surface._coverage(low,high)==surface.Coverage.PARTIAL,"a borda mantém a copa visível")
    check(surface._coverage(low,high+Vector3(20,0,0))==surface.Coverage.PARTIAL,"limite da máscara não descarta terreno")
    check(surface._coverage(low-Vector3(144,0,0),low-Vector3(32,0,0))==surface.Coverage.EMPTY,
        "setor sem contato com terreno pronto dispensa a máscara")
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
    check_mask_updates(surface,w)
    check_staging(surface)
    surface.free()
    w.free()


func check_mask_updates(surface, w) -> void:
    var affected := {}
    surface._mask_pages(Vector2i.ZERO,affected,3)
    check(affected.size()==4 and affected.has(Vector2i(-1,-1)),"raio curto inclui as quatro páginas da divisa")
    var page = surface.SectorPage.new()
    page.position = Vector3(-256,0,-256)
    var part := MeshInstance3D.new()
    part.mesh = BoxMesh.new()
    page.attach(part)
    surface._pages[Vector2i(-1,-1)] = {"node":page}
    surface._material = ShaderMaterial.new()
    surface._mask_texture = ImageTexture.create_from_image(surface._mask)
    w.render_distance = 2
    w._last_focus_chunk = Vector2i(-16,-16)
    w.focus = page.position
    for z in range(-17,-15):
        for x in range(-17,-15):
            w.chunks[Vector2i(x,z)] = {"surface_ready":true}
    surface._update_mask()
    check(not part.visible,"a máscara cobre o lote na divisa negativa")
    var neighbor := Vector2i(-17,-17)
    w.chunks[neighbor].surface_ready = false
    surface._mark_mask_cell(neighbor)
    surface._update_mask()
    check(part.visible and part.material_override==null,"a célula na página vizinha reativa o lote com máscara")
    w.chunks[neighbor].surface_ready = true
    surface._mark_mask_cell(neighbor)
    surface._update_mask()
    check(not part.visible,"o lote volta a ser coberto após o envio")
    w.focus = Vector3(4096,0,4096)
    w._last_focus_chunk = Vector2i(256,256)
    surface._mask_window_dirty = true
    surface._update_mask()
    check(part.visible and part.material_override==surface._outside,"o salto restaura a página da janela antiga")
    surface._pages.clear()
    page.free()


func check_staging(surface) -> void:
    var job = preload("res://scripts/voxel/distant_surface_job.gd").new()
    var sector = job.Sector.new()
    sector.side = Vector2i(1,0)
    sector.flowers = PackedFloat32Array([1,0,0,3, 0,1,0,4, 0,0,1,5, 1,1,1,1])
    for batch in [sector,sector.back,sector.bottom]:
        batch.v = PackedVector3Array([Vector3.ZERO, Vector3.UP, Vector3.FORWARD])
        batch.uv = PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
        batch.colors = PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE])
        batch.indices = PackedInt32Array([0,1,2])
    var patch := Vector2i.ZERO
    var key := Vector3i(0,1,0)
    for i in 4:
        var complete: bool = surface._prepare(patch,key,[sector],0)
        var node = surface._staging[patch].node
        check(complete==(i==3) and not node.visible and node.parts.size()==i+1,
            "prazo esgotado preserva montagem parcial sem duplicar lote %d" % i)
    var bottom = surface._staging[patch].node.parts[2]
    surface.camera_height_changed.emit(8)
    check(not bottom.visible,"bases das copas fora de vista no voo")
    surface.camera_height_changed.emit(0)
    check(bottom.visible,"descida reativa as bases antes de passar por elas")
    bottom.covered = true
    surface.camera_height_changed.emit(-8)
    check(not bottom.visible,"máscara local preservada na descida")


func run() -> void:
    check_streaming()
    check_route()
    check_camera_window()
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
