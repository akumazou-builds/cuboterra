extends RefCounted
## Sondas estruturais para o percurso integrado. Consulta a cena sem criar
## lotes, avisos ou atores; não prova pixels renderizados nem qualidade visual.
const Roots = preload("res://scripts/entities/root_grotto_visual.gd")
const Rust = preload("res://scripts/entities/rust_gallery_visual.gd")
const MineBoss = preload("res://scripts/entities/brocaco.gd")
const MineVisual = preload("res://scripts/entities/brocaco_visual.gd")
const GrottoBoss = preload("res://scripts/entities/dona_brota.gd")
const GrottoVisual = preload("res://scripts/entities/dona_brota_visual.gd")
const SECTOR_SHIFT := 7


static func _region(at: Vector3) -> Vector2i:
    return Vector2i(floori(at.x) >> SECTOR_SHIFT, floori(at.z) >> SECTOR_SHIFT)


static func _resides(node: Node) -> bool:
    return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion()


static func _visible(node: Node3D) -> bool:
    return _resides(node) and node.is_visible_in_tree()


static func _kind_of(actor: Node) -> StringName:
    if not is_instance_valid(actor):
        return &""
    var script = actor.get_script()
    if script == MineBoss:
        return &"brocaco"
    if script == GrottoBoss:
        return &"dona_brota"
    return &"desconhecido"


static func _contact_or_light(root: Node) -> bool:
    return root is CollisionObject3D or root is Light3D         or not root.find_children("*", "CollisionObject3D", true, false).is_empty()         or not root.find_children("*", "Light3D", true, false).is_empty()


## A identidade do material confirma tema além do rótulo de depuração.
static func _decal_theme(view: MeshInstance3D) -> StringName:
    var mesh := view.mesh
    if mesh == null or mesh.get_surface_count() != 1:
        return &"desconhecido"
    var material := mesh.surface_get_material(0)
    if not material is BaseMaterial3D or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
        return &"desconhecido"
    var label := String(view.name)
    if label.begins_with("Raizes_") and material == Roots._material:
        return &"roots"
    if label.begins_with("Ferrugem_") and material == Rust._material:
        return &"rust"
    return &"desconhecido"


static func _capture_decor(grotto: Node3D, world: Node3D) -> Dictionary:
    var data := {"roots": 0, "rust": 0, "batches": []}
    var issues := PackedStringArray()
    if grotto == null:
        return {"state": data, "issues": issues}
    var registered := {}
    var views: Dictionary = grotto.views
    var sites: Dictionary = grotto.sites_by_chunk
    for key: Vector2i in views:
        var view: MeshInstance3D = views[key]
        if not _visible(view):
            issues.append("lote registrado, mas ausente: %s" % key)
            continue
        if registered.has(view.get_instance_id()) or view.get_parent() != grotto:
            issues.append("lote duplicado ou fora do agrupador: %s" % key)
        registered[view.get_instance_id()] = true
        var kind := _decal_theme(view)
        if kind == &"desconhecido":
            issues.append("lote sem malha/material temático único: %s" % key)
        else:
            data[kind] += 1
        if _contact_or_light(view):
            issues.append("decoração recebeu colisão ou luz: %s" % key)
        if not sites.has(key) or sites[key].is_empty() or not world.is_simulation_active(key.x << 4, key.y << 4):
            issues.append("lote fora do conjunto de âncoras ativas: %s" % key)
        if Vector2i(key.x >> 3, key.y >> 3) != grotto.region or kind != grotto.theme:
            issues.append("lote mantido após mudar de tema/região: %s" % key)
        if not view.position.is_equal_approx(Vector3(key.x << 4, 0, key.y << 4)):
            issues.append("lote desalinhado do chunk: %s" % key)
        data.batches.append({"key": key, "kind": kind, "instance": view.get_instance_id()})
    for key: Vector2i in sites:
        if not views.has(key):
            issues.append("âncoras ativas sem lote: %s" % key)
    for node: Node in grotto.get_children():
        if node is MeshInstance3D and not registered.has(node.get_instance_id()):
            # Um hide/queue_free no mesmo quadro não é um fantasma.
            if _resides(node) or node.is_visible_in_tree():
                issues.append("lote antigo não removido: %s" % String(node.name))
    return {"state": data, "issues": issues}


static func _capture_bosses(game: Node3D) -> Dictionary:
    var issues := PackedStringArray()
    var bosses := []
    var contact_slots: Dictionary = game.world.contacts.locations
    for owner: Node3D in [game.mine_encounter, game.dona_brota_encounter]:
        if not _resides(owner):
            continue
        for actor: Node in owner.get_children():
            var kind := _kind_of(actor)
            if kind not in [&"brocaco", &"dona_brota"]:
                continue
            var registered := contact_slots.has(actor.body)
            if not _resides(actor):
                if registered or actor.is_visible_in_tree():
                    issues.append("chefe removido ainda interage: %s" % kind)
                continue
            var awake := actor.is_physics_processing()
            var alive: bool = actor.hp > 0.0
            var visual: Node3D = actor._visual
            if not _visible(visual) or visual.get_script() != (MineVisual if kind == &"brocaco" else GrottoVisual):
                issues.append("modelo errado ou ausente: %s" % kind)
            if (kind == &"brocaco" and owner != game.mine_encounter) or (kind == &"dona_brota" and owner != game.dona_brota_encounter):
                issues.append("chefe no controlador errado: %s" % kind)
            if owner.boss != actor or registered != (awake and alive) or (awake and not alive):
                issues.append("chefe sem dono ou com contato residual: %s" % kind)
            bosses.append({"kind": kind, "alive": alive, "awake": awake, "visible": actor.is_visible_in_tree(),
                "region": _region(actor.global_position), "instance": actor.get_instance_id()})
    return {"bosses": bosses, "issues": issues}


