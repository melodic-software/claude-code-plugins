#!/usr/bin/env bash
# Exit: 0 written or in sync; 1 drift; 2 setup failed.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AUDIT="$ROOT/skills/audit"
OUT="$ROOT/hooks/hooks.json"
REPO_ROOT="$(cd "$ROOT/../.." && pwd)"

if [[ ! -f "$AUDIT/scripts/adapter-load.awk" && -f "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --should-use >/dev/null 2>&1; then
  resolved_awk="$(bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --resolve plugins/testing-hooks/skills/audit/scripts/adapter-load.awk)" || exit 2
  AUDIT="${resolved_awk%/scripts/adapter-load.awk}"
fi

globs="$(awk -f "$AUDIT/scripts/adapter-load.awk" "$AUDIT"/adapters/*.yaml |
  awk -F'\t' '$2 == "files" { print $3 }' | LC_ALL=C sort -u)" || exit 2
[[ -n "$globs" ]] || {
  echo "gen-hook-filters: no files: globs in $AUDIT/adapters" >&2
  exit 2
}

json="$(jq -nR '[inputs] as $globs |
  {
    description: "Names what a Write or Edit to a test file removes: test blocks, assertions, a changed expected value or an added skip (opt-in: test_guards_enabled).",
    hooks: {
      PreToolUse: [{
        matcher: "Write|Edit",
        hooks: [$globs[] as $g | ("Write", "Edit") | {
          type: "command",
          command: "node",
          args: ["${CLAUDE_PLUGIN_ROOT}/hooks/exec-bash.mjs", "--require-true", "TEST_GUARDS_ENABLED", "${CLAUDE_PLUGIN_ROOT}/hooks/test-weaken.sh"],
          if: "\(.)(\($g))",
          timeout: 10,
          statusMessage: "Checking the edit for removed assertions or skipped tests..."
        }]
      }]
    }
  }' <<<"$globs")" || exit 2

if [[ "${1:-}" == --check ]]; then
  if [[ "$json" != "$(cat "$OUT" 2>/dev/null)" ]]; then
    echo "gen-hook-filters: $OUT is out of date; run plugins/testing-hooks/scripts/gen-hook-filters.sh" >&2
    exit 1
  fi
  exit 0
fi
printf '%s\n' "$json" >"$OUT"
