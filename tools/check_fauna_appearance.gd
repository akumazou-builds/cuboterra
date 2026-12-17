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
    var counts := [0,0,0]
    for roll in range(100):
        var coat: int = Animal.Appearance.inherit_coat(1,0,3,roll,roll)
        counts[coat] += 1
    check(counts == [45,45,10], "45/45/10 em cem resultados de herança")
    for kind in range(Animal.COATS.size()):
        var valid := true
        var maximum := 0
        if Animal.COATS[kind] <= 1:
            continue
        var signatures := {}
        for coat in range(Animal.COATS[kind]):
            var animal := create(kind,{"coat":coat,"homeless":true,"mane":2,"markings":3})
            var packed: Dictionary = scene.mobs._guard_state(animal)
            var restored := create(kind,JSON.parse_string(JSON.stringify(packed)))
            var before: Array = animal._visual.find_children("*","MeshInstance3D",true,false)
            var after: Array = restored._visual.find_children("*","MeshInstance3D",true,false)
            maximum = maxi(maximum, before.size())
            valid = valid and before.size() == after.size() and before.size() > 0 and restored.coat_variant == coat
            var ids := []
            for k in range(before.size()):
                valid = valid and before[k].mesh == after[k].mesh
                ids.append(before[k].mesh.get_instance_id())
            signatures[ids] = true
            if kind in [Animal.Kind.HORSE,Animal.Kind.PONY]:
                valid = valid and restored.mane_variant == 2 and restored.markings == 3
            animal.free()
            restored.free()
        check(valid and signatures.size() == Animal.COATS[kind],
            "%s, %d variações distintas, persistência e cache, até %d malhas" % [Animal.Kind.keys()[kind],signatures.size(),maximum])
    var old := create(Animal.Kind.HORSE,{"coat":3,"speed":9.0,"jump":3.0})
    check(old.coat_variant == 3 and old.mane_variant == 0 and old.markings == 0 and old.run_speed == 9.0 and old.jump_height == 3.0, "cavalo da fase 3")
    old.free()
    var a = scene.mobs.spawn_animal(Animal.Kind.HORSE,point,{"coat":4,"mane":1,"markings":1})
    var b = scene.mobs.spawn_animal(Animal.Kind.HORSE,point+Vector3.RIGHT,{"coat":6,"mane":2,"markings":2})
    scene.mobs.feed_for_breeding(a,Ids.APPLE,20.0)
    scene.mobs.feed_for_breeding(b,Ids.APPLE,20.0)
    var pony = scene.mobs.animals.back()
    check(pony.kind == Animal.Kind.PONY and pony.mane_variant in [1,2] and pony.markings in [1,2], "crina e manchas dos pais no pônei")
    var traits := [pony.coat_variant,pony.mane_variant,pony.markings]
    pony.dwarf = false
    pony._grow_up()
    pony.equip_saddle()
    check(pony.kind == Animal.Kind.HORSE and traits == [pony.coat_variant,pony.mane_variant,pony.markings]
        and pony._visual.has_node("Sela"), "crescimento e sela mantêm os traços")
    check(Animal.Appearance._meshes.size() <= Animal.Appearance.CACHE_LIMIT, "limite do cache")
    var world_id: String = scene.world_id
    scene.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.16).timeout
    print("FAUNA_APPEARANCE failures=", failures)
    quit(int(failures > 0))
