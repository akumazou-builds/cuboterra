extends SceneTree
## Carga controlada de gravação, reabertura e falha de arquivo. Nunca use um save real.
const I=preload("res://scripts/core/ids.gd")
const Chunk=preload("res://scripts/voxel/voxel_chunk.gd")
const Storage=preload("res://scripts/voxel/chunk_storage.gd")
var g: Node3D
var saves: Node
var id := ""
var candidate := false
var source: PackedByteArray
var failed := 0
var passed := 0

func _initialize() -> void:
    call_deferred("_run")

func assert_case(ok: bool, label: String) -> void:
    if ok:
        passed += 1
        print("PASS ", label)
    else:
        failed += 1
        printerr("FAIL ", label)

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    root.get_node("Sfx").stop_playback()
    var manager := root.get_node("Game")
    saves = root.get_node("SaveManager")
    id=saves.create_world("Autosave matrix",1557406479,I.MODE_CREATIVE,0,3)
    if not manager.start_world(id):
        printerr("FAIL fail start")
        quit(2)
        return
    await scene_changed
    g=current_scene
    for i in range(3600):
        if g.started:
            break
        await physics_frame
    if not g.started:
        printerr("FAIL timeout start")
        quit(2)
        return
    candidate=g.has_method("_advance_autosave")
    g.set_gameplay(false)
    g.player.frozen=true
    g.world.set_process(false)
    g.set_process(false)
    var pos: Vector3 = g.player.global_position
    var center := Vector2i(floori(pos.x)>>4,floori(pos.z)>>4)
    source=g.world.chunks[center].blocks.duplicate()
    assert_case(g.save_game(), "initial synchronous fixture")
    for repeat in range(3):
        var cells: Array[Vector2i]=[]
        for j in range(128):
            var cell:=Vector2i(2200+j,1400+repeat)
            cells.append(cell)
            dirty_at(cell,I.PLANKS)
        await process_frame
        var new_stats:=drain(true)
        assert_case(check_bytes(cells,I.PLANKS), "new " + str(repeat) + " 128 full payloads reopened")
        for cell in cells:
            dirty_at(cell,I.GLASS)
        await process_frame
        var rewrite_stats:=drain(true)
        assert_case(check_bytes(cells,I.GLASS), "rewrite " + str(repeat) + " 128 full payloads reopened")
        print("TIMING candidate=",candidate," rep=",repeat," new=",new_stats," rewrite=",rewrite_stats)
        if candidate:
            assert_case(new_stats.steps==129 and rewrite_stats.steps==129 and new_stats.max_saved==1 and rewrite_stats.max_saved==1, "at most one of 128 per process; separate 129th metadata frame " + str(repeat))
        for cell in cells:
            g.world.chunks.erase(cell)
    if candidate:
        test_second_pass()
        test_bounded()
        test_manual()
    test_corruption()
    print("SUMMARY candidate=",candidate," passed=",passed," failed=",failed)
    manager.return_to_menu()
    await scene_changed
    await create_timer(.18).timeout
    quit(int(failed>0))

func dirty_at(cell:Vector2i, val:int)->void:
    if not g.world.chunks.has(cell):
        var ch:=Chunk.new(cell.x,cell.y)
        ch.blocks = source.duplicate()
        ch.state=1
        g.world.chunks[cell]=ch
    var ch:Variant=g.world.chunks[cell]
    ch.blocks[7900+(cell.x%127)]=val
    ch.modified=true
    g.world._modified_chunks[cell]=true

func check_bytes(cells:Array[Vector2i], val:int)->bool:
    var matches:=true
    for cell in cells:
        var expected:PackedByteArray=source.duplicate()
        expected[7900+(cell.x%127)]=val
        var got:=Storage.read_checked(g.world.world_dir,cell.x,cell.y)
        matches=matches and got.error==OK and got.blocks==expected
    return matches

func one_step(wake:bool)->Vector2:
    if wake:
        g._autosave=g.AUTOSAVE_SECONDS-.001
    var before:int=g.world._modified_chunks.size()
    var t:=Time.get_ticks_usec()
    g._process(.016)
    var elapsed:float=(Time.get_ticks_usec()-t)*.001
    return Vector2(elapsed,before-g.world._modified_chunks.size())

func running()->bool:
    return candidate and g._autosave_running

