#!/usr/bin/env bash
# test-scope: plugins/actionlint/lib/prerequisites.mjs plugins/actionlint/prerequisites.json plugins/actionlint/git-hooks/entries.json
# test-scope: plugins/actionlint/.claude-plugin/plugin.json plugins/actionlint/git-hooks/adapters.sh plugins/actionlint/git-hooks/lint.sh
# test-scope: plugins/actionlint/lib/git-hooks/check-lib.sh plugins/actionlint/lib/git-hooks/resolve-tool.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDE_PLUGIN_OPTION_ACTIONLINT_ENABLED
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$PLUGIN_ROOT/prerequisites.json"

command -v node >/dev/null 2>&1 || {
  echo "SKIP: node not on PATH -- actionlint prerequisites tests skipped"
  exit 0
}

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

if command -v jq >/dev/null 2>&1; then
  expect "manifest: declares exactly actionlint and node" "actionlint,node" \
    "$(jq -r '.requires | map(.id) | join(",")' "$MANIFEST" | tr -d '\r')"
  expect "manifest: session_probe is gated on actionlint_enabled" "ACTIONLINT_ENABLED" \
    "$(jq -r '.session_probe.run_if_unset_or_true' "$MANIFEST" | tr -d '\r')"
  expect "manifest: actionlint is needed only where a workflow file is" \
    '["**/.github/workflows/*.yml","**/.github/workflows/*.yaml"]' \
    "$(jq -c '.requires[] | select(.id == "actionlint") | .when.config_any' "$MANIFEST" | tr -d '\r')"
  expect "the git-hook entry is a report-only pre-commit entry" "pre-commit false" \
    "$(jq -r '.entries[0] | "\(.event) \(.rewrites)"' "$PLUGIN_ROOT/git-hooks/entries.json" | tr -d '\r')"
else
  echo "SKIP: jq not on PATH -- the manifest cases did not run"
fi

if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  echo "SKIP: the probe cases run git alone on PATH, which Git for Windows cannot"
  echo "actionlint prerequisites: $PASS passed, $FAIL failed"
  ((FAIL == 0))
  exit
fi

PROBE_DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "${PROBE_DIR:?}"' EXIT
ln -s "$(command -v git)" "$PROBE_DIR/git"
PROBE_NODE="$(node -p process.execPath)"
probe_says() {
  local r="$1" f
  shift
  git init -q "$r"
  for f in "$@"; do mkdir -p "$(dirname "$r/$f")" && : >"$r/$f"; done
  git -C "$r" add -- "$@"
  (cd "$r" && printf '{"session_id":"t"}' | env -i PATH="$PROBE_DIR" HOME="$r" CLAUDE_PROJECT_DIR="$r" \
    "$PROBE_NODE" "$PLUGIN_ROOT/lib/prerequisites.mjs" probe "$PLUGIN_ROOT") || echo "probe exited $?"
}
reports() {
  local label="$1" want="$2" got=no out
  shift 2
  out="$(probe_says "$@")"
  [[ "$out" == *"actionlint: actionlint not on the hook PATH"* ]] && got=yes
  [[ "$out" == *"probe exited"* ]] && got="failed: $out"
  expect "$label" "$want" "$got"
}
reports "probe: a root workflow file reports a missing actionlint" yes "$PROBE_DIR/root" .github/workflows/ci.yml
reports "probe: a nested workflow file reports a missing actionlint" yes "$PROBE_DIR/nested" svc/.github/workflows/ci.yaml
reports "probe: a YAML file outside .github/workflows stays quiet" no "$PROBE_DIR/none" .github/dependabot.yml

echo "actionlint prerequisites: $PASS passed, $FAIL failed"
((FAIL == 0))
