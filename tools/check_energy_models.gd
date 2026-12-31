extends SceneTree
## Verifica as malhas e a animação, sem carregar ou criar saves.
const Visual = preload("res://scripts/systems/energy_models.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
func _initialize() -> void:
    _run.call_deferred()

func _run() -> void:
    var world := Visual.new()
    root.add_child(world)
    var settings: Node = root.get_node("Settings")
    var old_waves: bool = settings.animate_water
    var old_sails: bool = settings.mill_sails
    var old_quality: int = settings.shader_quality
    settings.animate_water = true
    settings.mill_sails = true
    settings.shader_quality = 1
    settings.changed.emit()
    var pos := Vector3i.ZERO
    for face in 4:
        for n in 4:
            world.update(pos, Grid.GENERATOR, 0, 0, 3, -1, n, face)
            var view: Dictionary = world.views[pos]
            var mesh: MultiMeshInstance3D = view.rotor
            assert(mesh.multimesh.instance_count == Visual.art.windHub.size() + n * Visual.art.windBlades[0].size())
            assert(world.moving.has(pos) == (n == 3))
            var expected :=  Vector3.BACK.rotated(Vector3.UP, face * PI/2.0)
            assert(mesh.position.is_equal_approx(expected))
            assert(mesh.basis.x.is_equal_approx(expected))
            world._process(.5)
            world.update(pos, Grid.GENERATOR, 0, 0, 0, -1, n, face)
            assert(not world.moving.has(pos))
        world.update(pos,Grid.HYDRO,0,0,1,-1,-1,face)
        assert(world.moving.has(pos))
        var rotor: MultiMeshInstance3D = world.views[pos].rotor
        assert(rotor.multimesh.instance_count == Visual.art.hydroWheel.size())
        var start := rotor.basis
        world._process(.5)
        assert(not start.is_equal_approx(rotor.basis))
        world.update(pos,Grid.HYDRO,0,0,0,-1,-1,face)
        assert(not world.moving.has(pos))
        world.remove(pos)
    # Flow affects both signed rotation and a bounded decorative water stream.
    var contact := Vector3i(-1,-1,1)
    var wet := [[Vector3i(-2,-1,1),.9],[contact,.8],[Vector3i(0,-1,1),.7],[Vector3i(1,-1,1),.6],[Vector3i(2,-1,1),.5]]
    world.update(pos,Grid.HYDRO,0,0,1,-1,-1,0,contact,Vector3.RIGHT,wet)
    assert(world.water_moving.has(pos))
    assert(float(world.moving[pos][2]) > 0.0)
    var fx: MultiMeshInstance3D = world.views[pos].water_fx
    assert(fx.visible and fx.multimesh.instance_count == Visual.FX_COUNT)
    var run: Array = world.water_moving[pos].run
    var start_pos := Visual.undershot_sample(run,Vector3.RIGHT,.01)
    var middle := Visual.undershot_sample(run,Vector3.RIGHT,.5)
    var end_pos := Visual.undershot_sample(run,Vector3.RIGHT,.99)
    assert(start_pos.x < -2.0 and absf(middle.x) < .05 and end_pos.x > 2.0)
    assert(start_pos.y < -.50 and middle.y < -.65 and end_pos.y < -.90)
    # A real departing paddle briefly retains water well above the former
    # .22-block limit; nothing is painted at/above the axle or upstream.
    for direction: Vector3 in [Vector3.RIGHT,Vector3.LEFT]:
        var radial := (direction+Vector3.DOWN).normalized()
        assert(Visual.departure_wetness(radial,direction,-.5,-.96,0.0,.12)>0.0)
        assert(Visual.departure_wetness(radial,direction,-.4,-1.0,0.0,.12)==0.0)
        assert(Visual.departure_wetness(radial,direction,-.10,-.5,0.0,.12)==0.0)
        assert(Visual.departure_wetness(-radial,direction,-.5,-.96,0.0,.12)==0.0)
        assert(Visual.departure_wetness(radial,direction,-.5,-.96,0.0,.6)==0.0)
        assert(Visual.departure_wetness(radial,direction,-.5,-.96,0.0,.12,false)==0.0)
    var first_phase: float = world.water_moving[pos].phase
    world._process(.2)
    assert(world.water_moving[pos].phase > first_phase)
    # The dummy renderer may not retain GPU instance transforms; the phase
    # is independent and must still move only while enabled.
    settings.animate_water = false
    settings.changed.emit()
    assert(not fx.visible and world.moving.has(pos))
    var frozen: float = world.water_moving[pos].phase
    var moving_before: Basis = world.views[pos].rotor.basis
    world._process(.2)
    assert(world.water_moving[pos].phase == frozen)
    assert(not moving_before.is_equal_approx(world.views[pos].rotor.basis))
    settings.animate_water = true
    settings.mill_sails = false
    settings.changed.emit()
    assert(fx.visible)
    moving_before = world.views[pos].rotor.basis
    world._process(.2)
    assert(world.water_moving[pos].phase > frozen)
    assert(moving_before.is_equal_approx(world.views[pos].rotor.basis))
    settings.shader_quality = 0
    settings.changed.emit()
    assert(not fx.visible and world.moving.has(pos))
    settings.shader_quality = 1
    settings.changed.emit()
    assert(fx.visible)
    world.update(pos,Grid.HYDRO,0,0,1,-1,-1,0,Vector3i(1,-1,1),Vector3.LEFT,wet)
    assert(float(world.moving[pos][2]) < 0.0)
    run = world.water_moving[pos].run
    assert(Visual.undershot_sample(run,Vector3.LEFT,.01).x > 2.0 and Visual.undershot_sample(run,Vector3.LEFT,.99).x < -2.0)
    world.update(pos,Grid.HYDRO,0,0,1,-1,-1,0,Vector3i(1,-1,1),Vector3.DOWN,wet)
    assert(not fx.visible and not world.water_moving.has(pos))
    world.update(pos,Grid.HYDRO,0,0,0,-1,-1,0)
    assert(not fx.visible and not world.water_moving.has(pos) and not world.moving.has(pos))
    world.remove(pos)
    settings.animate_water = old_waves
    settings.mill_sails = old_sails
    settings.shader_quality = old_quality
    settings.changed.emit()
    assert(world._machine_mesh_cache.size() == 7)
    for blade: Array in Visual.art.windBlades:
        assert(_swept_radius(blade) <= 3.5)
    assert(_swept_radius(Visual.art.hydroWheel) <= 1.5)
    print("ENERGY_MODELS_OK 16 blade/face variants, 4 hydro faces, moving gating, 7 cache entries, signed flow, undershot flow below hub, signed reverse flow and continuous wet-run samples, short departing wet strips, independent water/mechanical toggles")
    quit(0)

func _swept_radius(parts: Array) -> float:
    var radius := 0.0
    for b: Array in parts:
        for sy in [-1.0, 1.0]:
            for sz in [-1.0, 1.0]:
                var corner := Vector2(float(b[4]) * sy * 0.5, float(b[5]) * sz * 0.5).rotated(float(b[6]))
                radius = maxf(radius, (Vector2(float(b[1]), float(b[2])) + corner).length())
    return radius
