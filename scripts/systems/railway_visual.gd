extends RefCounted
## Malhas originais para o registro de trilhos: sem voxels novos, cena ou atlas.
## A célula do trilho é o cubo de ar acima do piso. Malha começa em x/z=0..1.
## Carrinho centrado no eixo/na origem e apontando para -Z. Bote sua origem em
## Vector3(célula) + route_point(...) + Vector3.UP * TRACK_HEIGHT.

const NORTH := 1
const EAST := 2
const SOUTH := 4
const WEST := 8
const PORT_MASK := 15
const TRACK_HEIGHT := 0.105
const CART_SEAT := Vector3(0, 0.40, 0)
const GAUGE_HALF := 0.192
const RAIL_HALF := 0.027
const PORTS := [NORTH, EAST, SOUTH, WEST]
const TRACK_BED := Color("#604632")
const TRACK_GRAIN := Color("#896a45")
const RAIL_TOP := Color("#aeb1a7")
const RAIL_SIDES := Color("#6a7472")
const RAIL_SHADOW := Color("#454d50")
const BRONZE := Color("#c18b52")
const DARK_IRON := Color("#292e35")
const CART_IRON := Color("#56676a")
const CART_PANEL := Color("#426769")
const CART_RIM := Color("#78908c")
const CART_WOOD := Color("#98704b")
const CART_WOOD_DARK := Color("#625040")
const CENTER := Vector3(0.5, 0.0, 0.5)
static var _material: StandardMaterial3D
static var _track_cache: Dictionary[int, ArrayMesh] = {}
static var _cart: ArrayMesh
static var _powered_cache: Dictionary[ArrayMesh, ArrayMesh] = {}


static func material() -> StandardMaterial3D:
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.vertex_color_use_as_albedo = true
        _material.roughness = 0.84
    return _material


static func direction(port: int) -> Vector3i:
    match port:
        NORTH: return Vector3i.FORWARD
        EAST: return Vector3i.RIGHT
        SOUTH: return Vector3i.BACK
        WEST: return Vector3i.LEFT
    return Vector3i.ZERO


static func port_at(port: int) -> Vector3:
    return CENTER + Vector3(direction(port)) * 0.5


## De uma borda à outra. O centro serve também como terminal (port = 0).
## Tangentes na divisa seguem o eixo do trilho na célula vizinha.
static func route_point(in_port: int, out_port: int, progress: float) -> Vector3:
    var t := clampf(progress, 0.0, 1.0)
    var a := port_at(in_port)
    var b := port_at(out_port)
    if in_port == 0 or out_port == 0 or direction(in_port) == -direction(out_port):
        return a.lerp(b, t)
    return a.lerp(CENTER, t).lerp(CENTER.lerp(b, t), t)


static func route_tangent(in_port: int, out_port: int, progress: float) -> Vector3:
    var delta: Vector3
    if in_port == 0 or out_port == 0 or direction(in_port) == -direction(out_port):
        delta = port_at(out_port) - port_at(in_port)
    else:
        delta = (CENTER - port_at(in_port)).lerp(port_at(out_port) - CENTER, clampf(progress, 0.0, 1.0))
    return delta.normalized() if not delta.is_zero_approx() else Vector3.FORWARD


static func track_mesh(mask: int) -> ArrayMesh:
    mask &= PORT_MASK
    if not _track_cache.has(mask):
        var st := SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        st.set_material(material())
        append_track(st, mask)
        st.index()
        _track_cache[mask] = st.commit()
    return _track_cache[mask]


static func slope_mesh(port: int) -> ArrayMesh:
    var key := PORT_MASK + port
    if not _track_cache.has(key):
        var base := track_mesh(port | (1 << ((PORTS.find(port) + 2) % 4)))
        var data := base.surface_get_arrays(0)
        var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
        var rise := Vector3(direction(port))
        for index in vertices.size():
            vertices[index].y += .5 + (vertices[index] - CENTER).dot(rise)
            normals[index] = (normals[index] - rise * normals[index].y).normalized()
        data[Mesh.ARRAY_VERTEX] = vertices
        data[Mesh.ARRAY_NORMAL] = normals
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
        mesh.surface_set_material(0, material())
        _track_cache[key] = mesh
    return _track_cache[key]


