#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/setup-python-toolchains.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/setup-python-toolchains.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/plugins/animation" "$TMP/repo/plugins/playwright/skills/demo-video" \
  "$TMP/repo/lib/media-render" "$TMP/repo/plugins/harness-ops/skills/inventory/scripts" \
  "$TMP/repo/.github/scripts/lib" "$TMP/repo/node_modules/playwright" "$TMP/bin" "$TMP/home" "$TMP/rt"

for d in plugins/animation plugins/playwright/skills/demo-video lib/media-render; do
  printf 'pkg==1.0.0\n' >"$TMP/repo/$d/requirements.in"
  printf 'pkg==1.0.0\n' >"$TMP/repo/$d/requirements.txt"
done
printf 'echo install-ffmpeg >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/.github/scripts/lib/install-pinned-ffmpeg.sh"
printf 'echo install-duckdb $* >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/.github/scripts/lib/install-pinned-duckdb.sh"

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
cat >"$TMP/bin/sha256sum" <<EOF
#!/usr/bin/env bash
cat >/dev/null
printf 'sha256sum\n' >>"$TMP/calls.log"
EOF
cat >"$TMP/bin/gunzip" <<EOF
#!/usr/bin/env bash
printf 'gunzip %s\n' "\$*" >>"$TMP/calls.log"
target="\${!#}"
printf 'duckdb\n' >"\${target%.gz}"
EOF
chmod +x "$TMP/bin/"*

mkdir -p "$TMP/home/.cache/ci-tools"
printf 'gz\n' >"$TMP/home/.cache/ci-tools/duckdb-v1.5.5.gz"

: >"$TMP/calls.log"
: >"$TMP/ghpath"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" GITHUB_WORKSPACE="$TMP/repo" GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=false \
  bash -c 'cd "$1" && bash "$2" "$3"' _ "$TMP/repo" "$SCRIPT" "animation inventory demovideo mediarender duckdb" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qF 'npm ci' "$TMP/calls.log" &&
  grep -qF 'python -m pip install --user --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt --requirement plugins/animation/requirements.txt --requirement plugins/playwright/skills/demo-video/requirements.txt --requirement lib/media-render/requirements.txt' "$TMP/calls.log" &&
  grep -qF 'python -m playwright install --only-shell chromium' "$TMP/calls.log" &&
  grep -qF 'node node_modules/playwright/cli.js install --only-shell chromium' "$TMP/calls.log" &&
  grep -qF 'python plugins/harness-ops/skills/inventory/scripts/parser_reader.py --install' "$TMP/calls.log" &&
  grep -qF 'install-ffmpeg' "$TMP/calls.log" &&
  grep -qF 'install-duckdb' "$TMP/calls.log" &&
  grep -qF "$TMP/repo/node_modules/.bin" "$TMP/ghpath" &&
  grep -qF "$TMP/home/.local/bin" "$TMP/ghpath"; then
  ok "installs animation, demovideo, mediarender, duckdb, inventory parser, ffmpeg, and updates GITHUB_PATH"
else
  bad "installs animation, demovideo, mediarender, duckdb, inventory parser, ffmpeg, and updates GITHUB_PATH" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" GITHUB_WORKSPACE="$TMP/repo" GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=true \
  bash -c 'cd "$1" && bash "$2" "$3"' _ "$TMP/repo" "$SCRIPT" "animation mediarender" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qF 'node node_modules/playwright/cli.js install --only-shell chromium' "$TMP/calls.log" &&
  grep -qF 'python -m playwright install --only-shell chromium' "$TMP/calls.log" &&
  ! grep -qF 'parser_reader.py' "$TMP/calls.log"; then
  ok "runs idempotent Playwright installs on cache hit and skips unrequested inventory parser"
else
  bad "runs idempotent Playwright installs on cache hit and skips unrequested inventory parser" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" GITHUB_WORKSPACE="$TMP/repo" GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=false \
  bash -c 'cd "$1" && bash "$2" ""' _ "$TMP/repo" "$SCRIPT" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'python -m pip install --user --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt' "$TMP/calls.log" &&
  ! grep -qE 'plugins/animation/requirements\.txt|demo-video/requirements\.txt|media-render/requirements\.txt|install-ffmpeg|duckdb' "$TMP/calls.log"; then
  ok "base-only invocation skips optional toolchains"
else
  bad "base-only invocation skips optional toolchains" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

for stale_dir in plugins/animation plugins/playwright/skills/demo-video lib/media-render; do
  printf 'pkg==2.0.0\n' >"$TMP/repo/$stale_dir/requirements.in"
  out="$(PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" GITHUB_WORKSPACE="$TMP/repo" \
    bash -c 'cd "$1" && bash "$2" ""' _ "$TMP/repo" "$SCRIPT" 2>&1)"
  rc=$?
  if [[ "$rc" -eq 1 && "$out" == *"::error::$stale_dir/requirements.txt lacks pkg==2.0.0 from requirements.in; regenerate the lock"* ]]; then
    ok "fails when $stale_dir/requirements.txt is stale against requirements.in"
  else
    bad "fails when $stale_dir/requirements.txt is stale against requirements.in" "rc=$rc out=$out"
  fi
  printf 'pkg==1.0.0\n' >"$TMP/repo/$stale_dir/requirements.in"
done

test_harness::report
