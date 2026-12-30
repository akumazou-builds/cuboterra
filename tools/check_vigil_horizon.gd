extends SceneTree
## Compara o recorte por fileira com o teste original de seis planos por página.



func _initialize() -> void:
    run.call_deferred()


func run() -> void:
    var horizon = load("res://scripts/voxel/distant_surface.gd")
    var camera := Camera3D.new()
    root.add_child(camera)
    var comparisons := 0
    for i in 96:
        var radius: int = horizon.radius_for(float([32,64,128,256][i%4])*16.)
        var origin := Vector2i(i%9-5,3-i%13)
        camera.far = radius*256.+450.
        camera.fov = [50.,74.,110.][i%3]
        camera.position = Vector3(origin.x*256+(i*83)%256,8+i%105,origin.y*256+(i*41)%256)
        camera.rotation = Vector3(0. if i<8 else .92*sin(i*.517),i*PI/8.,.007*sin(i))
        camera.force_update_transform()
        var planes := camera.get_frustum()
        for p in planes.size():
            planes[p].d += planes[p].normal.abs().dot(Vector3(142.,76.,142.))
        for z in range(-radius,radius+1):
            var span: Vector2i = horizon._visible_span(planes,origin,z,radius)
            for x in range(-radius,radius+1):
                var at := Vector3((origin.x+x)*256+128,58,(origin.y+z)*256+128)
                var visible := x*x+z*z<=radius*radius
                for plane in planes:
                    if plane.is_point_over(at):
                        visible = false
                        break
                if visible!=(x>=span.x and x<=span.y):
                    printerr("FAIL recorte ",i," ",x," ",z," ",span)
                    quit(1)
                    return
                comparisons += 1
    print("PASS horizonte ",comparisons," comparações em 96 poses")
    quit()
