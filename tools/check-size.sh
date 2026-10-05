#!/usr/bin/env bash
# Flags oversized modules. Limit: 600 lines per .luau file under src/.
#   - a file over the limit that is not in tools/size-baseline.txt fails the check
#   - a baselined file may shrink but never grow (the baseline is a ratchet: lower its number when you split a file)
#   - files over 400 lines are listed as a heads-up (see docs/ARCHITECTURE.md for the proposed splits)
set -euo pipefail
cd "$(dirname "$0")/.."
LIMIT=600
WARN=400
BASELINE="tools/size-baseline.txt"
status=0

declare -A allowed
if [ -f "$BASELINE" ]; then
	while read -r count path; do
		[ -z "${count:-}" ] || [[ "$count" == \#* ]] && continue
		allowed["$path"]=$count
	done < <(sed 's/\r$//' "$BASELINE") # the baseline may have CRLF endings after a checkout
fi

while read -r lines path; do
	if [ "$lines" -gt "$LIMIT" ]; then
		cap="${allowed[$path]:-}"
		if [ -z "$cap" ]; then
			echo "TOO BIG   $path: $lines lines (limit $LIMIT). Split it, or justify it in $BASELINE."
			status=1
		elif [ "$lines" -gt "$cap" ]; then
			echo "GREW      $path: $lines lines, baseline $cap. Oversized files may only shrink."
			status=1
		else
			echo "oversize  $path: $lines lines (baseline $cap) - split planned in docs/ARCHITECTURE.md"
		fi
	elif [ "$lines" -gt "$WARN" ]; then
		echo "large     $path: $lines lines (watch: over $WARN)"
	fi
done < <(find src -name "*.luau" -print0 | xargs -0 wc -l | grep -v " total$" | sort -rn)

if [ "$status" -eq 0 ]; then
	echo "size check: ok (limit $LIMIT lines per module)"
fi
exit "$status"
