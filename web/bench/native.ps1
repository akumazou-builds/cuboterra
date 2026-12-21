param([Parameter(Mandatory)][string]$Godot)
$ErrorActionPreference = "Stop"
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
$work = Join-Path "$repo/web/dist" ("bench-" + [guid]::NewGuid().ToString("N"))
$project = "$work/project"
$profile = "$work/Cuboterra"
$null = New-Item -ItemType Directory -Force -Path "$profile/worlds/Benchmark/chunks",$project
# Cópia descartável. Nunca capturar o mouse nem tocar no perfil de jogo.
foreach ($item in @("scripts","scenes","assets","project.godot","icon.svg")) {
    Copy-Item -LiteralPath "$repo/$item" -Destination "$project/" -Recurse
}
if (Test-Path "$repo/.godot/imported") {
    $null = New-Item -ItemType Directory -Force -Path "$project/.godot"
    Copy-Item -LiteralPath "$repo/.godot/imported" -Destination "$project/.godot/" -Recurse
}
$game = "$project/scripts/core/game_world.gd"
$source = [IO.File]::ReadAllText($game)
$line = "Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE"
if (!$source.Contains($line)) { throw "Verifique a captura do mouse" }
[IO.File]::WriteAllText($game,$source.Replace($line,"pass"))
Copy-Item "$PSScriptRoot/native.gd" "$work/native.gd"
@"
[video]
res_x=1920
res_y=1080
fullscreen=false
borderless=true
vsync=false
fps_limit=0
limit_background_fps=false
render_distance=16
render_pace=2
surface_cache_mb=4088
surface_cache_version=2
quality=2
[visual]
shader=2
[controls]
fov=109.0
view_motion=65.0
"@ | Set-Content -Path "$profile/settings.cfg" -Encoding ASCII
$old = $env:APPDATA, $env:LOCALAPPDATA
try {
    $env:APPDATA = $work
    $env:LOCALAPPDATA = $work
    Write-Output $work
    $process = Start-Process -FilePath $Godot -WindowStyle Hidden -WorkingDirectory $project -ArgumentList "--audio-driver Dummy --resolution 1920x1080 --position 8000,8000 --single-window --log-file ../native.log --script ../native.gd" -PassThru
    if (!$process.WaitForExit(95000)) { $process.Kill(); throw "Tempo esgotado" }
    Get-Content "$work/native.log" -Tail 24
    if ($process.ExitCode -ne 0 -or !(Test-Path "$profile/native.json")) { throw "Godot $($process.ExitCode)" }
    foreach ($name in @("native.json","scene.json","scene.bin","native.png")) {
        Copy-Item -LiteralPath "$profile/$name" -Destination "$repo/web/dist/"
    }
} finally {
    $env:APPDATA, $env:LOCALAPPDATA = $old
}
