#!/usr/bin/env bash
# test-scope: plugins/actionlint/lib/prerequisites.mjs plugins/actionlint/prerequisites.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE CLAUDE_PLUGIN_OPTION_ACTIONLINT_ENABLED
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

command -v node >/dev/null 2>&1 || {
  echo "SKIP: node not on PATH -- actionlint prerequisites tests skipped"
  exit 0
}
if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  echo "SKIP: the probe cases run git alone on PATH, which Git for Windows cannot"
  exit 0
fi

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

PROBE_DIR="$(mktemp -d)"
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
