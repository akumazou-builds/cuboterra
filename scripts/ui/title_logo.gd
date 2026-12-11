extends Control
## Logotipo "CUBOTERRA" desenhado com cubos (fonte de pixels 5x7 própria), com leve flutuação.

const UI = preload("res://scripts/ui/ui_theme.gd")

const GLYPHS := {
    "C": [".XXX.", "X...X", "X....", "X....", "X....", "X...X", ".XXX."],
    "U": ["X...X", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
    "B": ["XXXX.", "X...X", "X...X", "XXXX.", "X...X", "X...X", "XXXX."],
    "O": [".XXX.", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
    "T": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "..X.."],
    "E": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "XXXXX"],
    "R": ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
    "A": [".XXX.", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
}

var text: String = "CUBOTERRA"
var cell: float = 8.0


func _ready() -> void:
    custom_minimum_size = Vector2(float(text.length()) * 6.0 * cell + 8.0, 7.0 * cell + 16.0)
    mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
    queue_redraw()


func _draw() -> void:
    var t: float = float(Time.get_ticks_msec()) / 1000.0
    var x0: float = 0.0
    var letter: int = 0
    for ch in text:
        var g: Array = GLYPHS.get(ch, [])
        var bob: float = sin(t * 1.3 + float(letter) * 0.55) * 3.0
        for row in range(g.size()):
            var line: String = g[row]
            for col in range(line.length()):
                if line[col] == "X":
                    _cube(x0 + float(col) * cell, 8.0 + bob + float(row) * cell, row)
        x0 += 6.0 * cell
        letter += 1


func _cube(x: float, y: float, row: int) -> void:
    var k: float = float(row) / 6.0
    var base: Color = UI.ACCENT.lerp(UI.AMBER, k * 0.85)
    var s: float = cell
    draw_rect(Rect2(x + s * 0.2, y + s * 0.2, s, s), Color(0.0, 0.0, 0.0, 0.35))
    draw_rect(Rect2(x, y, s - 1.0, s - 1.0), base)
    draw_rect(Rect2(x, y, s - 1.0, s * 0.22), base.lightened(0.35))
    draw_rect(Rect2(x, y + s * 0.78 - 1.0, s - 1.0, s * 0.22), base.darkened(0.35))
    draw_rect(Rect2(x + s * 0.78 - 1.0, y, s * 0.22, s - 1.0), base.darkened(0.2))