func drain(wake:bool)->Dictionary:
    var samples:Array[float]=[]
    var value:=one_step(wake)
    samples.append(value.x)
    var total:=value.x
    var max_saved:=int(value.y)
    while running() and samples.size()<512:
        value=one_step(false)
        samples.append(value.x)
        max_saved=maxi(max_saved,int(value.y))
        total+=value.x
    var final_ms:=samples.back() as float
    samples.sort()
    return {"steps":samples.size(),"max_saved":max_saved,"max_ms":samples[-1],"median_ms":samples[samples.size()/2],"sum_ms":total,"last_ms":final_ms,"dirty":g.world._modified_chunks.size()}

func text_end()->String:
    var box:Node=g.hud._msg_box
    if box.get_child_count()>0:
        return box.get_child(-1).text
    return ""

func test_second_pass()->void:
    var a:=Vector2i(3100,1900)
    var b:=Vector2i(3101,1900)
    var c:=Vector2i(3102,1900)
    dirty_at(a,I.PLANKS)
    dirty_at(b,I.GLASS)
    var before := g.world._modified_chunks.size() as int
    one_step(true)
    assert_case(before==2 and not g.world._modified_chunks.has(a) and g.world._modified_chunks.has(b) and running(), "first autosave step persisted A but not B")
    dirty_at(a,I.COBBLE)
    dirty_at(c,I.PLANKS)
    var out:=drain(false)
    assert_case(out.steps==5 and out.max_saved==1 and not g.world.has_unsaved_chunks() and text_end()=="Jogo salvo.", "bounded second pass picks edits and no premature HUD notice " + str(out))
    assert_case(check_bytes([a],I.COBBLE) and check_bytes([b],I.GLASS) and check_bytes([c],I.PLANKS), "rewrite A plus new C persisted in second pass")

func test_bounded()->void:
    var a:=Vector2i(3110,1900)
    var b:=Vector2i(3111,1900)
    dirty_at(a,I.PLANKS)
    dirty_at(b,I.GLASS)
    one_step(true)
    dirty_at(a,I.COBBLE)
    one_step(false)
    one_step(false)
    assert_case(g._autosave_second_pass and running(), "second passage exists")
    one_step(false)
    dirty_at(a,I.GLASS)
    one_step(false)
    assert_case(not running() and g.world._modified_chunks.has(a) and "Não foi possível" in text_end(), "ongoing edit is retained; second pass ends without false success")
    var out:=drain(true)
    assert_case(out.steps==2 and check_bytes([a],I.GLASS) and not g.world.has_unsaved_chunks() and text_end()=="Jogo salvo.", "next cycle success after ongoing edits cease")

func test_manual()->void:
    var a:=Vector2i(3120,1900)
    var b:=Vector2i(3121,1900)
    dirty_at(a,I.PLANKS)
    dirty_at(b,I.GLASS)
    one_step(true)
    assert_case(running() and g.world.has_unsaved_chunks(), "manual test starts with in-flight dirty queue")
    assert_case(g.save_game() and not running() and not g.world.has_unsaved_chunks() and g._autosave_chunks.is_empty(), "manual save cancels queue and flushes")
    one_step(false)
    assert_case(not running() and check_bytes([a],I.PLANKS) and check_bytes([b],I.GLASS), "no stale auto replay after manual write")

func test_corruption()->void:
    var a:=Vector2i(3130,1900)
    var b:=Vector2i(3131,1900)
    dirty_at(a,I.GLASS)
    dirty_at(b,I.COBBLE)
    var bad_file:=Storage.chunk_path(g.world.world_dir,a.x,a.y)
    var damaged:=PackedByteArray([82,65,77,33,6,7,8])
    assert_case(Storage.atomic_write_bytes(bad_file,damaged),"fixture writes damaged placeholder on disposable world")
    var meta_before:Dictionary=saves.load_meta(id)
    var before_clock:=meta_before.get("play_time",0.0) as float
    var out:=drain(true)
    assert_case(not running() and g.world._modified_chunks.has(a) and FileAccess.get_file_as_bytes(bad_file)==damaged and "Não foi possível" in text_end(), "incompatible old chunk retained, retry advertised " + str(out))
    if candidate:
        assert_case(out.steps == 3 and out.max_saved == 1 and g.world._modified_chunks.size() == 1 and not g.world._modified_chunks.has(b) and check_bytes([b],I.COBBLE) and saves.load_meta(id).get("play_time",0.0)==before_clock, "metadata not advanced; independent healthy chunk did persist despite preceding corrupt entry")
    assert_case(DirAccess.remove_absolute(bad_file)==OK,"only test removes damaged fixture file before retry")
    var repaired:=drain(true)
    assert_case(not g.world.has_unsaved_chunks() and check_bytes([a],I.GLASS) and check_bytes([b],I.COBBLE) and text_end()=="Jogo salvo.", "retry writes both correct payloads " + str(repaired))
