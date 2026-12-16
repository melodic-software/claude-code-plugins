#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-windows-hook-tools.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-windows-hook-tools.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/pybin" "$TMP/gobin" "$TMP/repo/.github" "$TMP/rt"
cat >"$TMP/repo/.github/requirements-ci.txt" <<'EOF'
pyyaml==6.0.2
ruff==0.15.0 \
    --hash=sha256:rrr
pygments==2.19.2 \
    --hash=sha256:ppp
EOF
cat >"$TMP/repo/.github/requirements-windows-hook-tools.txt" <<'EOF'
yamllint==1.37.0 \
    --hash=sha256:yyy
EOF
cat >"$TMP/pybin/python" <<EOF
#!/usr/bin/env bash
printf 'py %s\n' "\$*" >>"$TMP/calls.log"
exit "\${FAIL_PIP:-0}"
EOF
printf 'fake-exe\n' >"$TMP/pybin/python.exe"
cat >"$TMP/gobin/go" <<EOF
#!/usr/bin/env bash
printf 'go %s:%s\n' "\${GOBIN:-}" "\$*" >>"$TMP/calls.log"
exit "\${FAIL_GO:-0}"
EOF
chmod +x "$TMP/pybin/python" "$TMP/gobin/go"

: >"$TMP/calls.log"
: >"$TMP/path"
(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/pybin:$TMP/gobin:/usr/bin:/bin" RUNNER_TEMP="$TMP/rt" GITHUB_PATH="$TMP/path" GOIMPORTS_VERSION="v0.39.0" bash "$SCRIPT" ruff pygments
)
rc=$?
if [[ "$rc" -eq 0 && -f "$TMP/pybin/python3.exe" ]] &&
  grep -qF 'ruff==0.15.0' "$TMP/rt/hook-tools-requirements.txt" &&
  grep -qF 'yamllint==1.37.0' "$TMP/rt/hook-tools-requirements.txt" &&
  ! grep -qF 'pyyaml' "$TMP/rt/hook-tools-requirements.txt" &&
  grep -qxF "go $TMP/rt/gobin:install golang.org/x/tools/cmd/goimports@v0.39.0" "$TMP/calls.log" &&
  grep -qxF "$TMP/rt/gobin" "$TMP/path"; then
  ok "creates python3.exe shim, combines requirements, installs goimports, and updates GITHUB_PATH"
else
  bad "creates python3.exe shim, combines requirements, installs goimports, and updates GITHUB_PATH" "rc=$rc calls=$(cat "$TMP/calls.log")"
fi

(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/pybin:$TMP/gobin:/usr/bin:/bin" FAIL_GO=1 RUNNER_TEMP="$TMP/rt" GITHUB_PATH="$TMP/path" GOIMPORTS_VERSION="v0.39.0" bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "fails closed when go install fails"
else
  bad "fails closed when go install fails" "rc=$rc"
fi

test_harness::report
