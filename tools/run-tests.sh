#!/usr/bin/env bash
# Runs the pure-Luau tests (shared modules only) with the standalone Luau CLI.
# Roblox modules require siblings via `script.Parent.X`; this copies them to a temp dir with
# those requires rewritten to relative paths. Set LUAU to the `luau` binary if it is not on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
LUAU="${LUAU:-luau}"
ANALYZE="${LUAU_ANALYZE:-luau-analyze}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
mkdir -p "$OUT/shared" "$OUT/tests" "$OUT/tools"
for f in src/shared/BigNum src/shared/Formatter src/shared/Config src/shared/ConfigWorld src/shared/ConfigFeel src/shared/ConfigVFX src/shared/ConfigRun src/shared/VFXMath src/shared/UpgradeMath src/shared/EconomyMath src/shared/RoundLogic src/shared/GiftLayout src/shared/TileGen src/shared/TileGeometry src/shared/TilePieces src/shared/TilePlacement src/shared/MovementMath src/shared/SurgeMath src/shared/CharacterController src/shared/PoseMath src/shared/ClipMath src/shared/ContactMath src/shared/EdgeMath src/shared/CameraMath src/shared/ParkourMath src/shared/FlowMath src/shared/DistrictGen src/shared/BoonMath; do
	sed -E 's/require\(script\.Parent\.([A-Za-z]+)\)/require(".\/\1")/' "$f.luau" > "$OUT/shared/$(basename "$f").luau"
done
for m in TileGen; do sed -i '1i local Random = require("../tests/RandomShim")' "$OUT/shared/$m.luau"; done
cp tests/*.luau "$OUT/tests/"
"$LUAU" "$OUT/tests/run.luau"
if [ "${1:-}" = "--integration" ]; then
	# Boots the real server/client scripts on a mock Roblox API and plays a bot through rounds.
	python3 tools/bundle.py . "$OUT/bundle.luau"
	mkdir -p "$OUT/harness"
	cp tools/harness/*.luau "$OUT/harness/"
	cp tests/Integration.luau "$OUT/Integration.luau"
	"$LUAU" "$OUT/Integration.luau" -a "${2:-600}"
fi
