extends SceneTree

# Rode com --headless --fixed-fps 60 e um XDG_DATA_HOME temporário por build.
# Os dois pontos de medida englobam as callbacks de processo, sem medir GPU ou apresentação.
class Probe extends Node:
    var sample: Callable
    func _process(_delta: float):
        sample.call()

var stamp := 0
var callbacks: Array[int] = []
var recording := false

func _initialize():
    run.call_deferred()

func run():
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed=false
    current_scene._seed_edit.text="121126"
    current_scene._on_create_confirm()
    await scene_changed
    var game=current_scene
    while not game.started: await process_frame
    game.world.set_render_distance(8)
    var p=game.player
    p.creative=true
    p.flying=true
    var flight := "--flight" in OS.get_cmdline_user_args()
    var start: Vector3=p.position+Vector3.UP*50.0
    var early:=Probe.new()
    early.process_priority=-1000
    early.sample=func(): stamp=Time.get_ticks_usec()
    var late:=Probe.new()
    late.process_priority=1000
    late.sample=func():
        if recording: callbacks.append(Time.get_ticks_usec()-stamp)
    root.add_child(early)
    root.add_child(late)
    if flight:
        p.teleport(start)
        p.rotation.y = 0
        p.input_enabled = true
    for i in range(2400):
        recording=i>=1200
        var offset := maxf(i-1199,0.0)*.12
        if flight:
            if i==1200:
                Input.action_press("move_forward")
        else:
            p.teleport(start+Vector3(offset,0,offset*.32))
        # Reserva tempo de parede idêntico para geração no worker em ambos os testes.
        OS.delay_usec(2500)
        await process_frame
    if flight:
        Input.action_release("move_forward")
        var travel: float = start.distance_to(p.position)
        print("FLIGHT distance=",travel)
        if travel < 150 or travel > 161:
            push_error("Trajeto de voo fora do intervalo esperado")
            quit(1)
            return
    recording=false
    callbacks.sort()
    print("ROUTE seed=121126 radius=8 samples=",callbacks.size()," p50_us=",callbacks[callbacks.size()/2],
        " p95_us=",callbacks[floori(callbacks.size()*.95)]," p99_us=",callbacks[floori(callbacks.size()*.99)]," max_us=",callbacks[-1])
    game.queue_free()
    await process_frame
    var audio=root.get_node("Sfx")
    if audio.has_method("stop_playback"): audio.stop_playback()
    # O relógio de --fixed-fps avança mais rápido que a thread de áudio.
    OS.delay_msec(200)
    await process_frame
    quit()
