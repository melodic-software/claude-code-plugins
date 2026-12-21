#!/usr/bin/env bash
# test-scope: .github/actions/setup-pinned-shfmt/action.yml .github/actions/setup-pinned-shfmt/install-shfmt.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
ACTION="$ROOT/.github/actions/setup-pinned-shfmt/action.yml"
SCRIPT="$ROOT/.github/actions/setup-pinned-shfmt/install-shfmt.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

# shellcheck disable=SC2016 # literal GitHub Actions variable in workflow line
if grep -qF 'run: bash "$GITHUB_ACTION_PATH/install-shfmt.sh"' "$ACTION"; then
  ok "action.yml invokes install-shfmt.sh"
else
  fail "action.yml does not invoke install-shfmt.sh"
fi

out="$(RUNNER_OS=macOS RUNNER_ARCH=ARM64 GITHUB_PATH="$TMP_ROOT/path" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::setup-pinned-shfmt supports Linux (X64/ARM64) and Windows (X64) runners, not macOS/ARM64"* ]]; then
  ok "unsupported runner OS fails closed with an error annotation"
else
  fail "unsupported runner OS: rc=$rc out='$out'"
fi

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN"
cat >"$BIN/curl" <<'SH'
#!/usr/bin/env bash
out=""
while [ $# -gt 0 ]; do
  if [ "$1" = -o ]; then out=$2; shift; fi
  shift
done
printf '#!/usr/bin/env bash\necho v3.14.1\n' >"$out"
SH
cat >"$BIN/sha256sum" <<'SH'
#!/usr/bin/env bash
cat >/dev/null
exit 0
SH
chmod +x "$BIN/curl" "$BIN/sha256sum"

install_dir="$TMP_ROOT/install"
cache_dir="$TMP_ROOT/cache"
gh_path="$TMP_ROOT/github-path"
: >"$gh_path"
out="$(PATH="$BIN:$PATH" RUNNER_OS=Linux RUNNER_ARCH=X64 BIN_DIR="$install_dir" CACHE_DIR="$cache_dir" \
  GITHUB_PATH="$gh_path" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -x "$install_dir/shfmt" && -f "$cache_dir/shfmt_v3.14.1_linux_amd64" && "$(cat "$gh_path")" == "$install_dir" ]]; then
  ok "Linux X64 install caches binary, installs executable shfmt, and appends bin dir to GITHUB_PATH"
else
  fail "Linux X64 cached install failed: rc=$rc out='$out'"
fi

install_dir_arm="$TMP_ROOT/install-arm"
: >"$gh_path"
out="$(PATH="$BIN:$PATH" RUNNER_OS=Linux RUNNER_ARCH=ARM64 BIN_DIR="$install_dir_arm" CACHE_DIR="$cache_dir" \
  GITHUB_PATH="$gh_path" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -x "$install_dir_arm/shfmt" && -f "$cache_dir/shfmt_v3.14.1_linux_arm64" && "$(cat "$gh_path")" == "$install_dir_arm" ]]; then
  ok "Linux ARM64 install caches arm64 binary separately and installs executable shfmt"
else
  fail "Linux ARM64 cached install failed: rc=$rc out='$out'"
fi

cat >"$BIN/curl" <<'SH'
#!/usr/bin/env bash
echo "curl should not run on cache hit" >&2
exit 99
SH
chmod +x "$BIN/curl"

install_dir2="$TMP_ROOT/install2"
: >"$gh_path"
out="$(PATH="$BIN:$PATH" RUNNER_OS=Linux RUNNER_ARCH=X64 BIN_DIR="$install_dir2" CACHE_DIR="$cache_dir" \
  GITHUB_PATH="$gh_path" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -x "$install_dir2/shfmt" ]]; then
  ok "cache hit reuses cached shfmt without invoking curl"
else
  fail "cache hit failed: rc=$rc out='$out'"
fi

test_harness::report
