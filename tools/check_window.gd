extends SceneTree
## Usa apenas a janela principal deste processo em um perfil descartável.
var failures := 0
var checks := 0


func _initialize() -> void:
    run.call_deferred()


func settle() -> void:
    for i in 5:
        await process_frame


func geometry() -> Array:
    return [DisplayServer.window_get_current_screen(), DisplayServer.window_get_position(), DisplayServer.window_get_size(),
        DisplayServer.window_get_mode(), DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS)]


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
    print("PASS " if ok else "FAIL ", label, " ", geometry())


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not data.get_file().begins_with("cuboterra-window-") or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(data+"/") or DisplayServer.get_name()=="headless":
        printerr("Use uma janela gráfica e perfil cuboterra-window-* descartável.")
        quit(2)
        return
    print("INIT ",geometry())
    var settings = root.get_node("Settings")
    var panel = load("res://scripts/ui/settings_panel.gd").new()
    root.add_child(panel)
    await settle()
    print("SCREENS ",DisplayServer.get_screen_count()," primary=",DisplayServer.get_primary_screen()," startup=",geometry())
    var count := DisplayServer.get_screen_count()
    if "--reopen" in OS.get_cmdline_user_args():
        check(geometry()[0]==0,"reabrir no monitor salvo")
    if "--fallback" in OS.get_cmdline_user_args():
        check(geometry()[0]==DisplayServer.get_primary_screen(),"tela removida")
    if settings.fullscreen:
        check(geometry()[3]==DisplayServer.WINDOW_MODE_FULLSCREEN,"restaurar tela cheia")
        panel._on_mode_selected(0)
        await settle()
    for screen in count:
        var work := DisplayServer.screen_get_usable_rect(screen)
        print("SCREEN ",screen," ",DisplayServer.screen_get_position(screen)," ",work)
        DisplayServer.window_set_size(Vector2i(1160,680))
        DisplayServer.window_set_position(work.position+Vector2i(85,110))
        await settle()
        var before := geometry()
        check(before[0]==screen,"arrastar")
        panel._on_check_toggled(not settings.animate_water,"animate_water")
        await settle()
        check(geometry()==before,"alterar água sem desfazer tamanho manual")
        for scale in [2,0,1]:
            panel._on_texture_size(scale)
            await settle()
            check(geometry()==before,"trocar textura para %d px sem mover janela" % settings.texture_size)
        DisplayServer.window_set_position(work.position+Vector2i(85,110))
        await settle()
        var idx: int = panel._res_values.find(Vector2i(1600,900) if settings.resolution.x!=1600 else Vector2i(1280,720))
        if idx>=0:
            panel._on_resolution_selected(idx)
            await settle()
            check(DisplayServer.window_get_current_screen()==screen and geometry()[2]==panel._res_values[idx],"alterar resolução")
        if "--full" not in OS.get_cmdline_user_args():
            continue
        panel._refresh_displays()
        check(panel._monitor.selected==screen,"detecção de arraste no painel")
        panel._on_resolution_selected(panel._res_values.find(Vector2i(1920,1080)))
        await settle()
        var outer := Rect2i(DisplayServer.window_get_position_with_decorations(),DisplayServer.window_get_size_with_decorations())
        print("OUTER ",outer)
        check(work.encloses(outer),"moldura dentro da área útil")
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
        await settle()
        before = geometry()
        panel._on_quality_selected(0)
        panel._on_fps_limit_selected(3)
        panel._on_check_toggled(not settings.vsync,"vsync")
        panel._on_check_toggled(not settings.birds_pollen,"birds_pollen")
        await settle()
        check(geometry()==before and before[3]==DisplayServer.WINDOW_MODE_MAXIMIZED,"preservar maximizada")
        for mode in [2,1,0]:
            panel._on_mode_selected(mode)
            await settle()
            before = geometry()
            panel._on_check_toggled(not settings.show_clouds,"show_clouds")
            settings.sfx_volume = .32
            settings.apply_and_save()
            await settle()
            check(before[0]==screen and geometry()==before,"manter tela e posição no modo %d" % mode)
            if mode==1:
                check(before[3]==DisplayServer.WINDOW_MODE_FULLSCREEN and panel._resolution.disabled,"resolução nativa na tela cheia")
            elif mode==2 and DisplayServer.screen_get_size(screen)==Vector2i(1920,1080):
                check(before[4] and before[2]==Vector2i(1920,1080) and before[1]==DisplayServer.screen_get_position(screen),"sem bordas em tela inteira")
            else:
                check(not before[4] and before[3]==DisplayServer.WINDOW_MODE_WINDOWED,"voltar ao modo janela")
        panel._on_resolution_selected(panel._res_values.find(Vector2i(1280,720)))
        var next := (screen+1)%count
        for mode in [0,1,2]:
            panel._on_mode_selected(mode)
            await settle()
            panel._on_monitor_selected(next)
            await settle()
            check(geometry()[0]==next and (geometry()[3]==DisplayServer.WINDOW_MODE_FULLSCREEN)==(mode==1),"seleção de monitor no modo %d" % mode)
            panel._on_monitor_selected(screen)
            await settle()
        panel._on_mode_selected(0)
        await settle()
    if "--full" in OS.get_cmdline_user_args():
        panel._on_monitor_selected(0)
        await settle()
        settings.save_settings()
    print("WINDOW ",checks," checks, ",failures," failures")
    quit(int(failures>0))
