#!/usr/bin/env bash
# The webhook-sender repository as a git work tree whose team planning.yaml turns native suggestions off.
set -euo pipefail

src="$(dirname "${BASH_SOURCE[0]}")/../fixtures/webhook-sender"
(cd "$src" && find . -type f -name '*.txt') | while read -r f; do
  mkdir -p "$(dirname "$f")"
  cp "$src/$f" "${f%.txt}"
done
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/planning.yaml
