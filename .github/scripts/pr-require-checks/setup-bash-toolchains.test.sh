#!/usr/bin/env bash
# test-scope: .github/scripts/lib/install-pinned-duckdb.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/setup-bash-toolchains.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/plugins/animation" "$TMP/repo/plugins/playwright/skills/demo-video" \
  "$TMP/repo/lib/media-render" "$TMP/repo/plugins/explainer-video" \
  "$TMP/repo/.github/scripts/pr-require-checks" "$TMP/repo/.github/scripts/lib" \
  "$TMP/repo/plugins/harness-ops/skills/inventory/scripts" \
  "$TMP/repo/plugins/testing/skills/check-visual-parity/scripts" \
  "$TMP/repo/node_modules/playwright" "$TMP/bin" "$TMP/home" "$TMP/rt"

for d in plugins/animation plugins/playwright/skills/demo-video lib/media-render; do
  printf 'pkg==1.0.0\n' >"$TMP/repo/$d/requirements.in"
  printf 'pkg==1.0.0\n' >"$TMP/repo/$d/requirements.txt"
done
printf 'playwright==1.50.0\n' >>"$TMP/repo/lib/media-render/requirements.in"
printf 'playwright==1.50.0\n' >>"$TMP/repo/lib/media-render/requirements.txt"
printf 'playwright==1.50.0\n' >"$TMP/repo/plugins/explainer-video/requirements.in"
: >"$TMP/calls.log"
printf 'echo relock-check >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/.github/scripts/pr-require-checks/dependency-relock.mjs"
printf 'echo install-lefthook >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/.github/scripts/pr-require-checks/install-lefthook.sh"
printf 'echo install-ffmpeg >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/.github/scripts/lib/install-pinned-ffmpeg.sh"
cp "$ROOT/.github/scripts/lib/install-pinned-duckdb.sh" "$TMP/repo/.github/scripts/lib/install-pinned-duckdb.sh"
printf 'echo install-inventory >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/plugins/harness-ops/skills/inventory/scripts/parser_reader.py"
printf 'echo install-visualcheck $* >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/plugins/testing/skills/check-visual-parity/scripts/visual-compare.sh"
printf 'echo node-playwright $* >>"%s/calls.log"\n' "$TMP" >"$TMP/repo/node_modules/playwright/cli.js"

cat >"$TMP/bin/node" <<EOF
#!/usr/bin/env bash
printf 'node %s\n' "\$*" >>"$TMP/calls.log"
EOF
cat >"$TMP/bin/npm" <<EOF
#!/usr/bin/env bash
printf 'npm %s\n' "\$*" >>"$TMP/calls.log"
EOF
cat >"$TMP/bin/python" <<EOF
#!/usr/bin/env bash
printf 'python %s\n' "\$*" >>"$TMP/calls.log"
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
printf 'gz\n' >"$TMP/home/.cache/ci-tools/duckdb-v1.5.5-amd64.gz"
printf 'gz\n' >"$TMP/home/.cache/ci-tools/duckdb-v1.5.5-arm64.gz"

PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" RUNNER_ARCH=X64 GITHUB_WORKSPACE="$TMP/repo" \
  GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=false \
  bash -c 'cd "$1" && bash "$2" "$3"' _ "$TMP/repo" "$SCRIPT" "animation inventory duckdb visualcheck browser lefthook demovideo mediarender" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'npm install --no-save @anthropic-ai/claude-code@latest' "$TMP/calls.log" &&
  grep -qF 'python -m pip install --user --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt --requirement plugins/animation/requirements.txt --requirement plugins/playwright/skills/demo-video/requirements.txt --requirement lib/media-render/requirements.txt' "$TMP/calls.log" &&
  grep -qF 'node node_modules/playwright/cli.js install --only-shell chromium' "$TMP/calls.log" &&
  grep -qF 'python -m playwright install --only-shell chromium' "$TMP/calls.log" &&
  grep -qF 'install-ffmpeg' "$TMP/calls.log" &&
  grep -qF 'install-lefthook' "$TMP/calls.log" &&
  grep -qF 'install-visualcheck install --deps-dir .work' "$TMP/calls.log" &&
  grep -qF "$TMP/rt/duckdb" "$TMP/ghpath" &&
  grep -qF "$TMP/home/.local/bin" "$TMP/ghpath"; then
  ok "installs every requested toolchain and updates GITHUB_PATH"
else
  bad "installs every requested toolchain and updates GITHUB_PATH (X64)" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
: >"$TMP/ghpath"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" RUNNER_ARCH=ARM64 GITHUB_WORKSPACE="$TMP/repo" \
  GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=true \
  bash -c 'cd "$1" && bash "$2" "$3"' _ "$TMP/repo" "$SCRIPT" "duckdb" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qF "$TMP/rt/duckdb" "$TMP/ghpath"; then
  ok "installs ARM64 cached DuckDB and updates GITHUB_PATH"
else
  bad "installs ARM64 cached DuckDB and updates GITHUB_PATH" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
: >"$TMP/ghpath"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" GITHUB_WORKSPACE="$TMP/repo" \
  GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=true \
  bash -c 'cd "$1" && bash "$2" ""' _ "$TMP/repo" "$SCRIPT" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qF 'python -m pip install --user --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt' "$TMP/calls.log" &&
  ! grep -qE 'install-(ffmpeg|lefthook|visualcheck)|node_modules/playwright/cli\.js|duckdb' "$TMP/calls.log"; then
  ok "base-only invocation skips conditional toolchains"
else
  bad "base-only invocation skips conditional toolchains" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

: >"$TMP/calls.log"
: >"$TMP/ghpath"
PATH="$TMP/bin:$PATH" HOME="$TMP/home" RUNNER_TEMP="$TMP/rt" GITHUB_WORKSPACE="$TMP/repo" \
  GITHUB_PATH="$TMP/ghpath" PLAYWRIGHT_CACHE_HIT=true \
  bash -c 'cd "$1" && bash "$2" "$3"' _ "$TMP/repo" "$SCRIPT" "browser mediarender" >/dev/null
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qF 'python -m playwright install --only-shell chromium' "$TMP/calls.log" &&
  grep -qF 'node node_modules/playwright/cli.js install --only-shell chromium' "$TMP/calls.log"; then
  ok "mediarender and browser run idempotent Playwright installs even on cache hit"
else
  bad "mediarender and browser run idempotent Playwright installs even on cache hit" "rc=$rc log=$(tr '\n' '|' <"$TMP/calls.log")"
fi

test_harness::report
