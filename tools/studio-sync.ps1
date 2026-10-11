# Fallback when the Rojo plugin will not connect: builds src/ into one model file and copies it into Roblox Studio's
# content folder, where a Studio session (MCP execute_luau or the command bar) loads it with tools/studio-sync.luau.
# Prints the rbxasset:// name to pass to that script. Usage: powershell -File tools\studio-sync.ps1
$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot
$studio = (Get-Process RobloxStudioBeta | Select-Object -First 1).Path
if (-not $studio) { throw "Roblox Studio is not running" }
$content = Join-Path (Split-Path $studio) "content"
$name = "lastlight_sync_$(Get-Date -Format yyyyMMddHHmmss).rbxm"
& C:\Rojo\rojo.exe build (Join-Path $repo "tools\studio-sync.project.json") -o (Join-Path $content $name)
Get-ChildItem $content -Filter "lastlight_sync_*.rbxm" | Where-Object Name -ne $name | Remove-Item
Write-Output "rbxasset://$name"
