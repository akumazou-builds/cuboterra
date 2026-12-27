extends SceneTree
## Exercita a edição, colisão e persistência sem tocar em mundos do perfil.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Volume = preload("res://scripts/living/volume.gd")
const Store = preload("res://scripts/voxel/chunk_storage.gd")
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func check(ok: bool, label: String) -> void:
    if not ok:
        failed += 1
        push_error(label)


func _run() -> void:
    var dir := "user://check_living_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
    if DirAccess.make_dir_absolute(dir) != OK or DirAccess.make_dir_absolute(dir+"/chunks") != OK:
        quit(2)
        return
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(world)
    world.living = true
    world.setup(121126,dir,2,true)
    var ch := Chunk.new(0,0)
    ch.living = Volume.new()
    check(not ch.living.load_column(ch,121126,dir),"O diretório deveria estar vazio")
    ch.compute_heights()
    ch.state = 1
    world.chunks[Vector2i.ZERO] = ch
    check(world.get_block(8,64,11)==Ids.GRASS and world.find_standing_y(8,11)==65,"Clareira")
    check(not world.set_block(0,-256,0,Ids.AIR) and not world.set_block(0,512,0,Ids.STONE),"Fronteiras")
    var snapshot: PackedByteArray = ch.living.blocks
    ch.living.shared = true
    var levels := [-255,-129,-128,-1,0,127,128,255,256,383,384,511]
    for y: int in levels:
        check(world.build_height(y),"Altura de construção %d"%y)
        if world.get_block(0,y,0) != Ids.AIR:
            check(world.set_block(0,y,0,Ids.AIR),"Remover em %d"%y)
        check(not world.is_solid(0,y,0),"Ar em %d"%y)
        check(world.set_block(0,y,0,Ids.PLANKS) and world.is_solid(0,y,0),"Construir em %d"%y)
        check((ch.dirty_mask & (1<<((y-Volume.LOW)>>4))) != 0,"Seção %d"%y)
    check(snapshot[-256] == Ids.AIR and ch.living.highest == 511,"Snapshot e teto")
    check(world.set_block(1,-128,0,Ids.TORCH),"Luz profunda")
    check(world.save_modified_chunks()==1,"Gravar")
    var read := Chunk.new(0,0)
    read.living = Volume.new()
    check(read.living.load_column(read,121126,dir),"Reabrir")
    check(read.living.floor_y == ch.living.floor_y,"Piso após recarga")
    var terrain := preload("res://scripts/living/terrain.gd").new()
    for pair in [Vector2i(0,-1),Vector2i(0,-2),Vector2i(-1,-3),Vector2i(-4,-1),Vector2i(5,2)]:
        for seed_value in [121126, 0, -135]:
            var generated := terrain.generate(pair.x,pair.y,seed_value)
            check(terrain.saved_floors(pair.x,pair.y,seed_value) == generated.floor,"Piso de %s" % pair)
    read.scan_torches()
    check(Vector3i(1,-128,0) in read.torches,"Luz após recarga")
    check(read.living.blocks == ch.living.blocks and read.living.top == ch.living.top,"Conteúdo da coluna")
    world.free()
    DirAccess.remove_absolute(Store.chunk_path(dir,0,0))
    DirAccess.remove_absolute(dir+"/chunks")
    DirAccess.remove_absolute(dir)
    print("Mundo Vivo | %d níveis | %d falhas" % [levels.size(),failed])
    quit(1 if failed else 0)
