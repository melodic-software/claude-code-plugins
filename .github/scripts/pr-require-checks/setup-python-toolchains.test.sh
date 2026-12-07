#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/setup-python-toolchains.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/setup-python-toolchains.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/plugins/animation" "$TMP/repo/plugins/harness-ops/skills/inventory/scripts" \
  "$TMP/repo/node_modules/playwright" "$TMP/bin" "$TMP/home"

printf 'pkg==1.0.0\n' >"$TMP/repo/plugins/animation/requirements.in"
printf 'pkg==1.0.0\n' >"$TMP/repo/plugins/animation/requirements.txt"

cat >"$TMP/bin/npm" <<EOF
#!/usr/bin/env bash
printf 'npm %s\n' "\$*" >>"$TMP/calls.log"
EOF
cat >"$TMP/bin/python" <<EOF
#!/usr/bin/env bash
printf 'python %s\n' "\$*" >>"$TMP/calls.log"
EOF
cat >"$TMP/bin/node" <<EOF
#!/usr/bin/env bash
printf 'node %s\n' "\$*" >>"$TMP/calls.log"
EOF
chmod +x "$TMP/bin/"*

: >"$TMP/calls.log"
: >"$TMP/ghpath"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" GITHUB_WORKSPACE="$TMP/repo" GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=false \
  bash -c 'cd "$1" && bash "$2" "$3"' _ "$TMP/repo" "$SCRIPT" "animation inventory" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qF 'npm ci' "$TMP/calls.log" &&
  grep -qF 'python -m pip install --user --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt --requirement plugins/animation/requirements.txt' "$TMP/calls.log" &&
  grep -qF 'node node_modules/playwright/cli.js install --only-shell chromium' "$TMP/calls.log" &&
  grep -qF 'python plugins/harness-ops/skills/inventory/scripts/parser_reader.py --install' "$TMP/calls.log" &&
  grep -qF "$TMP/repo/node_modules/.bin" "$TMP/ghpath" &&
  grep -qF "$TMP/home/.local/bin" "$TMP/ghpath"; then
  ok "installs animation, chromium on cache miss, inventory parser, and updates GITHUB_PATH"
else
  bad "installs animation, chromium on cache miss, inventory parser, and updates GITHUB_PATH" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" GITHUB_WORKSPACE="$TMP/repo" GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=true \
  bash -c 'cd "$1" && bash "$2" "$3"' _ "$TMP/repo" "$SCRIPT" "animation" >"$TMP/hit.out"
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qF 'The Playwright browser cache hit; no Chromium download.' "$TMP/hit.out" &&
  ! grep -qF 'node_modules/playwright/cli.js' "$TMP/calls.log" &&
  ! grep -qF 'parser_reader.py' "$TMP/calls.log"; then
  ok "skips chromium download on cache hit and skips unrequested inventory parser"
else
  bad "skips chromium download on cache hit and skips unrequested inventory parser" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" GITHUB_WORKSPACE="$TMP/repo" GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=false \
  bash -c 'cd "$1" && bash "$2" ""' _ "$TMP/repo" "$SCRIPT" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'python -m pip install --user --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt' "$TMP/calls.log" &&
  ! grep -qF 'plugins/animation/requirements.txt' "$TMP/calls.log"; then
  ok "base-only invocation skips optional toolchains"
else
  bad "base-only invocation skips optional toolchains" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

printf 'pkg==2.0.0\n' >"$TMP/repo/plugins/animation/requirements.in"
out="$(PATH="$TMP/bin:$PATH" HOME="$TMP/home" GITHUB_WORKSPACE="$TMP/repo" \
  bash -c 'cd "$1" && bash "$2" ""' _ "$TMP/repo" "$SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 && "$out" == *"::error::plugins/animation/requirements.txt lacks pkg==2.0.0 from requirements.in; regenerate the lock"* ]]; then
  ok "fails when animation requirements.txt is stale against requirements.in"
else
  bad "fails when animation requirements.txt is stale against requirements.in" "rc=$rc out=$out"
fi

test_harness::report
