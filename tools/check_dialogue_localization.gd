extends SceneTree
## Verifica quatro idiomas no painel real sem criar ou salvar mundo.
const Ids = preload("res://scripts/core/ids.gd")
const Quest = preload("res://scripts/systems/enchantment_quest.gd")
const Dialog = preload("res://scripts/systems/enchantment_dialog.gd")
const Pedestal = preload("res://scripts/entities/boss_reward_pedestal.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, case_name: String) -> void:
    print("PASS " if ok else "FAIL ", case_name)
    failures += int(not ok)


func _run() -> void:
    var locales := ["en", "es", "pt_BR", "zh_CN"]
    var quest_starts := ["Visit 3 different biomes", "Visita 3 biomas distintos", "Visite 3 biomas diferentes", "接受后到访3个不同的生物群系"]
    var active_starts := ["Progress: 1/3.", "Progreso: 1/3.", "Progresso: 1/3.", "进度：1/3。"]
    var teacher_starts := ["Return to the teacher", "Vuelve con quien enseña", "Volte a quem ensina", "回去找这项任务的导师"]
    var ready_starts := ["Quest complete.", "Misión completada.", "Você concluiu a missão.", "任务完成。"]
    var brew_description_starts := ["Restores up to 6", "Recupera hasta 6", "Recupera até 6", "恢复最多6点"]
    var collect_hints := ["Right-click to collect", "Clic derecho para recoger", "Botão direito para coletar", "右键点击领取"]
    for i in locales.size():
        TranslationServer.set_locale(locales[i])
        var dialog := Dialog.new()
        root.add_child(dialog)
        var description := Quest.description(Quest.CLERIC)
        _check(description.begins_with(quest_starts[i]), "descrição do clérigo · " + locales[i])
        dialog.show_state(true, false, 1, 3, description, Ids.ENCHANT_PROTECTION_BOOK, 0, true, false)
        _check(active_starts[i] in dialog._guide.text, "texto formatado de progresso · " + locales[i])
        dialog.show_state(false, false, 0, 3, description, 0, 0, false, false, "Dália")
        _check(dialog._guide.text.begins_with(teacher_starts[i]) and "Dália" in dialog._guide.text,
            "orientação preserva o nome · " + locales[i])
        dialog.show_state(true, true, 3, 3, description, Ids.ENCHANT_PROTECTION_BOOK, 0, true, false)
        _check(dialog._guide.text.begins_with(ready_starts[i]) and dialog._protection.visible,
            "escolha de livro · " + locales[i])
        _check(String(TranslationServer.translate("Recupera até 6 pontos de vida.")).begins_with(brew_description_starts[i]),
            "descrição da poção · " + locales[i])
        var pedestal := Pedestal.build(Vector3i.ZERO, Ids.BROCACO_SEAL, "TestPedestal", Color.WHITE, Color.WHITE)
        var clue: Label3D = pedestal.get_child(2)
        _check(clue.text.ends_with(collect_hints[i]) and clue.font != null, "pedestal localizado · " + locales[i])
        pedestal.free()
        dialog.queue_free()
        await process_frame
    quit(int(failures > 0))
