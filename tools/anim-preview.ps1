# Builds an animation preview module (assets/anims/preview.py) into Studio's content folder, so a Studio session loads it
# with: require(game:GetObjects("rbxasset://anim_preview_<stamp>.rbxm")[1]) (prints the name). Usage:
#   powershell -File tools\anim-preview.ps1 Run,Sprint 0,0.1,0.2
param([string]$Clips, [string]$Times)
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
$studio = (Get-Process RobloxStudioBeta | Select-Object -First 1).Path
$content = Join-Path (Split-Path $studio) "content"
$work = Join-Path $env:TEMP "anim_preview"
New-Item -ItemType Directory -Force $work | Out-Null
$lua = (py (Join-Path $repo "assets\anims\preview.py") $Clips $Times) -join "`n"
[IO.File]::WriteAllText((Join-Path $work "Preview.lua"), $lua) # no BOM: Luau rejects it
'{"name":"AnimPreview","tree":{"$path":"Preview.lua"}}' | Set-Content -Encoding ascii (Join-Path $work "default.project.json")
$name = "anim_preview_$(Get-Date -Format yyyyMMddHHmmss).rbxm"
& C:\Rojo\rojo.exe build (Join-Path $work "default.project.json") -o (Join-Path $content $name) | Out-Null
Get-ChildItem $content -Filter "anim_preview_*.rbxm" | Where-Object Name -ne $name | Remove-Item
Write-Output "rbxasset://$name"
