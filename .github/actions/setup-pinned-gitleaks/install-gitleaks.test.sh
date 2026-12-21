#!/usr/bin/env bash
# test-scope: .github/actions/setup-pinned-gitleaks/action.yml .github/actions/setup-pinned-gitleaks/install-gitleaks.sh
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
ACTION="$ROOT/.github/actions/setup-pinned-gitleaks/action.yml"
SCRIPT="$ROOT/.github/actions/setup-pinned-gitleaks/install-gitleaks.sh"

# shellcheck disable=SC1091 # resolved via repo toplevel to avoid deep parent traversal
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

# shellcheck disable=SC2016 # literal GitHub Actions variable in workflow line
if grep -qF 'run: bash "$GITHUB_ACTION_PATH/install-gitleaks.sh"' "$ACTION"; then
  ok "action.yml invokes install-gitleaks.sh"
else
  fail "action.yml does not invoke install-gitleaks.sh"
fi

out="$(RUNNER_OS=macOS RUNNER_ARCH=ARM64 GITHUB_PATH="$TMP_ROOT/path" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::setup-pinned-gitleaks supports Linux (X64/ARM64) and Windows (X64) runners, not macOS/ARM64"* ]]; then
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
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
printf '#!/usr/bin/env bash\necho 8.30.1\n' >"$stage/gitleaks"
chmod +x "$stage/gitleaks"
tar -czf "$out" -C "$stage" gitleaks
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
if [[ $rc -eq 0 && -x "$install_dir/gitleaks" && -f "$cache_dir/gitleaks_8.30.1_linux_x64.tar.gz" && "$(cat "$gh_path")" == "$install_dir" ]]; then
  ok "Linux X64 install caches archive, installs executable gitleaks, and appends bin dir to GITHUB_PATH"
else
  fail "Linux X64 cached install failed: rc=$rc out='$out'"
fi

install_dir_arm="$TMP_ROOT/install-arm"
: >"$gh_path"
out="$(PATH="$BIN:$PATH" RUNNER_OS=Linux RUNNER_ARCH=ARM64 BIN_DIR="$install_dir_arm" CACHE_DIR="$cache_dir" \
  GITHUB_PATH="$gh_path" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -x "$install_dir_arm/gitleaks" && -f "$cache_dir/gitleaks_8.30.1_linux_arm64.tar.gz" && "$(cat "$gh_path")" == "$install_dir_arm" ]]; then
  ok "Linux ARM64 install caches arm64 archive and installs executable gitleaks"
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
if [[ $rc -eq 0 && -x "$install_dir2/gitleaks" ]]; then
  ok "cache hit reuses cached gitleaks without invoking curl"
else
  fail "cache hit failed: rc=$rc out='$out'"
fi

cat >"$BIN/sha256sum" <<'SH'
#!/usr/bin/env bash
cat >/dev/null
echo "checksum mismatch" >&2
exit 1
SH
chmod +x "$BIN/sha256sum"

install_dir3="$TMP_ROOT/install3"
: >"$gh_path"
out="$(PATH="$BIN:$PATH" RUNNER_OS=Linux RUNNER_ARCH=X64 BIN_DIR="$install_dir3" CACHE_DIR="$cache_dir" \
  GITHUB_PATH="$gh_path" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && ! -e "$install_dir3/gitleaks" ]]; then
  ok "checksum mismatch fails closed and installs nothing into BIN_DIR"
else
  fail "checksum mismatch should fail closed: rc=$rc out='$out'"
fi

test_harness::report
