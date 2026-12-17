extends SceneTree
## Testes estruturais da Mina do Sino Partido, antes da montagem em voxels.
const Plan = preload("res://scripts/voxel/dungeon_plan.gd")
var failures := 0


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func _initialize() -> void:
    var sizes := {}
    var layouts := {}
    for i in 1000:
        var world_seed: int = [1557406479, 121126, 1][i] if i < 3 else i
        var region := Vector2i(i % 31 - 15, i % 37 - 18)
        var plan := Plan.generate(world_seed, region)
        var repeated := Plan.generate(world_seed, region)
        if not Plan.validate(plan) or plan != repeated:
            print("FAIL semente ", world_seed, " região ", region, " planta ", plan)
            quit(1)
            return
        sizes[plan.cells.size()] = true
        layouts[hash(plan)] = true
    check(sizes.size() == 4, "1000 plantas reproduzíveis de 5 a 8 salas")
    check(layouts.size() >= 32, "diversidade de plantas (%d)" % layouts.size())
    var original := Plan.generate(1, Vector2i.ZERO)
    var bad := original.duplicate(true)
    bad.cells[1] = bad.cells[0]
    check(not Plan.validate(bad), "rejeita sobreposição de salas")
    bad = original.duplicate(true)
    bad.cells[1] += Vector2i(2, 4)
    check(not Plan.validate(bad), "rejeita corredor descontínuo")
    bad = original.duplicate(true)
    bad.roles[bad.roles.find(Plan.KEY)] = Plan.GALLERY
    check(not Plan.validate(bad), "exige chave")
    bad = original.duplicate(true)
    bad.links[-1].x = 99
    check(not Plan.validate(bad), "rejeita índice inválido")
    bad = original.duplicate(true)
    var arena: int = bad.roles.find(Plan.ARENA)
    var key: int = bad.roles.find(Plan.KEY)
    var treasure: int = bad.roles.find(Plan.TREASURE)
    # Move o ramal da chave para fora da volta em U, atrás do portão.
    bad.cells[key] = bad.cells[arena] + bad.cells[treasure]
    for i in bad.links.size():
        if bad.links[i].y == key:
            bad.links[i].x = arena
    check(not Plan.validate(bad), "rejeita chave bloqueada pelo próprio portão")
    for kind in [Plan.GATE, Plan.SEAL, Plan.SHORTCUT]:
        bad = original.duplicate(true)
        for i in bad.links.size():
            if bad.links[i].z == kind:
                bad.links[i].z = Plan.OPEN
        check(not Plan.validate(bad), "rejeita passagem antecipada de tipo %d" % kind)
    check(Plan.validate(original), "a planta original continua válida")
    quit(int(failures != 0))
