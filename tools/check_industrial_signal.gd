extends SceneTree
## Contrato puro dos vizinhos direcionados e da atualização de uma única peça.

const SignalLogic = preload("res://scripts/systems/industrial_signal.gd")

var passes := 0
var fails := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, label: String) -> void:
    if ok:
        passes += 1
        print("PASS ", label)
    else:
        fails += 1
        printerr("FAIL ", label)


func signal_row(kind: String, facing: int, on: bool) -> Dictionary:
    return {"kind": kind, "dir": facing, "level": on}


func run() -> void:
    var cell := Vector3i(31, 64, -16)
    var directions := [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT]
    for i in range(directions.size()):
        var facing: Vector3i = directions[i]
        var before := cell - facing
        var front := cell + facing
        var sideways: Vector3i = directions[(i + 1) % 4]
        var rows := {cell: signal_row("repeater", i, false)}
        check(SignalLogic.direction(i) == facing, "dir %d segue a convenção da grade" % i)
        rows[front] = signal_row("switch", (i + 2) % 4, true)
        rows[cell - sideways] = signal_row("switch", (i + 1) % 4, true)
        rows[cell + Vector3i.UP] = signal_row("switch", i, true)
        check(not SignalLogic.input_on(rows, cell), "dir %d ignora frente, lado e vertical" % i)
        rows[before] = signal_row("switch", (i + 2) % 4, true)
        check(SignalLogic.input_on(rows, cell), "dir %d alavanca atrás alimenta sem depender da rotação" % i)
        rows[before] = signal_row("switch", i, true)
        check(SignalLogic.input_on(rows, cell) and SignalLogic.needs_change(rows, cell),
            "dir %d recebe sinal ativo de trás" % i)
        check(not rows[cell].level and SignalLogic.step(rows, cell) and rows[cell].level,
            "dir %d a leitura não muda nível; step muda o repetidor" % i)
        check(not SignalLogic.needs_change(rows, cell) and not SignalLogic.step(rows, cell),
            "dir %d step é idempotente sem mudança de entrada" % i)
        rows[before].level = false
        check(SignalLogic.needs_change(rows, cell) and SignalLogic.step(rows, cell) and not rows[cell].level,
            "dir %d repete também a borda de desligar" % i)

    var front := cell + Vector3i.RIGHT
    var source := cell - Vector3i.RIGHT
    var far := front + Vector3i.RIGHT
    var network := {
        far: signal_row("repeater", 1, true),
        front: signal_row("inverter", 1, true),
        cell: signal_row("repeater", 1, false),
        source: signal_row("switch", 1, true),
    }
    check(not SignalLogic.needs_change(network, front), "inversor alto sem entrada alta")
    check(SignalLogic.step(network, cell) and network[cell].level and network[front].level and network[far].level,
        "step em ordem inversa de inserção altera só a peça solicitada")
    check(SignalLogic.step(network, front) and not network[front].level and network[far].level,
        "inversor abaixa a saída; o próximo repetidor espera seu próprio step")
    check(SignalLogic.step(network, far) and not network[far].level, "o último repetidor recebe a saída invertida")
    network[source].level = false
    check(SignalLogic.needs_change(network, cell), "entrada baixa pede atualização do repetidor")
    network[source].level = true
    check(not SignalLogic.step(network, cell) and network[cell].level, "step relê a entrada, sem publicar mudança que ficou obsoleta")
    check(not SignalLogic.needs_change(network, source) and not SignalLogic.step(network, source) and network[source].level,
        "interruptor nunca muda por step")

    for kind in ["plate", "button"]:
        var source_fixture := {source: signal_row(kind, 1, false), cell: signal_row("repeater", 1, false)}
        check(not SignalLogic.input_on(source_fixture, cell) and not SignalLogic.needs_change(source_fixture, source),
            "%s baixa não emite e não é controlada pela regra de step" % kind)
        source_fixture[source].level = true
        check(SignalLogic.input_on(source_fixture, cell) and SignalLogic.needs_change(source_fixture, cell),
            "%s alta emite para a entrada vizinha" % kind)
        check(not SignalLogic.step(source_fixture, source) and source_fixture[source].level,
            "%s só muda pelo controle externo de física/duração" % kind)
        source_fixture[source].dir = 0
        check(SignalLogic.input_on(source_fixture, cell), "%s continua emitindo mesmo virada para fora" % kind)

    var isolated := {cell: signal_row("inverter", 0, false)}
    check(SignalLogic.needs_change(isolated, cell) and SignalLogic.step(isolated, cell) and isolated[cell].level,
        "inversor isolado sobe para o complemento de entrada baixa")
    var malformed := {cell: signal_row("repeater", 1, false)}
    for bad: Variant in [null, {"kind": "lamp", "dir": 1, "level": true}, {"kind": "switch", "dir": 9, "level": true},
            {"kind": "switch", "dir": "1", "level": true}, {"kind": "switch", "dir": 1, "level": 1}]:
        malformed[source] = bad
        check(not SignalLogic.input_on(malformed, cell) and not SignalLogic.step(malformed, cell), "registro inválido não conduz")
    malformed[cell] = {"kind": "inverter", "dir": -1, "level": false}
    check(not SignalLogic.step(malformed, cell) and not malformed[cell].level and SignalLogic.direction(-1) == Vector3i.ZERO
        and SignalLogic.direction(4) == Vector3i.ZERO, "direções inválidas são inertes")
    check(not SignalLogic.input_on({}, cell) and not SignalLogic.needs_change({}, cell) and not SignalLogic.step({}, cell),
        "célula ausente não causa mudança")
    check(SignalLogic.delay_seconds(0) == 1.0 and SignalLogic.delay_seconds(1) == 2.0
        and SignalLogic.delay_seconds(2) == 4.0 and SignalLogic.delay_seconds(-1) == 1.0
        and SignalLogic.delay_seconds(3) == 1.0, "índices 0, 1, 2 dão 1, 2 e 4s; inválido usa 1s")
    check_cables()
    check_ground_links()
    print("Sinal industrial: ", passes, " verificações, ", fails, " falhas")
    quit(1 if fails else 0)



