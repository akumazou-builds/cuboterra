extends RefCounted
## Cilindros verticais de jogadores, moradores e hostis em setores locais de 2x2.
var buckets := {}
var locations := {}


func remove(body) -> void:
    if locations.has(body):
        var key: Vector2i = locations[body]
        buckets[key].erase(body)
        if buckets[key].is_empty():
            buckets.erase(key)
        locations.erase(body)


func track(body) -> void:
    var key := Vector2i(floori(body.pos.x)>>1,floori(body.pos.z)>>1)
    if locations.get(body)==key:
        return
    remove(body)
    locations[body] = key
    buckets.get_or_add(key,{})[body] = true


func contact(body, p: Vector3):
    for x in range(floori(p.x-.65)>>1,(floori(p.x+.65)>>1)+1):
        for z in range(floori(p.z-.65)>>1,(floori(p.z+.65)>>1)+1):
            for other in buckets.get(Vector2i(x,z),{}):
                if other==body or p.y>=other.pos.y+other.height or p.y+body.height<=other.pos.y:
                    continue
                var dx: float = p.x-other.pos.x
                var dz: float = p.z-other.pos.z
                var radius: float = body.half_w+other.half_w
                if dx*dx+dz*dz < radius*radius:
                    return other
    return null


func place(world, body) -> void:
    if contact(body,body.pos)!=null:
        for r in [1,2,3]:
            for dir in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD,Vector3(1,0,1),Vector3(-1,0,1)]:
                var p: Vector3 = body.pos+dir*r
                if world.is_solid(floori(p.x),floori(p.y)-1,floori(p.z)) and not body.overlaps(world,p) and contact(body,p)==null:
                    body.pos = p
                    track(body)
                    return
    track(body)


func resolve(world, body, old: Vector3, steer: bool) -> void:
    if old==body.pos:
        return
    var other = contact(body,body.pos)
    if other!=null:
        var delta: Vector3 = body.pos-old
        var gap: Vector3 = body.pos-other.pos
        gap.y = 0
        var dist: float = body.half_w+other.half_w+.001
        if old.y>=other.pos.y+other.height and delta.y<0:
            body.pos.y = other.pos.y+other.height+.001
            body.on_floor = true
            body.blocked_y = true
        elif old.y+body.height<=other.pos.y and delta.y>0:
            body.pos.y = other.pos.y-body.height-.001
            body.blocked_y = true
        else:
            var normal := gap.normalized() if gap.length_squared()>.000001 else Vector3.RIGHT
            var candidate: Vector3 = body.pos+normal*(dist-gap.length())
            if steer and delta.dot(normal)<-.001:
                var tangent := Vector3(normal.z,0,-normal.x)
                candidate += tangent * minf(.04,absf(delta.dot(normal))*1.6)
                if body.overlaps(world,candidate):
                    candidate -= tangent * 2.0 * minf(.04,absf(delta.dot(normal))*1.6)
            if body.contact_step_allowed(old, candidate) and not body.overlaps(world,candidate) and contact(body,candidate)==null:
                body.pos = candidate
            else:
                body.pos = old
                body.blocked_x = absf(delta.x)>.0001
                body.blocked_z = absf(delta.z)>.0001
    track(body)
