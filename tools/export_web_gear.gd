extends SceneTree
## Gera o catálogo visual Web com as malhas, atlas e poses do jogo. Executar
## em perfil descartável, passando os IDs de web/src/inventory.js depois de --.
class DisplayWorld extends Node3D:
    var mat_skin := StandardMaterial3D.new()
    var mat_opaque := StandardMaterial3D.new()


var data := {"meshes":[],"nodes":[],"items":{},"textures":[]}
var known := {}
var labels := {}
var slots := {}
var omit := {}
var cells := {}


func _initialize() -> void:
    run.call_deferred()


func transform(t: Transform3D) -> Array:
    var values := []
    for v: Vector3 in [t.basis.x,t.basis.y,t.basis.z,t.origin]:
        for i in 3:
            values.append(roundi(v[i]*10000))
    return values


func encode(m: Mesh, compact := false) -> int:
    if m==null:
        return -1
    if known.has(m):
        return known[m]
    assert(m.get_surface_count()==1)
    var a := m.surface_get_arrays(0)
    var bytes := PackedByteArray()
    var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
    var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
    if idx.is_empty():
        for i in v.size():
            idx.append(i)
    assert(v.size()<65536)
    bytes.resize(v.size()*12+idx.size()*2)
    for i in v.size():
        var p := i*12
        for k in 3:
            bytes.encode_s16(p+k*2,roundi(v[i][k]*10000))
        var st := uv[i]
        if compact:
            # A página Web do terreno tem só 16 linhas. Aqui entram também
            # os materiais de forja e itens das demais páginas do atlas.
            var at := st*Vector2(16,32)
            var tile := Vector2i(at.floor())
            if not cells.has(tile):
                cells[tile] = Vector2i(cells.size()%16,cells.size()>>4)
            st = (Vector2(cells[tile])+at-Vector2(tile))/Vector2(16,8)
        bytes.encode_u16(p+6,roundi(st.x*65535))
        bytes.encode_u16(p+8,roundi(st.y*65535))
        bytes[p+10] = roundi(160*a[Mesh.ARRAY_COLOR][i].b) if a[Mesh.ARRAY_COLOR]!=null else 160
    for i in idx.size():
        bytes.encode_u16(v.size()*12+i*2,idx[i])
    known[m] = data.meshes.size()
    data.meshes.append([v.size(),Marshalls.raw_to_base64(bytes)])
    return known[m]


func branch(part: Node3D, parent: int) -> void:
    if part in omit or (not part.visible and not slots.has(part) and not labels.has(part)):
        return
    var code: int = slots.get(part,0)
    var index: int = data.nodes.size()
    data.nodes.append([parent,transform(part.transform),labels.get(part,""),
        encode(part.mesh) if part is MeshInstance3D else -1,code])
    for child: Node3D in part.get_children():
        branch(child,index)


func run() -> void:
    var args := OS.get_cmdline_user_args()
    if args.is_empty() or DisplayServer.get_name()!="headless":
        quit(2)
        return
    var player = load("res://scripts/player/player_controller.gd").new()
    var stack = load("res://scripts/player/item_stack.gd")
    var items = load("res://scripts/systems/item_database.gd")
    var tailor = load("res://scripts/player/tailor.gd")
    load("res://scripts/voxel/texture_atlas.gd").select_size(64)
    player.world = DisplayWorld.new()
    player.camera = Camera3D.new()
    player.inventory = load("res://scripts/player/inventory.gd").new()
    player._build_player_model()
    player.apply_skin(load("res://scripts/player/appearance.gd").defaults())
    player._avatar_head.position.y = player.EYE_STAND
    labels = {player._avatar:"body",player._avatar_head:"head",
        player._avatar_arms[0]:"armL",player._avatar_arms[1]:"armR",
        player._avatar_legs[0]:"legL",player._avatar_legs[1]:"legR",
        player._avatar_wrist:"gripR",player._left_world_wrist:"gripL",
        player._first_person_arm:"viewR",player._left_arm:"viewL",
        player._wrist:"wristR",player._left_wrist:"wristL"}
    omit = {player._held_world:true,player._left_world_item:true,
        player._held_first_person:true,player._left_view_item:true}
    var skin: Image = player.skin_texture.get_image()
    skin.clear_mipmaps()
    data.textures.append(Marshalls.raw_to_base64(skin.save_png_to_buffer()))
    for part in player._hair_parts:
        if part.visible:
            slots[part] = -1
        else:
            omit[part] = true
    slots[player._collar] = -2
    for part in player._shoes:
        slots[part] = -4
    for i in 4:
        player.inventory.slots[player.inventory.ARMOR_START+i] = stack.new(287+i,1,100)
        for part in player._armor[i]:
            slots[part] = i+1
    player.refresh_armor()
    for group in player._armor:
        var image: Image = group[0].material_override.albedo_texture.get_image()
        data.textures.append(Marshalls.raw_to_base64(image.save_png_to_buffer()))
    for brace in player._bracers:
        slots[brace] = 5
        var plain := MeshInstance3D.new()
        plain.mesh = tailor.mesh("brace")
        brace.get_parent().add_child(plain)
        slots[plain] = -5
    branch(player._avatar,-1)
    branch(player._first_person_arm,-1)
    branch(player._left_arm,-1)
    for key in args[0].split(",",false):
        var id := 257 if key=="8" else int(key)
        var mat: int = items.armor_piece(id)+1
        var frame := []
        var right: MeshInstance3D = player._held_first_person
        var held: MeshInstance3D = player._held_world
        var left: MeshInstance3D = player._left_view_item
        var off: MeshInstance3D = player._left_world_item
        player._pose_item(id,right,held,1.)
        player._pose_item(id,left,off,-1.)
        for step in (4 if id==361 else 1):
            if step>0:
                player._apply_bow_draw(right,held,1.,step/3.)
                player._apply_bow_draw(left,off,-1.,step/3.)
            frame.append([encode(right.mesh,mat==0),mat,transform(right.transform),transform(held.transform),
                transform(left.transform),transform(off.transform)])
        data.items[key] = frame
    var atlas = load("res://scripts/voxel/texture_atlas.gd")
    assert(cells.size()<=128)
    data.pages = {}
    for size in atlas.SIZES:
        atlas.select_size(size)
        var sheet := Image.create_empty(16*size,8*size,false,Image.FORMAT_RGBA8)
        var src: Image = atlas.display_image().duplicate()
        src.clear_mipmaps()
        src.convert(Image.FORMAT_RGBA8)
        for tile: Vector2i in cells:
            sheet.blit_rect(src,Rect2i(tile*size,Vector2i.ONE*size),cells[tile]*size)
        data.pages[str(size)] = Marshalls.raw_to_base64(sheet.save_png_to_buffer())
    var out := FileAccess.open("res://web/src/equipment.json",FileAccess.WRITE)
    out.store_line(JSON.stringify(data))
    print("WEB GEAR ",data.items.size()," items, ",data.nodes.size()," parts, ",data.meshes.size()," meshes")
    out.close()
    player.world.free()
    player.camera.free()
    player.free()
    quit()
