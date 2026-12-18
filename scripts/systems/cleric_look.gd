extends RefCounted
## Roupa original do clérigo. As caixas entram nas superfícies existentes,
## no pivô do tronco, do rosto ou do braço; nenhum nó de adereço separado.

const LINEN := Color("#f2dfb0")
const LINEN_SHADE := Color("#bd945f")
const BRASS := Color("#e4ae60")
const LIGHT := Color("#ffebbd")
const BINDING := Color("#7e4038")
const SPINE := Color("#b7784c")


static func decorate(box: Callable, part: String, who: Dictionary, side: int = 0) -> void:
    match part:
        "tronco":
            var width := clampf(float(who.get("width", .46)), .36, .56)
            _vestment(box, width)
        "cabeca":
            _hood(box)
        "braco":
            if side not in [-1, 1]:
                return
            box.call(Vector3(.203, .073, .251), Vector3(0, -.278, 0), LINEN_SHADE)
            if side == -1:
                _book(box)


static func _vestment(box: Callable, width: float) -> void:
    # Capa curta de ombros e estola longa sobre o tecido azul-petróleo.
    box.call(Vector3(width + .20, .128, .431), Vector3(0, .972, .025), LINEN_SHADE)
    box.call(Vector3(width + .075, .063, .401), Vector3(0, 1.028, .012), LINEN)
    box.call(Vector3(width * .70, .446, .053), Vector3(0, .758, .188), LINEN_SHADE)
    for side: int in [-1, 1]:
        var x := width * .234 * side
        box.call(Vector3(.094, .415, .046), Vector3(x, .776, -.192), LINEN)
        box.call(Vector3(.103, .048, .019), Vector3(x, .584, -.217), BRASS)
    # Broche do sol, redondo em dois ressaltos ortogonais e sem símbolo religioso real.
    box.call(Vector3(.101, .107, .026), Vector3(0, .893, -.222), SPINE)
    box.call(Vector3(.071, .051, .016), Vector3(0, .893, -.240), BRASS)
    box.call(Vector3(.051, .071, .018), Vector3(0, .893, -.240), LIGHT)


static func _hood(box: Callable) -> void:
    # Capuz baixo e largo. A aba fica acima das sobrancelhas; as abas laterais vão para trás.
    box.call(Vector3(.644, .105, .590), Vector3(0, .581, .023), LINEN_SHADE)
    box.call(Vector3(.548, .097, .445), Vector3(0, .646, .032), LINEN)
    box.call(Vector3(.664, .025, .605), Vector3(0, .532, .022), BRASS)
    box.call(Vector3(.458, .275, .101), Vector3(0, .420, .253), LINEN)
    for side: int in [-1, 1]:
        box.call(Vector3(.086, .243, .236), Vector3(.287 * side, .429, .153), LINEN_SHADE)


static func _book(box: Callable) -> void:
    # Volume de liturgia compacto junto ao punho, com capa e lombada em relevo.
    box.call(Vector3(.205, .182, .060), Vector3(-.047, -.393, -.143), LIGHT)
    box.call(Vector3(.222, .204, .026), Vector3(-.053, -.389, -.179), BINDING)
    box.call(Vector3(.222, .204, .024), Vector3(-.053, -.389, -.108), BINDING)
    box.call(Vector3(.037, .210, .092), Vector3(-.149, -.389, -.144), SPINE)
    box.call(Vector3(.051, .052, .013), Vector3(-.035, -.362, -.196), BRASS)
