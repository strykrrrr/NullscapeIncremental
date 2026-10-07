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
for f in src/shared/BigNum src/shared/Formatter src/shared/Config src/shared/ConfigWorld src/shared/ConfigFeel src/shared/ConfigVFX src/shared/VFXMath src/shared/UpgradeMath src/shared/Multipliers src/shared/EconomyMath src/shared/TileGen src/shared/TileGeometry src/shared/TilePieces src/shared/TilePlacement src/shared/RoundLogic src/shared/MovementMath src/shared/Momentum src/shared/ClassMath src/shared/ItemMath src/shared/EnemyLogic src/shared/CurseMath src/shared/OfferLogic src/shared/PrestigeMath src/shared/OfflineMath src/shared/GiftMath src/shared/BadgeLogic src/shared/EventMath src/shared/PartyMath src/shared/TutorialSteps src/shared/AltarLogic src/shared/WardenLogic src/shared/SurgeMath src/shared/DeathLogic src/shared/CharacterController src/shared/PoseMath src/shared/TrialMath src/shared/SpriteShapes src/shared/ContactMath src/shared/GiftWire src/shared/GiftGrid src/shared/CameraFeelMath src/shared/GiftPattern; do
	sed -E 's/require\(script\.Parent\.([A-Za-z]+)\)/require(".\/\1")/' "$f.luau" > "$OUT/shared/$(basename "$f").luau"
done
for m in TileGen OfferLogic; do sed -i '1i local Random = require("../tests/RandomShim")' "$OUT/shared/$m.luau"; done
cp tests/*.luau "$OUT/tests/"
cp tools/Simulator.luau "$OUT/tools/"
"$LUAU" "$OUT/tests/run.luau"
if [ "${1:-}" = "--sim" ]; then
	"$LUAU" "$OUT/tools/Simulator.luau"
fi
if [ "${1:-}" = "--integration" ]; then
	# Boots the real server/client scripts on a mock Roblox API and plays a bot through rounds.
	python3 tools/bundle.py . "$OUT/bundle.luau"
	mkdir -p "$OUT/harness"
	cp tools/harness/*.luau "$OUT/harness/"
	cp tests/Integration.luau "$OUT/Integration.luau"
	"$LUAU" "$OUT/Integration.luau" -a "${2:-600}"
fi
