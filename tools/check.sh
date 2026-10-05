#!/usr/bin/env bash
# One command for "is the tree healthy?": formatting, lint, module sizes, and (with --tests) the Luau tests.
#   tools/check.sh              format check + lint + size check   (the pre-commit hook runs this)
#   tools/check.sh --tests      ...plus the unit tests
#   tools/check.sh --all        ...plus the 300 s integration run
#   tools/check.sh --fix        apply StyLua formatting first
# Tools are found on PATH, or set STYLUA / SELENE / LUAU (and PYTHON for the integration run) to their binaries.
set -euo pipefail
cd "$(dirname "$0")/.."
STYLUA="${STYLUA:-stylua}"
SELENE="${SELENE:-selene}"
export LUAU="${LUAU:-luau}"
mode="${1:-}"

step() { printf '\n== %s ==\n' "$1"; }

if [ "$mode" = "--fix" ]; then
	step "stylua (apply)"
	"$STYLUA" src tests tools
fi

step "stylua (format check)"
"$STYLUA" --check src tests tools

step "selene (lint)"
# The Roblox standard library file is generated on demand and not committed.
[ -f roblox.yml ] || "$SELENE" generate-roblox-std
"$SELENE" src --display-style=quiet

step "module sizes"
bash tools/check-size.sh

if [ "$mode" = "--tests" ] || [ "$mode" = "--all" ]; then
	step "unit tests"
	bash tools/run-tests.sh
fi
if [ "$mode" = "--all" ]; then
	step "integration run (300 s of bot play)"
	bash tools/run-tests.sh --integration 300
fi

printf '\nall checks passed\n'
