extends SceneTree
## Mede o trabalho de reativação no thread principal em chunks pré-gerados da mesma seed.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")

func _initialize():
    bench.call_deferred()

func bench():
    var w = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(w)
    w.setup(121126,"user://bench",8,true)
    w.set_process(false)
    var gen = Terrain.new(121126)
    for z in range(-9,10):
        for x in range(-9,11):
            if mini(x*x+z*z,(x-1)*(x-1)+z*z)>82:
                continue
            var ch = Chunk.new(x,z)
            gen.generate_chunk(ch)
            ch.compute_heights()
            if ch.has_method("build_simulation_index"):
                ch.build_simulation_index()
            ch.state=1
            w.chunks[Vector2i(x,z)]=ch
    w.focus=Vector3(8.5,65,8.5)
    w._update_chunk_set()
    var frames: Array[int]=[]
    var crossings: Array[int]=[]
    var late: bool = w.has_method("_resume_simulation")
    for frame in range(2400):
        var x := 8.5 if ((frame/100)%2)==0 else 24.5
        w.focus=Vector3(x,65,8.5)
        var t=Time.get_ticks_usec()
        w._update_chunk_set()
        if late:
            w._resume_simulation()
        var us=Time.get_ticks_usec()-t
        if frame>=200:
            frames.append(us)
            if frame%100==0:
                crossings.append(us)
    frames.sort()
    crossings.sort()
    print("BENCH seed=121126 render=8 frames=",frames.size()," crossings=",crossings.size(),
        " frame_p99_us=",frames[floori(frames.size()*0.99)]," crossing_median_us=",crossings[crossings.size()/2],
        " crossing_p95_us=",crossings[floori(crossings.size()*0.95)]," max_us=",frames[-1])
    root.remove_child(w)
    w.free()
    if root.get_node("Sfx").has_method("stop_playback"):
        root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit()
