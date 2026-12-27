extends MeshInstance3D
## Seda em doze gomos, anel de bronze, cordas e uma pequena gôndola.
## Uma malha compartilhada, sem corpo físico extra ou luz presa ao jogador.

static var _shared: ArrayMesh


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


static func _point(i: float, level: Vector2) -> Vector3:
    return Vector3(cos(i*TAU/12.)*level.x,level.y,sin(i*TAU/12.)*level.x)


static func _quad(st: SurfaceTool, color: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
    st.set_color(color)
    for v: Vector3 in [a,b,c,c,d,a]:
        st.add_vertex(v)
