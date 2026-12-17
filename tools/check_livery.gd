extends SceneTree
## Verificação dos pivôs e da identidade visual sem alterar o mundo.
func _initialize() -> void:
    call_deferred("run")


func run() -> void:
    var town = load("res://scripts/systems/residents.gd")
    var model = load("res://scripts/systems/resident_model.gd")
    var seed_value := 1557406479
    var a: Dictionary = town.profile(seed_value,Vector2i.ZERO,80)
    var b: Dictionary = town.profile(seed_value,Vector2i.ZERO,84)
    var ok: bool = a.livery == b.livery and a == town.profile(seed_value,Vector2i.ZERO,80)
    for job in ["Cavaleiro","Arqueiro","Lavrador","Apicultor","Mercador","Ordenhador","Ferreiro"]:
        var root_model := Node3D.new()
        a.job = job
        model.new().make(root_model,a)
        var matches := root_model.get_child_count()==(7 if job=="Arqueiro" else 6)
        for part in ["Tronco","Rosto","Braco1","Braco-1","Perna1","Perna-1"]:
            matches = matches and root_model.has_node(part)
        print("PASS " if matches else "FAIL ",job)
        ok = ok and matches
        root_model.free()
    print("PASS " if ok else "FAIL ","cores estáveis e pivôs preservados")
    quit(int(not ok))