static func _capture_brota_cues(controller: Node3D) -> Dictionary:
    var state := {"marker": false, "warning": false, "eruption": false, "residents": []}
    var issues := PackedStringArray()
    if not _resides(controller):
        return {"state": state, "issues": issues}
    var cue_nodes := {"marker": controller.marker, "warning": controller.warning, "eruption": controller.eruption}
    for tag: String in cue_nodes:
        var cue: Node3D = cue_nodes[tag]
        if not is_instance_valid(cue):
            continue
        if _visible(cue):
            state[tag] = true
        if _resides(cue):
            state.residents.append(tag)
            if cue.get_parent() != controller or _contact_or_light(cue):
                issues.append("aviso/pedestal criou contato, luz ou dono errado: %s" % tag)
    for node: Node in controller.get_children():
        if String(node.name) in ["AvisoDaErupcao", "RaizesDaErupcao"] and node not in cue_nodes.values():
            if _resides(node) or node.is_visible_in_tree():
                issues.append("sobrou aviso de combate: %s" % String(node.name))
    return {"state": state, "issues": issues}


static func capture(game: Node3D) -> Dictionary:
    if not _resides(game) or not is_instance_valid(game.world) or not is_instance_valid(game.player):
        return {}
    var location := _region(game.player.global_position)
    var decor := _capture_decor(game.root_grotto, game.world)
    var fight := _capture_bosses(game)
    var brota := _capture_brota_cues(game.dona_brota_encounter)
    var actor: Node3D = game.mobs.encounter_actor
    var notes: PackedStringArray = decor.issues
    notes.append_array(fight.issues)
    notes.append_array(brota.issues)
    return {"region": location, "decor": decor.state, "bosses": fight.bosses, "brota": brota.state,
        "player": game.player.global_position, "encounter_kind": _kind_of(actor),
        "encounter_instance": actor.get_instance_id() if is_instance_valid(actor) else 0, "issues": notes}


## want = {theme, boss, region?, warning?, eruption?, marker?, awake?}.
## Sem exigir tipo de terreno do servidor gráfico ou informações de câmera.
static func errors(snapshot: Dictionary, want: Dictionary) -> PackedStringArray:
    if snapshot.is_empty():
        return PackedStringArray(["não há cena de jogo para inspecionar"])
    var problems: PackedStringArray = snapshot.issues.duplicate()
    var theme: StringName = want.get("theme", &"")
    var boss: StringName = want.get("boss", &"")
    var region: Vector2i = want.get("region", snapshot.region)
    if region != snapshot.region:
        problems.append("jogador em %s, esperado %s" % [snapshot.region, region])
    for kind: StringName in [&"roots", &"rust"]:
        var shown: bool = snapshot.decor[kind] > 0
        if shown != (theme == kind):
            problems.append("lotes %s = %d, tema esperado %s" % [kind, snapshot.decor[kind], theme])
    var living := []
    for seen: Dictionary in snapshot.bosses:
        if seen.region != region or (seen.kind == &"dona_brota" and theme != &"roots")                 or (seen.kind == &"brocaco" and theme != &""):
            problems.append("chefe antigo ou fora do tema: %s / %s" % [seen.kind, seen.region])
        if seen.alive:
            living.append(seen)
    if living.size() != int(not boss.is_empty()) or (not living.is_empty() and (living[0].kind != boss or not living[0].visible)):
        problems.append("chefes vivos %s, esperado %s" % [living, boss])
    if snapshot.encounter_kind != boss or (not living.is_empty() and snapshot.encounter_instance != living[0].instance):
        problems.append("alvo de combate registrado incorretamente: %s" % snapshot.encounter_kind)
    if not living.is_empty() and want.has("awake") and living[0].awake != want.awake:
        problems.append("estado de simulação do chefe mudou inesperadamente")
    if theme != &"roots" and not snapshot.brota.residents.is_empty():
        problems.append("avisos/pedestal da Dona Brota ficaram fora da Gruta: %s" % str(snapshot.brota.residents))
    for tag: String in ["warning", "eruption", "marker"]:
        if (tag != "marker" or want.has(tag)) and bool(snapshot.brota[tag]) != bool(want.get(tag, false)):
            problems.append("efeito %s = %s, esperado %s" % [tag, snapshot.brota[tag], want.get(tag, false)])
    return problems