func cable_row(on := false) -> Dictionary:
    return {"kind": "cable", "level": on}


func check_cables() -> void:
    var here := Vector3i(15, 62, -16)
    var right := here + Vector3i.RIGHT
    var high := right + Vector3i.UP
    var north := high + Vector3i.BACK
    var northwest := north + Vector3i.LEFT
    var bend := northwest + Vector3i.FORWARD
    var bottom := here + Vector3i.DOWN
    var cabled := [here, right, high, north, northwest, bend, bottom]
    var detached := here + Vector3i(3, 0, 0)
    var left_switch := here + Vector3i.LEFT
    var right_button := high + Vector3i.RIGHT
    var cable_input := north + Vector3i.RIGHT

    # Um anel com seis direções e um ramal. A saída chega só de trás no receptor.
    var rows := {
        cable_input: signal_row("repeater", 1, false),
        detached: cable_row(true),
        left_switch: signal_row("switch", 1, true),
        right_button: signal_row("button", 3, false),
        "not a coordinate": signal_row("switch", 1, true),
    }
    for cell: Vector3i in cabled:
        rows[cell] = cable_row()
    rows[north]["dir"] = 2
    var changed := SignalLogic.recompute_cables(rows)
    var all_powered := true
    for cell: Vector3i in cabled:
        all_powered = all_powered and rows[cell].level and changed.count(cell) == 1
    check(all_powered and changed.size() == cabled.size() + 1 and not rows[detached].level,
        "BFS em seis faces alimenta o anel e o ramal uma vez e apaga cabo isolado obsoleto")
    check(not rows[cable_input].level and SignalLogic.input_on(rows, cable_input) and SignalLogic.needs_change(rows, cable_input),
        "cabo alto atrás é reconhecido sem direção e não atualiza o receptor adiantado")
    check(not SignalLogic.needs_change(rows, here) and not SignalLogic.step(rows, here),
        "recomputar é o único caminho de mudança de um cabo")
    check(SignalLogic.recompute_cables(rows).is_empty(), "rede estável não informa mudanças espúrias")
    rows[right_button].level = true
    rows[left_switch].level = false
    check(SignalLogic.recompute_cables(rows).is_empty() and rows[bottom].level,
        "a segunda fonte mantém a rede quando a primeira se apaga")
    rows[right_button].dir = 2
    check(SignalLogic.recompute_cables(rows).is_empty() and rows[here].level,
        "girar a fonte não corta a rede que ela alimenta")
    rows[right_button].level = false
    changed = SignalLogic.recompute_cables(rows)
    check(changed.size() == cabled.size() and not rows[here].level and not rows[north].level
        and not SignalLogic.input_on(rows, cable_input), "a última fonte desativada desliga toda a rede, inclusive a entrada")
    rows[left_switch] = signal_row("inverter", 1, true)
    check(SignalLogic.recompute_cables(rows).size() == cabled.size() and rows[north].level,
        "inversor é fonte apenas pela saída direcional vigente")
    rows[left_switch] = signal_row("repeater", 1, false)
    check(SignalLogic.recompute_cables(rows).size() == cabled.size() and not rows[here].level,
        "trocar a fonte por repetidor baixo apaga sem forjar um pulso")
    rows[left_switch].level = true
    check(SignalLogic.recompute_cables(rows).size() == cabled.size() and rows[here].level,
        "repetidor alto dirige o cabo da frente")
    rows.erase(left_switch)
    rows[here] = {"kind": "cable", "level": 1}
    var wrong_source := here + Vector3i(3, 0, -1)
    rows[wrong_source] = {"kind": "battery", "dir": 0, "level": true}
    SignalLogic.recompute_cables(rows)
    check(rows[here].level is int and not rows[detached].level and SignalLogic.recompute_cables({}).is_empty(),
        "nível não booleano, bateria e linhas ausentes não inventam sinal")

    var many := {}
    var origin := Vector3i(-60, 50, 200)
    var first := origin + Vector3i.LEFT
    many[first] = signal_row("plate", 1, true)
    for i in 2048:
        many[origin + Vector3i.RIGHT * i] = cable_row()
    changed = SignalLogic.recompute_cables(many)
    check(changed.size() == 2048 and many[origin + Vector3i.RIGHT * 2047].level
        and SignalLogic.recompute_cables(many).is_empty(),
        "rede longa atualiza iterativamente todas as células e não estoura pilha")
    many.erase(first)
    check(SignalLogic.recompute_cables(many).size() == 2048 and not many[origin + Vector3i.RIGHT * 2047].level,
        "rede longa desliga ao remover a única fonte ativa")

