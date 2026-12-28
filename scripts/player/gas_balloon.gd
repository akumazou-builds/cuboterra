extends MeshInstance3D
## Seda em doze gomos, anel de bronze, cordas e uma pequena gôndola.
## Uma malha compartilhada, sem corpo físico extra ou luz presa ao jogador.

static var _shared: ArrayMesh
static var BURNER: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/living/burner.json"))
var _burning := Node3D.new()
var _reserve := Node3D.new()


func show_fuel(seconds: float) -> void:
    _burning.visible = seconds > 0.
    _reserve.visible = seconds > 30.


func _ready() -> void:
    if not _shared:
        var st := SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        var profile := [Vector2(.20,2.65),Vector2(.77,3.05),Vector2(1.15,3.68),
            Vector2(1.15,4.35),Vector2(.84,4.94),Vector2(.40,5.2),Vector2(0.,5.2)]
        for ring in profile.size()-1:
            for i in 12:
                var base := Color("#f7bf55") if i%3==0 else Color("#ba3a29")
                if ring == 0:
                    base = Color("#8e3027")
                var color := base.darkened(.065*(i%2)+.06*(5-ring))
                _quad(st,color,_point(i,profile[ring]),_point(i+1,profile[ring]),
                    _point(i+1,profile[ring+1]),_point(i,profile[ring+1]))
        for i in 4:
            var a := _point(i*3+1.5,Vector2(.69,.65))
            var b := _point(i*3+4.5,Vector2(.69,.65))
            var c := _point(i*3+1.5,Vector2(.56,3.))
            var e := Vector3(.018,0,.014)
            _quad(st,Color("#bc8541"),a-e,a+e,c+e,c-e)
            _quad(st,Color("#855031"),a,b,b-Vector3.UP*.49,a-Vector3.UP*.49)
            _quad(st,Color("#d59343"),a,b,b+Vector3.UP*.08,a+Vector3.UP*.08)
        var mat := StandardMaterial3D.new()
        mat.vertex_color_use_as_albedo = true
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        st.set_material(mat)
        st.generate_normals()
        _shared = st.commit()
    mesh = _shared
    var stove := Node3D.new()
    add_child(stove)
    stove.position = Vector3(.27,0,-.49)
    stove.add_child(_burning)
    stove.add_child(_reserve)
    var assembly := preload("res://scripts/systems/fauna_appearance.gd").new()
    for part: Array in BURNER:
        var parent: Node3D = [stove,_burning,_reserve][int(part[7])]
        assembly.add(parent,Vector3(part[3],part[4],part[5]),Vector3(part[0],part[1],part[2]),Color.from_string(part[6],Color.WHITE),-1)
    assembly.assemble(null)
    show_fuel(0.)


static func _point(i: float, level: Vector2) -> Vector3:
    return Vector3(cos(i*TAU/12.)*level.x,level.y,sin(i*TAU/12.)*level.x)


static func _quad(st: SurfaceTool, color: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
    st.set_color(color)
    for v: Vector3 in [a,b,c,c,d,a]:
        st.add_vertex(v)