## Metal dourado e travessas de cobre no mesmo traçado, inclusive se a
## geometria original for uma rampa. A cor identifica o tipo, não o saldo.
static func powered_skin(source: ArrayMesh) -> ArrayMesh:
    if _powered_cache.has(source):
        return _powered_cache[source]
    var mesh := ArrayMesh.new()
    var colors := {
        TRACK_BED: Color("#74433c"), TRACK_GRAIN: Color("#a65a43"),
        RAIL_TOP: Color("#eaba65"), RAIL_SIDES: Color("#9a693f"), RAIL_SHADOW: Color("#68492e"),
        BRONZE: Color("#d58854"),
    }
    for i in source.get_surface_count():
        var arrays: Array = source.surface_get_arrays(i)
        var vertices: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
        for j in vertices.size():
            for key: Color in colors:
                if vertices[j].is_equal_approx(key) or (
                        absf(vertices[j].r - key.r) < .005 and absf(vertices[j].g - key.g) < .005
                        and absf(vertices[j].b - key.b) < .005):
                    vertices[j] = colors[key]
                    break
        arrays[Mesh.ARRAY_COLOR] = vertices
        mesh.add_surface_from_arrays(source.surface_get_primitive_type(i), arrays)
        mesh.surface_set_material(i, source.surface_get_material(i))
    _powered_cache[source] = mesh
    return mesh


## Adiciona a uma malha de chunk; chamar num SurfaceTool já em begin(TRIANGLES).
## Publicado para permitir um MeshInstance3D por chunk, sem um nó por trilho.
static func append_track(st: SurfaceTool, mask: int, offset: Vector3 = Vector3.ZERO) -> void:
    mask &= PORT_MASK
    if mask == 0:
        mask = NORTH | SOUTH
    var ports: Array[int] = []
    for port: int in PORTS:
        if mask & port:
            ports.append(port)
    if ports.size() == 1:
        _route(st, ports[0], 0, offset)
    elif ports.size() == 2:
        _route(st, ports[0], ports[1], offset)
    else:
        # A chapa cobre a área de chaveamento. Nos vizinhos permanecem as
        # mesma bitola e altura. Toda conexão horizontal chega ao centro.
        for port: int in ports:
            _route(st, port, 0, offset, false)
        _box(st, offset + Vector3(0.5, 0.032, 0.5), Vector3(0.58, 0.060, 0.58), TRACK_BED)
        _box(st, offset + Vector3(0.5, 0.081, 0.5), Vector3(0.36, 0.042, 0.36), RAIL_SHADOW)
        for dx: float in [-0.22, 0.22]:
            for dz: float in [-0.22, 0.22]:
                _box(st, offset + Vector3(0.5 + dx, 0.076, 0.5 + dz), Vector3(0.058, 0.026, 0.058), BRONZE)


