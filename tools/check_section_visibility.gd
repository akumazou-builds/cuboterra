extends SceneTree
const Sight = preload("res://scripts/voxel/section_visibility.gd")
var failed := 0

func check(ok: bool, note: String) -> void:
    if not ok:
        failed += 1
    print("PASS " if ok else "FAIL ",note)

func _initialize() -> void:
    var cells := PackedByteArray()
    cells.resize(4096)
    cells.fill(3)
    var solid := Sight.blockers(PackedByteArray())
    var graph := Sight.new()
    var zero := Vector3i.ZERO
    var mid := Vector3i(2,2,2)
    var i := 2+32+512
    cells[i] = 0
    graph.links[zero] = Sight.build(cells,0,solid)
    check(graph._origin_mask(zero,mid)==0,"câmara fechada")
    check(graph._origin_mask(zero,mid+Vector3i.UP)==-1,"câmera dentro de sólido não descarta")
    for x in range(3,16):
        cells[i+x-2] = 0
    cells[i+9] = 20
    cells[i+10] = 23
    cells[i+11] = 16
    graph.links[zero] = Sight.build(cells,0,solid)
    check(graph._origin_mask(zero,mid)==2,"abertura de um bloco, vidro, água e folhas")
    cells.fill(3)
    for x in range(16): cells[i+x-2] = 0
    cells[i+7] = 3
    graph.links[Vector3i.RIGHT] = Sight.build(cells,0,solid)
    var end := Vector3i.RIGHT*2
    var seen := graph.reachable(zero,2,zero,end)
    check(seen.has(Vector3i.RIGHT) and not seen.has(end),"parede visível, galeria desconectada oculta")
    cells[i+7] = 0
    graph.links[Vector3i.RIGHT] = Sight.build(cells,0,solid)
    seen = graph.reachable(zero,2,zero,end)
    check(seen.has(end),"escavação conecta a galeria")
    var node := MeshInstance3D.new()
    graph.track(zero,MeshInstance3D.new())
    graph.track(end,node)
    graph.update(Vector3(mid),true)
    check(node.layers==1,"galeria aberta")
    cells[i+7] = 3
    graph.connect_section(Vector3i.RIGHT,Sight.build(cells,0,solid))
    graph.update(Vector3(mid),true)
    check(node.layers==0,"fechar passagem retira a malha")
    graph.update(Vector3(mid),false)
    check(node.layers==1,"atlas incompatível mantém a malha")
    graph.nodes[zero].free()
    node.free()
    print("VISIBILITY failures=",failed)
    quit(int(failed>0))
