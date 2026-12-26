extends RefCounted
## Apenas a inicialização e os controles de monitor, modo e resolução podem mover a janela.

static func current() -> int:
    var index := DisplayServer.window_get_current_screen()
    if index >= 0 and index < DisplayServer.get_screen_count():
        return index
    return maxi(0,DisplayServer.get_primary_screen())


static func remembered(origin: Variant) -> int:
    # A ordem das telas pode mudar entre duas execuções.
    if origin is Vector2i:
        for i in DisplayServer.get_screen_count():
            if DisplayServer.screen_get_position(i) == origin:
                return i
    return current()


static func bounds(screen: int) -> Rect2i:
    return Rect2i(DisplayServer.screen_get_position(screen),DisplayServer.screen_get_size(screen))


static func fit(work: Rect2i, requested: Vector2i, frame: Vector2i, inset: Vector2i) -> Rect2i:
    var room := (work.size-frame).maxi(1)
    var size := requested.max(Vector2i(800,450)).min(room)
    @warning_ignore("integer_division")
    var origin := work.position + (room-size)/2 + inset
    return Rect2i(origin,size)


static func place(screen: int, requested: Vector2i, fullscreen: bool, borderless: bool) -> void:
    if DisplayServer.get_name()=="headless" or DisplayServer.get_screen_count()<1:
        return
    if screen<0 or screen>=DisplayServer.get_screen_count():
        screen = current()
    var mode := DisplayServer.window_get_mode()
    if fullscreen and mode==DisplayServer.WINDOW_MODE_FULLSCREEN and screen==current():
        return
    if mode!=DisplayServer.WINDOW_MODE_WINDOWED:
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
    if mode==DisplayServer.WINDOW_MODE_MAXIMIZED and borderless:
        # Retirar a moldura de uma janela ainda do tamanho da área útil
        # pode fazer o Windows maximizá-la novamente durante a transição.
        DisplayServer.window_set_size(requested.min(Vector2i(960,540)))
    DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS,borderless and not fullscreen)
    # Mede a moldura do monitor de destino. A posição é relativa à área cliente.
    if current()!=screen:
        DisplayServer.window_set_current_screen(screen)
    var display := bounds(screen)
    var work := DisplayServer.screen_get_usable_rect(screen)
    if not work.has_area() or (borderless and requested==display.size):
        work = display
    var frame := DisplayServer.window_get_size_with_decorations()-DisplayServer.window_get_size()
    var inset := DisplayServer.window_get_position()-DisplayServer.window_get_position_with_decorations()
    var target := fit(work,requested,frame.maxi(0),inset)
    if DisplayServer.window_get_position()!=target.position:
        DisplayServer.window_set_position(target.position)
    if DisplayServer.window_get_size()!=target.size:
        DisplayServer.window_set_size(target.size)
    if fullscreen:
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