static func _route(st: SurfaceTool, inlet: int, outlet: int, offset: Vector3, full := true) -> void:
    var curved := outlet != 0 and direction(inlet) != -direction(outlet)
    var steps := 5 if curved else 1
    var finish := 1.0 if full else 0.46
    for side: float in [-1.0, 1.0]:
        for i in steps:
            var ta := finish * float(i) / float(steps)
            var tb := finish * float(i + 1) / float(steps)
            var a := offset + route_point(inlet, outlet, ta)
            var b := offset + route_point(inlet, outlet, tb)
            var ca := route_tangent(inlet, outlet, ta).cross(Vector3.UP) * side
            var cb := route_tangent(inlet, outlet, tb).cross(Vector3.UP) * side
            var al := a + ca * (GAUGE_HALF - RAIL_HALF)
            var ar := a + ca * (GAUGE_HALF + RAIL_HALF)
            var bl := b + cb * (GAUGE_HALF - RAIL_HALF)
            var br := b + cb * (GAUGE_HALF + RAIL_HALF)
            var ceiling := Vector3.UP * TRACK_HEIGHT
            var base := Vector3.UP * 0.047
            _quad(st, al + ceiling, ar + ceiling, br + ceiling, bl + ceiling, Vector3.UP, RAIL_TOP)
            _quad(st, ar + base, br + base, br + ceiling, ar + ceiling, (ca + cb)*0.5, RAIL_SIDES)
            _quad(st, al + base, bl + base, bl + ceiling, al + ceiling, -(ca + cb)*0.5, RAIL_SHADOW)
            if outlet == 0 and full and i == steps - 1:
                _quad(st, bl + base, br + base, br + ceiling, bl + ceiling,
                    route_tangent(inlet, outlet, tb), RAIL_SIDES)
    var sleeper_samples := [0.13, 0.47, 0.84] if outlet != 0 else ([0.21, 0.76] if full else [0.18])
    for t: float in sleeper_samples:
        var p := offset + route_point(inlet, outlet, t)
        var fwd := route_tangent(inlet, outlet, t)
        var u := Vector3.UP.cross(fwd)
        var yaw := atan2(fwd.x, fwd.z)
        _box(st, p + Vector3.UP * 0.03, Vector3(0.63, 0.055, 0.115), TRACK_BED, Basis(Vector3.UP, yaw))
        _box(st, p + Vector3.UP * 0.057 - fwd * 0.033, Vector3(0.58, 0.008, 0.022), TRACK_GRAIN,
            Basis(Vector3.UP, yaw))
        for side: float in [-1.0, 1.0]:
            _box(st, p + u * side * 0.252 + Vector3.UP * 0.062,
                Vector3(0.047, 0.026, 0.038), BRONZE, Basis(Vector3.UP, yaw))


static func cart_mesh() -> ArrayMesh:
    if _cart != null:
        return _cart
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_material(material())
    # Banheira rebitada, fundo funcional visível por cima, estrutura de eixo
    # separada do casco, batentes curtos. Nenhum material/mesh por peça.
    var outer_bottom := _ring(0.290, 0.397, 0.238)
    var outer_top := _ring(0.409, 0.484, 0.617)
    var inner_top := _ring(0.355, 0.426, 0.617)
    var inner_bottom := _ring(0.245, 0.341, 0.330)
    for i in 4:
        var j := (i + 1) % 4
        var outward: Vector3 = (outer_top[i] + outer_top[j]) * 0.5 - Vector3.UP * 0.617
        _quad(st, outer_bottom[i], outer_bottom[j], outer_top[j], outer_top[i], outward, CART_PANEL)
        _quad(st, outer_top[i], outer_top[j], inner_top[j], inner_top[i], Vector3.UP, CART_RIM)
        _quad(st, inner_top[i], inner_top[j], inner_bottom[j], inner_bottom[i], -outward, CART_WOOD_DARK)
    _quad(st, outer_bottom[0], outer_bottom[1], outer_bottom[2], outer_bottom[3], Vector3.DOWN, DARK_IRON)
    for i in 4:
        _box(st, Vector3((float(i) - 1.5)*0.119, 0.329, 0), Vector3(0.115, 0.035, 0.68),
            CART_WOOD.lightened(float(i % 2) * 0.11))
    for side: float in [-1.0, 1.0]:
        _box(st, Vector3(side * 0.381, 0.612, 0), Vector3(0.059, 0.049, 0.968), DARK_IRON)
        _box(st, Vector3(0, 0.612, side * 0.461), Vector3(0.752, 0.049, 0.055), DARK_IRON)
        _box(st, Vector3(side * 0.313, 0.232, 0), Vector3(0.082, 0.104, 0.80), DARK_IRON)
        _box(st, Vector3(0, 0.214, side * 0.432), Vector3(0.23, 0.105, 0.175), CART_IRON)
        _box(st, Vector3(0, 0.215, side * 0.532), Vector3(0.152, 0.065, 0.063), DARK_IRON)
        for z: float in [-0.299, 0.299]:
            _box(st, Vector3(side * 0.366, 0.457, z), Vector3(0.043, 0.251, 0.072),
                CART_IRON, Basis(Vector3.BACK, -side * 0.296))
            for y: float in [0.378, 0.530]:
                _box(st, Vector3(side * (0.316 + (y-0.26)*0.34), y, z),
                    Vector3(0.035, 0.032, 0.039), BRONZE)
    for z: float in [-0.286, 0.286]:
        _box(st, Vector3(0, 0.14, z), Vector3(0.50, 0.069, 0.068), CART_IRON)
        for side: float in [-1.0, 1.0]:
            var axle := Vector3(side * GAUGE_HALF, 0.144, z)
            _wheel(st, axle)
    st.index()
    _cart = st.commit()
    return _cart


