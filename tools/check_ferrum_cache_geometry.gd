extends "res://tools/check_ferrum_camera_cue.gd"
## Exercita as três ordens reais de Ferrúm sem esperar golpes nem lutar.
## As câmeras verificam projeção e separação geométrica; não leem framebuffer.

const ORDER_FEET := [EYE_CELL, Vector3i(-191, 9, 577), Vector3i(-196, 9, 575)]
const EXPECTED_PADS := [
    Vector3(-191.5, 9.0, 572.5), Vector3(-190.5, 9.0, 575.5), Vector3(-193.5, 9.0, 575.5),
]
const LAYERS := {"base": 0.031, "border": 0.035, "digit": 0.054, "radial": 0.044}


# A fixture base instala a arena natural e lê seu primeiro anúncio. Em
# vez de executar a sequência de golpes, só solicitamos anúncios e clear.
func _signal_sequence() -> void:
    var expected := PackedVector3Array(EXPECTED_PADS)
    check(_ordered == expected, "primeira ordem natural corresponde aos três centros de referência")
    var first := {0: _snapshot()}
    var all_shapes := {}
    var projections := _safe_projection()
    print("FERRUM CACHE safe samples 1P/3P-trás/3P-frente: ",
        projections.map(func(samples: Dictionary) -> int: return samples.size()))
    check(projections.size() == 3, "faixa segura projetada nos três modos, entre os avisos e a rocha")
    _inspect_order(0, expected, all_shapes)
    for order in [1, 2, 0, 1, 2]:
        _actor.call("_clear_pattern")
        check(not _warning.visible, "limpar anúncio antes de escolher a ordem %d" % (order + 1))
        var feet: Vector3i = ORDER_FEET[order]
        _player.global_position = _feet(feet)
        var rotated := PackedVector3Array()
        for offset in 3:
            rotated.append(expected[(order + offset) % 3])
        if not check(stands(feet, _world.chunks) and _actor.call("_warn")
                and _warning == _encounter.get("warning") and _warning.visible and _ordered == rotated
                and _warning.mesh != null and _warning.mesh.get_surface_count() == 1,
                "posição seca %s escolhe ordem real %d via telegraph" % [feet, order + 1]):
            return
        _read_mesh()
        var live := _snapshot()
        if first.has(order):
            var original: Dictionary = first[order]
            check(live.mesh == original.mesh and live.bytes == original.bytes
                and live.transform == original.transform and live.material == original.material,
                "cache ordem %d devolve o mesmo ArrayMesh, todos os arrays e pose" % (order + 1))
        else:
            var distinct := true
            for exists: Dictionary in first.values():
                distinct = distinct and live.mesh != exists.mesh and live.bytes != exists.bytes
            check(distinct, "primeira montagem ordem %d cria malha e payload distintos" % (order + 1))
            first[order] = live
        _inspect_order(order, rotated, all_shapes)
        var lane := _safe_projection()
        check(_same_projection(lane, projections),
            "ordem %d preserva amostras, oclusão e folga projetada na mesma faixa" % (order + 1))
    check(first.size() == 3 and all_shapes.size() == 3, "três ordens e três centros independentes verificados")
    _actor.call("_clear_pattern")


func _snapshot() -> Dictionary:
    var geometry: ArrayMesh = _warning.mesh
    return {"mesh": geometry, "bytes": var_to_bytes(geometry.surface_get_arrays(0)),
        "transform": _warning.global_transform, "material": _warning.material_override}


func _inspect_order(order: int, rotated: PackedVector3Array, all_shapes: Dictionary) -> void:
    _glyphs()
    var placement := true
    var teeth := true
    for i in _parts.size():
        var actual := _ordered[i]
        var shape := _world_shape(i)
        if not all_shapes.has(actual):
            all_shapes[actual] = shape
        placement = placement and actual == rotated[i] and not shape.is_empty() and shape == all_shapes[actual]
        var radial: PackedVector3Array = _parts[i].radial
        teeth = teeth and radial.size() == 24
        for tooth in 8:
            var angle := float(tooth) * TAU / 8.0
            var d := Vector2(cos(angle), sin(angle))
            var cross := Vector2(-d.y, d.x)
            teeth = teeth and _painted(radial, actual, d * _radius * 0.74)
            teeth = teeth and not _painted(radial, actual, (d * 0.74 + cross * 0.13) * _radius)
    check(placement and teeth and _uv2_matches_centers(),
        "ordem %d mantém círculo, friso e oito dentes no mesmo XZ; UV2 segue o centro correto" % (order + 1))


# A lista ordenada de vértices em posição mundial permite detectar
# translação mesmo se centro e raio nominal parecerem estar certos.
func _world_shape(group: int) -> PackedVector3Array:
    var shape := PackedVector3Array()
    for key in ["base", "border", "radial"]:
        shape.append_array(_parts[group][key])
    return shape


func _uv2_matches_centers() -> bool:
    var data: Array = _warning.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
    var uv2: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
    if vertices.is_empty() or uv.size() != vertices.size() or uv2.size() != vertices.size():
        return false
    for i in vertices.size():
        var ordinal := roundi(uv[i].x)
        var layer := roundi(uv[i].y)
        if not ordinal in [0, 1, 2] or not layer in [0, 1, 2, 3]:
            return false
        var off := _warning.global_transform * vertices[i] - _ordered[ordinal]
        if not Vector2(off.x, off.z).is_equal_approx(uv2[i] * _radius):
            # Coordenadas de mesh no Godot são Vector3 de precisão simples.
            if Vector2(off.x, off.z).distance_to(uv2[i] * _radius) > 0.00004:
                return false
        if Vector2(off.x, off.z).length() > _radius + 0.00004:
            return false
    return true


func _same_projection(live: Array[Dictionary], reference: Array[Dictionary]) -> bool:
    if live.size() != 3 or reference.size() != 3:
        return false
    for mode in 3:
        if live[mode].size() != reference[mode].size():
            return false
        for witness: int in reference[mode]:
            var screen: Vector2 = reference[mode][witness]
            if not live[mode].has(witness) or screen.distance_to(live[mode][witness]) > 0.025:
                return false
    return true


func _safe_projection() -> Array[Dictionary]:
    # Miramos o mesmo ponto nas três rotações, independente da primeira
    # placa. Testamos a faixa do lado oeste com a largura do corpo (.6 m).
    var projections: Array[Dictionary] = []
    var aim := Vector3(-192.5, 9.25, 574.5)
    for mode in 3:
        var camera := _aim(EYE_CELL, aim, mode)
        var pixels := {}
        for z in range(1, 13):
            for ix in 3:
                var safe := Vector3(-195.5 + float(ix - 1) * 0.30, 9.031, 571.5 + float(z) * 0.5)
                if not _visible(camera, safe):
                    continue
                var pixel := camera.unproject_position(safe)
                var ray_origin := camera.project_ray_origin(pixel)
                var ray_dir := camera.project_ray_normal(pixel)
                for layer: String in LAYERS:
                    var on_layer: Variant = Plane(Vector3.UP, 9.0 + float(LAYERS[layer])).intersects_ray(
                        ray_origin, ray_dir)
                    if not on_layer is Vector3:
                        return []
                    for i in _parts.size():
                        var delta := (on_layer as Vector3) - _ordered[i]
                        if _painted(_parts[i][layer], _ordered[i], Vector2(delta.x, delta.z)):
                            return []
                pixels[z * 3 + ix] = pixel
        if pixels.size() < 8:
            return [] # Afastado da câmera ou vazio não comprova nada.
        projections.append(pixels)
    return projections
