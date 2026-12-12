#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCREEN="$SCRIPT_DIR/lib/rule-frontmatter.awk"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
rule-frontmatter-check.sh — flag .claude/rules/*.md front matter Claude Code ignores.

Usage: rule-frontmatter-check.sh [--count|--help]

  (no arg)   print one FAIL line per finding; exit 0
  --count    print the integer finding count only; exit 0
  --help     this message

RF1 = a rule scoped with globs:, applyTo:, alwaysApply: or path: and no paths:.
RF2 = front matter that does not parse. Claude Code reads only paths: to scope
a rule and ignores front matter it cannot parse, so either rule loads in every
session. Rules are read recursively under the repository's .claude/rules/.
Each finding names the file's provenance (local or synced). Read-only: never
rewrites a rule. Advisory — always exits 0.
EOF
  exit 0
fi

mode="report"
[[ "${1:-}" == "--count" ]] && mode="count"

[[ -f "$SCREEN" ]] || {
  echo "rule-frontmatter-check: front matter screen not found at $SCREEN" >&2
  exit 1
}

repo_root=$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')
[[ -n "$repo_root" ]] && { cd "$repo_root" || exit 1; }

route_for() {
  local owner signal upstream
  IFS=$'\t' read -r owner signal upstream < <(bash "$SCRIPT_DIR/file-provenance.sh" "$1")
  if [[ "$owner" == "synced" ]]; then
    printf "synced (%s, upstream: %s): fix at the sync's source, not here; a downstream edit is overwritten by the next sync" "$signal" "$upstream"
  else
    printf 'local: %s' "$2"
  fi
}

findings=()
if [[ -d .claude/rules ]]; then
  while IFS= read -r file; do
    [[ -n "$file" ]] || continue
    while IFS=$'\t' read -r line kind detail; do
      [[ -n "$kind" ]] || continue
      if [[ "$kind" == "ignored-key" ]]; then
        findings+=("FAIL [RF1]: ${file}:${line} scopes with ${detail}:, which Claude Code ignores (it reads only paths:), so the rule loads in every session ($(route_for "$file" "scope it with a paths: list, or remove ${detail}: if it should load everywhere")).")
      else
        findings+=("FAIL [RF2]: ${file}:${line} front matter does not parse (${detail}), so Claude Code ignores it and loads the rule in every session ($(route_for "$file" "fix the YAML between the --- markers")).")
      fi
    done < <(awk -f "$SCREEN" "$file" 2>/dev/null)
  done < <(find -L .claude/rules -type f -name '*.md' 2>/dev/null | LC_ALL=C sort)
fi

if [[ "$mode" == "count" ]]; then
  printf '%s\n' "${#findings[@]}"
  exit 0
fi

if [[ "${#findings[@]}" -eq 0 ]]; then
  echo "No rule front matter that Claude Code ignores."
else
  printf '%s\n' "${findings[@]}"
fi
exit 0
