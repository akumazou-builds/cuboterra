extends SceneTree
## Diagnóstico local. Não abre sala, não envia dados, não imprime endereços.
const Session = preload("res://scripts/network/lan_session.gd")
var errors := 0


func check(ok: bool, label: String) -> void:
    if not ok:
        errors += 1
        printerr("FAIL ",label)


func _initialize() -> void:
    var list := PackedStringArray(["192.168.0.1","::FFFF:26.1.2.3","26.3.2.1"])
    check(Session._select_radmin(list)=="26.1.2.3","endereço mapeado")
    check(Session._select_radmin(list,"26.3.2.1")=="26.3.2.1","interface do anfitrião")
    check(Session._select_radmin(list,"26.4.2.1").is_empty(),"endereço de outro computador")
    check(Session._select_radmin(PackedStringArray(["26.3.4.999","26.x","127.0.0.1","8.8.8.8"])).is_empty(),"endereços inválidos")
    check(Session._select_radmin(PackedStringArray()).is_empty(),"sem adaptador")
    var address := Session._local_radmin()
    var fallback := Session._windows_radmin(address)
    print("Radmin · detecção local ",not address.is_empty()," · alternativa Windows ",not fallback.is_empty())
    if "--require-adapter" in OS.get_cmdline_user_args():
        check(not address.is_empty() and fallback==address,"adaptador Windows real")
    print("Radmin · ",errors," falhas")
    quit(int(errors>0))
