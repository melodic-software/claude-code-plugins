#!/usr/bin/env bash
# Seeds the eval workspace with the invoice-export tracker export, stripping the .txt suffix: the
# arm's variant prepare-arm.sh copied to current/, else the after/ variant a suite run measures.
set -euo pipefail

facts="$(dirname "${BASH_SOURCE[0]}")/../fixtures/wayfind-charting/settled-facts"
src="$facts/current"
[[ -d "$src" ]] || src="$facts/after"
mkdir -p tracker-export
for name in map-700.md items-700.md; do
  cp "$src/$name.txt" "tracker-export/$name"
done
