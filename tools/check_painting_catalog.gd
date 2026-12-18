extends SceneTree

const Art = preload("res://scripts/systems/paintings.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Catalog = preload("res://scripts/systems/village_painting_catalog.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Villages = preload("res://scripts/voxel/villages.gd")
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0

class TestWorld:
    var cells := {}
    func get_block(x: int, y: int, z: int) -> int:
        return cells.get(Vector3i(x,y,z), 0)
    func is_simulation_active(_x: int, _z: int) -> bool:
        return true

class GeneratedWorld:
    signal simulation_activated(key: Vector2i)
    signal simulation_deactivated(key: Vector2i)
    var generator := Terrain.new(121126, 1.0, false)
    var chunks := {}
    func get_block(x: int, y: int, z: int) -> int:
        var ch = chunks.get(Vector2i(x >> 4,z >> 4))
        return ch.blocks[(x & 15) + ((z & 15) << 4) + (y << 8)] if ch != null else 0
    func is_simulation_active(x: int, z: int) -> bool:
        return chunks.has(Vector2i(x >> 4,z >> 4))

class GameShell extends Node:
    var enabled := true
    func set_gameplay(on: bool) -> void:
        enabled = on

class InventoryShell extends RefCounted:
    var stack := Stack.new(Ids.PAINTING, 2)
    func get_stack(_slot: int):
        return stack
    func consume_from_slot(_slot: int, count: int) -> void:
        stack.count -= count

class ActorShell extends Node:
    var creative := false
    var inventory := InventoryShell.new()
    func active_slot() -> int:
        return 0

func _initialize() -> void:
    test.call_deferred()

func check(ok: bool, name: String) -> bool:
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", name)
    return ok

func test() -> void:
    var art := Art.new()
    root.add_child(art)
    var wall := TestWorld.new()
    art._world = wall
    var digests := {}
    var sizes := {}
    var fits := true
    var improved := 0
    for id: String in Catalog.WORKS:
        var row: Array = Catalog.WORKS[id]
        var img := Catalog.image(id)
        var s: Vector2i = row[1]
        var d := img.get_size()
        sizes[s] = true
        fits = fits and d.x <= 128 and d.y <= 128 and d.x*s.y == d.y*s.x
        if d.x > 32 or d.y > 32:
            improved += 1
        digests[Marshalls.raw_to_base64(img.get_data())] = true
    check(Catalog.WORKS.size() == 52 and digests.size() == 52 and improved == 30 and fits and sizes.size() >= 10,
        "52 desenhos distintos, 30 em resolução maior")
    check(sizes.has(Vector2i(1,1)) and sizes.has(Vector2i(8,6)), "extremos 1×1 e 8 de largura × 6 de altura")
    check(Catalog.image("raw_deborite").get_size() == Vector2i(32,24) and Catalog.image("miners_crest").get_size() == Vector2i(32,24),
        "os dois aprovados têm exatamente 32×24 pixels")
    for face: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
        wall.cells.clear()
        var anchor := Vector4i(14,60,14,face.x+2*face.z)
        var coverage := Art._coverage(anchor,face,Vector2i(8,6))
        for cell in coverage:
            wall.cells[Vector3i(cell.x,cell.y,cell.z)] = Ids.PLANKS
        var end: Vector4i = coverage.back()
        wall.cells[Vector3i(end.x,end.y,end.z)] = Ids.GLASS
        check(not art._fit(anchor,face,Vector2i(8,6)), "não cobre vidro; face " + str(face))
        wall.cells[Vector3i(end.x,end.y,end.z)] = Ids.PLANKS
        wall.cells[Vector3i(end.x,end.y,end.z)+face] = Ids.STONE
        check(not art._fit(anchor,face,Vector2i(8,6)), "não ocupa frente bloqueada; face " + str(face))
        wall.cells.erase(Vector3i(end.x,end.y,end.z)+face)
        check(art._fit(anchor,face,Vector2i(8,6)), "encaixa inclusive entre chunks; face " + str(face))
        art.hang(anchor,face,Catalog.image("raw_deborite"),"raw_deborite")
        var frame: Dictionary = art.frames[anchor]
        check(art._cell_owner.size() == 48 and art._cell_owner[end] == anchor
            and frame.node.mesh.size.is_equal_approx(Vector3(7.98,5.98,0.05))
            and frame.node.get_child(0).material_override.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST,
            "moldura de parede e índice de todas as células; face " + str(face))
        check(not art._fit(end,face,Vector2i.ONE), "não sobrepõe outro quadro; face " + str(face))
        var save := {}
        art.save_to(save)
        art.remove_frame(anchor)
        art.restore(JSON.parse_string(JSON.stringify(save)))
        check(art.frames[anchor].image.get_data() == Catalog.image("raw_deborite").get_data(),
            "ID e arte íntegros depois de serializar; face " + str(face))
        art.remove_frame(anchor)
    var key := Vector4i(1,62,1,2)
    var blank := Image.create(128,128,false,Image.FORMAT_RGB8)
    blank.fill(Color.RED)
    art.hang(key,Vector3i.BACK,blank)
    var old := {}
    art.save_to(old)
    art.remove_frame(key)
    art.restore(old)
    check(art.frames[key].image.get_pixel(63,64).is_equal_approx(Color.RED), "formato antigo de tela pintada preservado")
    art.remove_frame(key)
    art.hang(key,Vector3i.BACK,Catalog.image("bee_seal"),"bee_seal",true)
    var save := {}
    art.save_to(save)
    check(save.is_empty(), "decoração natural intacta não duplica no save")
    art.remove_frame(key,true)
    art.save_to(save)
    art._removed_village_frames.clear()
    art.restore(save)
    check(art._removed_village_frames.has(key), "quadro de vila retirado não renasce após reabrir")
    var gen := GeneratedWorld.new()
    var village_art := Art.new()
    root.add_child(village_art)
    village_art.setup_village(gen)
    var plan := Villages.plan(gen.generator,Vector2i.ZERO)
    for plot: Array in plan.plots.values():
        var a: Vector3i = plot[0]
        var f: Vector2i = plot[1]
        var c := Vector2i((a.x - 3*f.x) >> 4,(a.z - 3*f.y) >> 4)
        if not gen.chunks.has(c):
            var ch := Chunk.new(c.x,c.y)
            gen.generator.generate_chunk(ch)
            gen.chunks[c] = ch
            gen.simulation_activated.emit(c)
    var count := village_art.frames.size()
    check(count >= 3, "casas de uma vila gerada pela seed decoram paredes: %d" % count)
    var sites: Array = village_art.frames.keys()
    for c: Vector2i in gen.chunks:
        gen.simulation_activated.emit(c)
    check(village_art.frames.size() == count, "ativação repetida não duplica quadros")
    for c: Vector2i in gen.chunks:
        gen.simulation_deactivated.emit(c)
    check(village_art.frames.is_empty() and village_art._cell_owner.is_empty(), "desativar chunks libera nós e índices")
    for c: Vector2i in gen.chunks:
        gen.simulation_activated.emit(c)
    check(village_art.frames.keys() == sites, "reativação da vila escolhe as mesmas faces e obras")
    var shell := GameShell.new()
    root.add_child(shell)
    var actor := ActorShell.new()
    shell.add_child(actor)
    var picker_art := Art.new()
    actor.add_child(picker_art)
    picker_art._world = wall
    wall.cells.clear()
    for cell in Art._coverage(key,Vector3i.BACK,Vector2i(8,6)):
        wall.cells[Vector3i(cell.x,cell.y,cell.z)] = Ids.STONE
    picker_art._choose_art(actor,key,Vector3i.BACK)
    var picker: AcceptDialog = picker_art._picker
    if check(is_instance_valid(picker) and paused and not shell.enabled, "diálogo abre e pausa só durante a escolha"):
        var options: OptionButton = picker.find_children("*","OptionButton",true,false)[0]
        check(options.item_count == 52, "diálogo apresenta todos os tamanhos que cabem")
        options.select(options.item_count - 1)
        picker.get_ok_button().pressed.emit()
        await process_frame
        check(picker_art.frames.has(key) and actor.inventory.stack.count == 1 and not paused and shell.enabled,
            "botão pendura pintura, consome uma tela e devolve o controle")
    print("PINTURAS_CATALOGO falhas=", failures)
    quit(failures)
