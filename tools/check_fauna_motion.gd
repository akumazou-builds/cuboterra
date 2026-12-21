extends SceneTree
## Rodar com XDG_DATA_HOME descartável. Verifica modelos reais, sem estimar FPS.
var Animal: Script
var Squirrel: Script
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
var scene: Node
var point := Vector3(25.2,72.5,10.7)


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, description: String) -> void:
    print("PASS " if ok else "FAIL ", description)
    failures += int(not ok)


func create(kind: int, data: Dictionary) -> Node3D:
    var animal = Squirrel.new() if kind == Animal.Kind.SQUIRREL else Animal.new()
    scene.mobs.add_child(animal)
    animal.global_position = point
    animal.setup(scene.mobs,kind,data)
    animal.set_physics_process(false)
    return animal


func run() -> void:
    Animal = load("res://scripts/systems/animal.gd")
    Squirrel = load("res://scripts/systems/squirrel.gd")
    seed(1557406479)
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "1557406479"
    current_scene._on_create_confirm()
    await scene_changed
    scene = current_scene
    while not scene.started:
        await physics_frame
    point = scene.player.global_position
    for kind in [Animal.Kind.HORSE,Animal.Kind.PONY,Animal.Kind.BOAT]:
        var mount = create(kind,{"saddle":kind != Animal.Kind.BOAT})
        var expected: float = .405 if kind == Animal.Kind.BOAT else (mount._visual.get_node("Sela").position.y + .415) * mount._visual.scale.y
        check(is_equal_approx(mount.visual_seat_height(),expected),"assento visual " + Animal.Kind.keys()[kind])
        mount.free()
    var horse = create(Animal.Kind.HORSE,{})
    horse._idle_phase = .7
    horse._wander_time = .85
    horse._animate_legs(.016)
    check(horse._head.rotation.x < 0 and horse._ears.rotation.x > 0,"pastagem e orelhas")
    horse._flee_time = 1.0
    horse._animate_legs(.016)
    check(horse._ears.rotation.x < 0,"fuga suspende repouso")
    horse.body.pos = point + Vector3.RIGHT * 24
    var ticks := 0
    for i in range(60):
        ticks += int(horse._detail_step(1.0/60.0))
    check(ticks == 15,"24 blocos, 15 atualizações")
    # Em fuga, sem deslocamento, o alvo dos dois eixos é neutro.
    horse._head.rotation = Vector3(-.3, .09, 0)
    for i in range(4):
        horse._animate_legs(1.0/60.0)
    var medium_pose: Vector3 = horse._head.rotation
    horse.body.pos = point
    horse._head.rotation = Vector3(-.3, .09, 0)
    for i in range(4):
        horse._animate_legs(1.0/60.0)
    check(medium_pose.is_equal_approx(horse._head.rotation) and medium_pose.y > 0.0
        and medium_pose.y < .09, "retorno suave da cabeça equivalente a 15 e 60 Hz")
    horse.body.pos = point + Vector3.RIGHT * 40
    var phase: float = horse._idle_phase
    horse._velocity.x = 2.0
    horse._animate_legs(.1)
    check(horse._idle_phase == phase and horse._ears.rotation.is_zero_approx()
        and horse._legs[0].rotation.x != 0,"40 blocos, detalhes suspensos e locomoção ativa")
    horse.body.pos = point
    check(horse._detail_step(.016),"reativa ao voltar")
    var settings := root.get_node("Settings")
    settings.animate_animals = false
    phase = horse._idle_phase
    horse._animate_legs(.1)
    check(horse._idle_phase == phase and not horse._detail_active and horse._legs[0].rotation.x != 0,
        "sem gestos de perto, locomoção preservada")
    settings.animate_animals = true
    check(horse._detail_step(.016),"gestos voltam sem recriar o animal")
    horse.free()
    var squirrel = create(Animal.Kind.SQUIRREL,{"homeless":true})
    squirrel.carrying = true
    check(squirrel._held_nut.visible,"noz ao carregar")
    squirrel.carrying = false
    check(not squirrel._held_nut.visible,"noz guardada")
    squirrel.free()
    var world_id: String = scene.world_id
    scene.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.16).timeout
    print("FAUNA_MOTION failures=", failures)
    quit(int(failures > 0))
