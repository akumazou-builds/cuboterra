extends SceneTree
## Provas do modelo numérico sem abrir um mundo ou tocar no perfil habitual.
const Experience = preload("res://scripts/systems/player_experience.gd")
var count := 0
var failures := 0
var updates := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    count += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _cmd(xp: Experience, raw: String) -> String:
    return xp.command(raw.split(" ", false))


func _run() -> void:
    var xp := Experience.new()
    xp.changed.connect(func(): updates += 1)
    _check(xp.level == 0 and xp.points == 0, "mundo sem dados começa no nível 0")
    _check(Experience.required_for_next(0) == 7 and Experience.required_for_next(15) == 37
        and Experience.required_for_next(16) == 42 and Experience.required_for_next(30) == 112
        and Experience.required_for_next(31) == 121, "custos nas transições da curva")
    _check(xp.award(351) and xp.level == 15 and xp.points == 36 and updates == 1,
        "prêmio atravessa níveis e emite sinal uma vez")
    _check(xp.award(1) and xp.level == 16 and xp.points == 0, "352 XP alcançam o nível 16")
    _check(xp.award(1155) and xp.level == 31 and xp.points == 0, "1507 XP alcançam o nível 31")
    _cmd(xp, "experience set @p 120")
    _check(xp.level == 31 and xp.points == 120, "set sem unidade altera apenas os pontos atuais")
    var prev := updates
    _cmd(xp, "xp set @s 121 points")
    _cmd(xp, "xp set @a -1 points")
    _cmd(xp, "xp add @e 8 levels")
    _cmd(xp, "xp add @s 3.5 points")
    _cmd(xp, "xp add @s 9223372036854775807 points")
    _check(xp.points == 120 and xp.level == 31 and prev == updates,
        "ponto excedente, set negativo, alvo e número inválido não alteram o estado")
    _check(_cmd(xp, "xp query @a levels").contains("31")
        and _cmd(xp, "xp query @p points").contains("120") and updates == prev,
        "consulta usa pontos da faixa e não muda o estado")
    _cmd(xp, "xp add @a 1")
    _check(xp.level == 32 and xp.points == 0, "add de pontos sobe no limiar exato")
    _cmd(xp, "experience add @s -1 points")
    _check(xp.level == 31 and xp.points == 120, "add negativo cruza para o nível anterior")
    _cmd(xp, "xp add @s -1000000000 points")
    _check(xp.level == 0 and xp.points == 0, "subtração de pontos não passa de zero")
    _cmd(xp, "xp set @s 3 points")
    _cmd(xp, "xp set @s 16 levels")
    _check(xp.level == 16 and xp.points == 18, "set de nível preserva a fração da barra")
    _cmd(xp, "xp add @s -1 levels")
    _check(xp.level == 15 and xp.points == 15, "add de nível escala pontos inteiros para baixo")
    _cmd(xp, "xp add @s -16 levels")
    _check(xp.level == 0 and xp.points == 0, "perder níveis abaixo de zero zera a barra")
    _check(not xp.award(-1) and not xp.award(0), "prêmio negativo ou zero não altera experiência")

    var upper_total := Experience._points_at_level(Experience.MAX_LEVEL) + Experience.required_for_next(Experience.MAX_LEVEL) - 1
    _check(xp.award(9223372036854775807)
        and xp.level == Experience.MAX_LEVEL and xp.points == Experience.required_for_next(xp.level) - 1
        and upper_total > 0 and not xp.award(1),
        "prêmio int64 saturado no teto, sem overflow e sem sinal extra")
    prev = updates
    _cmd(xp, "experience set @s %d levels" % (Experience.MAX_LEVEL + 1))
    _check(updates == prev and xp.level == Experience.MAX_LEVEL, "set rejeita nível acima do teto")
    _cmd(xp, "xp add @s -1000000000 points")
    xp.restore({"level": 7, "points": 3})
    var json: Variant = JSON.parse_string(JSON.stringify(xp.save_state()))
    var reopened := Experience.new()
    reopened.restore(json)
    _check(reopened.save_state() == {"level": 7, "points": 3}, "estado preservado no roundtrip JSON")
    reopened.restore({"level": "7", "points": NAN})
    _check(reopened.save_state() == {"level": 0, "points": 0}, "restaurar ignora tipos inválidos e NaN")
    reopened.restore({"level": 2.5, "points": -1})
    _check(reopened.save_state() == {"level": 0, "points": 0}, "restaurar ignora fracionários e negativos")
    reopened.restore({"level": 31.0, "points": 121.0})
    _check(reopened.save_state() == {"level": 31, "points": 0}, "restaurar rejeita barra maior que o nível")

    var cumulative := 0
    var valid_curve := true
    for lvl in range(Experience.MAX_LEVEL + 1):
        valid_curve = valid_curve and Experience._points_at_level(lvl) == cumulative
        cumulative += Experience.required_for_next(lvl)
    _check(valid_curve, "fórmula cumulativa coincide com soma de cada faixa até o teto")

    xp.restore({"level": 3, "points": 2})
    var prompts := {"en": "Experience level:", "es": "Nivel de experiencia:", "zh_CN": "经验等级：", "pt_BR": "Nível de experiência:"}
    for locale: String in prompts:
        TranslationServer.set_locale(locale)
        _check(_cmd(xp, "experience query @s levels").begins_with(prompts[locale]),
            "consulta localizada em " + locale)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("EXPERIENCE CHECKS ", count - failures, "/", count)
    quit(int(failures > 0))
