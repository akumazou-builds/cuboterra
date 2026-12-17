extends RefCounted
## As cópias são independentes da skin aplicada e de qualquer mundo.
const Profile = preload("res://scripts/player/appearance.gd")
const PATH := "user://perfis_cuboterra.dat"
const LIMIT := 48
var entries := {}
var readable := true


func _init() -> void:
    if not FileAccess.file_exists(PATH):
        return
    readable = false
    var file := FileAccess.open(PATH,FileAccess.READ)
    if not file or file.get_length() > 16777216:
        return
    var saved = file.get_var(false)
    if not saved is Dictionary or saved.size() > LIMIT:
        return
    for title in saved:
        if not title is String or not _valid_name(title) or not _valid(saved[title]):
            return
    entries = saved
    readable = true


func _valid_name(title: String) -> bool:
    return not title.is_empty() and title.length() <= 32 and title == title.strip_edges() and title == title.strip_escapes()


func _valid(p: Variant) -> bool:
    if not p is Dictionary or not p.has_all(Profile.defaults().keys()):
        return false
    if not p.colors is Array or p.colors.size() != Profile.DEFAULT.size() or not p.gloves is bool:
        return false
    for color in p.colors:
        if not color is String or color.length() != 6 or not Color.html_is_valid(color):
            return false
    var limits := {"outfit":Profile.OUTFITS.size(),"cut":Profile.CUTS.size(),"beard":Profile.BEARDS.size()}
    for key in limits:
        if not p[key] is int or p[key] < 0 or p[key] >= limits[key]:
            return false
    if not p.paint is Dictionary or p.paint.size() > 8192:
        return false
    for key in p.paint:
        if not key is int or key < 0 or key >= 8192 or not p.paint[key] is Color:
            return false
    return true


func copy_of(title: String) -> Dictionary:
    return entries.get(title,{}).duplicate(true)


func store(title: String, profile: Dictionary, previous: String = "") -> String:
    if not _valid_name(title):
        return "Digite um nome de 1 a 32 caracteres."
    if not _valid(profile) or (previous != "" and not entries.has(previous)):
        return "Perfil inválido."
    if previous == "" and entries.size() >= LIMIT:
        return "Limite de 48 perfis atingido."
    for key: String in entries:
        if key != previous and key.nocasecmp_to(title) == 0:
            return "Já existe um perfil com esse nome."
    var next := entries.duplicate()
    next.erase(previous)
    next[title] = profile.duplicate(true)
    return _commit(next)


func remove(title: String) -> String:
    var next := entries.duplicate()
    if not next.erase(title):
        return "Selecione um perfil."
    return _commit(next)


func _commit(next: Dictionary) -> String:
    if not readable:
        return "Biblioteca inválida. O arquivo foi preservado."
    var temp := ProjectSettings.globalize_path(PATH + ".tmp")
    var file := FileAccess.open(temp,FileAccess.WRITE)
    if file:
        file.store_var(next,false)
        file.flush()
        var written := file.get_error() == OK
        file.close()
        if written and DirAccess.rename_absolute(temp,ProjectSettings.globalize_path(PATH)) == OK:
            entries = next
            return ""
    return "Não foi possível gravar a biblioteca."