func check_ground_links() -> void:
    var lever := Vector3i(15, 62, -16)
    var wire := lever + Vector3i.RIGHT
    var side := wire + Vector3i.BACK
    var step := wire + Vector3i.RIGHT
    var upper := step + Vector3i.UP
    var next := upper + Vector3i.RIGHT
    var repeater := next + Vector3i.RIGHT
    var output := repeater + Vector3i.RIGHT
    var wrong := repeater + Vector3i.FORWARD
    var solids := {step: true, upper + Vector3i.RIGHT + Vector3i.DOWN: true}
    var solid := func(at: Vector3i) -> bool: return solids.has(at)
    var rows := {
        lever: signal_row("switch", 2, true), wire: cable_row(), side: cable_row(),
        upper: cable_row(), next: cable_row(),
        repeater: signal_row("repeater", 1, false), output: cable_row(), wrong: cable_row(),
    }
    check(SignalLogic.cable_links(rows, wire, solid).has(upper)
        and SignalLogic.cable_links(rows, upper, solid).has(wire), "degrau com piso faz ligação nos dois sentidos")
    check(SignalLogic.cable_links(rows, next, solid).has(repeater)
        and SignalLogic.cable_links(rows, output, solid).has(repeater)
        and not SignalLogic.cable_links(rows, wrong, solid).has(repeater), "desenho usa apenas as portas traseira e dianteira")
    SignalLogic.recompute_cables(rows, solid)
    check(rows[wire].level and rows[side].level and rows[upper].level and rows[next].level
        and not rows[output].level and not rows[wrong].level, "entra pelos lados e pelo canto, sobe um bloco e preserva isolamento")
    check(SignalLogic.step(rows, repeater), "solicitação chega à entrada traseira do repetidor")
    SignalLogic.recompute_cables(rows, solid)
    check(rows[output].level and not rows[wrong].level, "a frente do repetidor fala com o cabo sem alimentar o lado")
    solids[wire + Vector3i.UP] = true
    SignalLogic.recompute_cables(rows, solid)
    check(not rows[upper].level and not rows[next].level, "teto sobre o cabo de baixo interrompe a subida nas duas direções")
    solids.erase(wire + Vector3i.UP)
    solids.erase(step)
    SignalLogic.recompute_cables(rows, solid)
    check(not rows[upper].level, "sem apoio lateral não inventa subida no vazio")
