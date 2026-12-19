extends SceneTree
## Exercita o HUD real sem criar mundo ou escrever saves.
class Fixture extends Node:
    var solo_spectator := false
    var creative := true
    var _lan_mode := false
    var hunger_games := false
    var meta := {}

var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, description: String) -> void:
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", description)


func _run() -> void:
    var game := Fixture.new()
    root.add_child(game)
    var hud = load("res://scripts/ui/hud.gd").new()
    game.add_child(hud)
    hud.set_process(false)
    hud.game = game
    hud._build()
    _check(not hud._bar_holder.visible, "Barra começa oculta")
    for action in ["Minerando…", "Comendo…", "Bebendo…"]:
        hud.set_progress(0.5, action)
        _check(hud._action_label.is_visible_in_tree() and hud._action_label.text == action, action)
        _check(is_equal_approx(hud._bar_fill.size.x, 49.0), "Metade da barra")
    hud.set_progress(0.0, "")
    _check(not hud._action_label.is_visible_in_tree(), "Cancelar também esconde a legenda")
    for i in range(10):
        hud.add_message(str(i))
    _check(hud._msg_box.get_child_count() == 6 and hud._msg_box.get_child(0).text == "4", "Seis mensagens recentes")
    await process_frame
    await process_frame
    var last_message: Label = hud._msg_box.get_child(5)
    _check(hud._debug.position.y > last_message.get_rect().end.y + hud._msg_box.position.y, "Avisos acima do F3")
    for tween in get_processed_tweens():
        if tween.is_valid():
            tween.custom_step(4.0)
    await process_frame
    _check(hud._msg_box.get_child_count() == 0, "Mensagens expiram após a animação")
    game.free()
    quit(int(failed > 0))
