extends RefCounted
## Junco e cobre oxidado. Peças originais fundidas às superfícies do morador.

const BARK := Color("#544738")
const REED := Color("#787349")
const MOSS := Color("#68794d")
const CLOTH := Color("#54684d")
const WET := Color("#364d45")
const COPPER := Color("#b17650")
const MINT := Color("#8fc6a3")


static func decorate(box: Callable, part: String, who: Dictionary, side: int = 0) -> void:
    match part:
        "tronco":
            _apron(box, float(who.get("width", 0.47)))
        "cabeca":
            _reed_hat(box)
        "braco":
            _sleeve(box, side)


static func _apron(box: Callable, width: float) -> void:
    # Canga larga e avental de lona, mais escuro onde foi molhado.
    box.call(Vector3(width + .075,.168,.412), Vector3(0,.987,.008), MOSS)
    box.call(Vector3(width * .74,.42,.054), Vector3(0,.765,-.199), CLOTH)
    box.call(Vector3(width * .74,.105,.063), Vector3(0,.606,-.204), WET)
    box.call(Vector3(.084,.068,.075), Vector3(-.07,.562,-.201), WET)
    box.call(Vector3(.052,.176,.055), Vector3(-.098,.945,-.208), BARK)
    box.call(Vector3(.052,.150,.055), Vector3(.101,.934,-.208), BARK)
    box.call(Vector3(.074,.062,.041), Vector3(.101,.925,-.245), COPPER)
    box.call(Vector3(.103,.076,.066), Vector3(.047,.744,.213), WET)


static func _reed_hat(box: Callable) -> void:
    # A aba caída de um lado e erguida do outro quebra a simetria sem uma ponta alta.
    box.call(Vector3(.79,.061,.655), Vector3(0,.550,.012), REED)
    box.call(Vector3(.227,.062,.506), Vector3(-.419,.522,.018), BARK)
    box.call(Vector3(.220,.054,.485), Vector3(.418,.571,.026), REED.lightened(.10))
    box.call(Vector3(.57,.102,.48), Vector3(-.030,.610,.035), REED)
    box.call(Vector3(.41,.080,.371), Vector3(-.094,.661,.026), MOSS)
    box.call(Vector3(.238,.051,.290), Vector3(-.174,.708,.028), REED.lightened(.08))
    box.call(Vector3(.577,.046,.488), Vector3(-.031,.594,.035), BARK)
    box.call(Vector3(.059,.065,.039), Vector3(.168,.610,-.218), COPPER)
    box.call(Vector3(.029,.094,.035), Vector3(.195,.639,-.222), MINT)


static func _sleeve(box: Callable, side: int) -> void:
    if side == 0:
        return
    box.call(Vector3(.206,.330,.262), Vector3(0,-.127,.007), CLOTH)
    if side < 0:
        # Frasco opaco, com gravação clara de nível. Segue o pivô da mão.
        box.call(Vector3(.137,.187,.132), Vector3(0,-.404,-.151), Color("#496c58"))
        box.call(Vector3(.073,.054,.076), Vector3(0,-.297,-.150), Color("#719d80"))
        box.call(Vector3(.086,.043,.093), Vector3(0,-.253,-.150), BARK)
        box.call(Vector3(.082,.066,.013), Vector3(0,-.433,-.219), MINT)
    else:
        box.call(Vector3(.214,.043,.250), Vector3(0,-.284,0), COPPER)