static func _wheel(st: SurfaceTool, center: Vector3) -> void:
    for i in 8:
        var ai := TAU * float(i) / 8.0
        var bi := TAU * float(i + 1) / 8.0
        var ra := Vector3(0, cos(ai), sin(ai))
        var rb := Vector3(0, cos(bi), sin(bi))
        var a := center + ra * 0.144
        var b := center + rb * 0.144
        var left := Vector3.LEFT * 0.049
        var right := Vector3.RIGHT * 0.049
        _quad(st, a+left, a+right, b+right, b+left, (ra+rb).normalized(), DARK_IRON)
        for side: float in [-1.0, 1.0]:
            var face := Vector3.RIGHT * side
            var s := center + face*0.050
            _quad(st, s+ra*0.144, s+rb*0.144, s+rb*0.105, s+ra*0.105, face, CART_IRON)
            _tri(st, s, s+ra*0.105, s+rb*0.105, face, DARK_IRON)
    _box(st, center, Vector3(0.128, 0.083, 0.082), CART_RIM)
    _box(st, center, Vector3(0.135, 0.038, 0.038), BRONZE)


static func _ring(half_x: float, half_z: float, y: float) -> PackedVector3Array:
    return PackedVector3Array([Vector3(-half_x,y,-half_z), Vector3(half_x,y,-half_z),
        Vector3(half_x,y,half_z), Vector3(-half_x,y,half_z)])


static func _box(st: SurfaceTool, center: Vector3, size: Vector3, tint: Color, basis: Basis = Basis.IDENTITY) -> void:
    var h := size * 0.5
    var p0 := center + basis * Vector3(-h.x,-h.y,-h.z)
    var p1 := center + basis * Vector3(h.x,-h.y,-h.z)
    var p2 := center + basis * Vector3(h.x,-h.y,h.z)
    var p3 := center + basis * Vector3(-h.x,-h.y,h.z)
    var up := basis.y * size.y
    _quad(st,p0,p1,p2,p3,-basis.y,tint.darkened(0.20))
    _quad(st,p0+up,p1+up,p2+up,p3+up,basis.y,tint)
    _quad(st,p0,p1,p1+up,p0+up,-basis.z,tint.darkened(0.08))
    _quad(st,p1,p2,p2+up,p1+up,basis.x,tint.darkened(0.13))
    _quad(st,p2,p3,p3+up,p2+up,basis.z,tint.darkened(0.08))
    _quad(st,p3,p0,p0+up,p3+up,-basis.x,tint.darkened(0.13))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, tint: Color) -> void:
    _tri(st,a,b,c,outward,tint)
    _tri(st,a,c,d,outward,tint)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, tint: Color) -> void:
    var n := (c-a).cross(b-a).normalized()
    if n.is_zero_approx():
        return
    if n.dot(outward) < 0.0:
        n = -n
        _vertex(st, a, n, tint)
        _vertex(st, c, n, tint)
        _vertex(st, b, n, tint)
    else:
        _vertex(st, a, n, tint)
        _vertex(st, b, n, tint)
        _vertex(st, c, n, tint)


static func _vertex(st: SurfaceTool, position: Vector3, n: Vector3, tint: Color) -> void:
    st.set_normal(n)
    st.set_color(tint)
    st.add_vertex(position)
