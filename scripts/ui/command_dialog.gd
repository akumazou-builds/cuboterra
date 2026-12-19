extends PanelContainer
## Cartões nativos do comando /dialog. Sem conteúdo livre, links ou comandos clicáveis.

signal dismissed

const UI = preload("res://scripts/ui/ui_theme.gd")
const USAGE := "/dialog show @s <cuboterra:field_guide|cuboterra:world_status> · /dialog clear @s"

var dialog_id := ""
var heading: Label
var body: Label
var close_button: Button


func _ready() -> void:
    theme = UI.get_theme()
    add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.BORDER, 2, 18))
    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation", 10)
    add_child(content)
    heading = UI.label("", 23, UI.AMBER)
    heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    content.add_child(heading)
    body = UI.label("", 16)
    body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    content.add_child(body)
    var hint := UI.label(tr("O mundo continua rodando enquanto este cartão estiver aberto."), 13, UI.TEXT_DIM)
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    content.add_child(hint)
    close_button = UI.button(tr("Fechar"), 120.0, 34.0)
    close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
    content.add_child(close_button)
    close_button.pressed.connect(func() -> void: dismissed.emit())
    hide()


func apply(game: Node, args: PackedStringArray) -> String:
    if game.hunger_games or game.player.spectator or not game.started or game._leaving or game.stats.dead:
        return tr("Comando indisponível. Use /help.")
    if args.size() < 3 or args[2] != "@s":
        return tr("Uso: %s") % USAGE
    if args[1] == "clear" and args.size() == 3:
        dismissed.emit()
        return tr("Diálogo fechado.")
    if args[1] != "show" or args.size() != 4:
        return tr("Uso: %s") % USAGE
    match args[3]:
        "cuboterra:field_guide":
            heading.text = tr("Guia de campo")
            body.text = tr("Quebre madeira e use o inventário para fabricar tábuas. Uma bancada permite receitas maiores. Em Sobrevivência, prepare comida e luz antes de descer às cavernas.")
        "cuboterra:world_status":
            heading.text = tr("Retrato do mundo")
            var p: Vector3 = game.player.global_position
            var point := "%d, %d, %d" % [floori(p.x), floori(p.y), floori(p.z)]
            var mode := tr("Criativo") if game.creative else tr("Sobrevivência")
            body.text = tr("Modo: %s · Hora: %s · Posição: %s") % [mode, game.sky.clock_text(), point]
        _:
            return tr("Diálogo desconhecido: %s.") % args[3]
    dialog_id = args[3]
    show()
    game.set_gameplay(false)
    return tr("Diálogo aberto.")


func dismiss() -> void:
    dialog_id = ""
    hide()
