# Converts every exported clip (assets/anims/export/*.rbxanim) to .rbxmx and uploads it as an Animation asset, printing
# "ASSET <name> <id>" per clip (paste the ids into Config.Clips.Ids). Loops are the clips listed in $loops.
# Usage: powershell -File tools\anim\publish_all.ps1 <userId> [clip names...]   (no names: every clip)
param([Parameter(Mandatory = $true)][string]$UserId, [string[]]$Names)
$repo = Split-Path (Split-Path $PSScriptRoot)
$export = Join-Path $repo "assets\anims\export"
$loops = @("Idle", "Walk", "Run", "Fall", "Skydive", "Slide", "WallRunR", "WallRunL")
if (-not $Names) { $Names = Get-ChildItem $export -Filter *.rbxanim | ForEach-Object { $_.BaseName } }
foreach ($n in $Names) {
	$args = @((Join-Path $repo "tools\anim\rbxanim_to_rbxmx.py"), (Join-Path $export "$n.rbxanim"), (Join-Path $export "$n.rbxmx"), $n)
	if ($loops -contains $n) { $args += @("--loop", "--priority", "Movement") } else { $args += @("--priority", "Action") }
	py @args | Out-Null
	py (Join-Path $repo "tools\art\upload.py") (Join-Path $export "$n.rbxmx") "Lastlight $n" $UserId
}
