#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-windows-hook-tools.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-windows-hook-tools.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

shellcheck_version=$(sed -n 's/^SHELLCHECK_VERSION=//p' "$SCRIPT")
shellcheck_zip="shellcheck-v$shellcheck_version.zip"

mkdir -p "$TMP/pybin" "$TMP/gobin" "$TMP/stubbin" "$TMP/repo/.github" "$TMP/rt" "$TMP/cache"
cat >"$TMP/repo/.github/requirements-ci.txt" <<'EOF'
pyyaml==6.0.2
ruff==0.15.0 \
    --hash=sha256:rrr
pygments==2.19.2 \
    --hash=sha256:ppp
EOF
cat >"$TMP/repo/.github/requirements-windows-hook-tools.txt" <<'EOF'
typos==1.53.0 \
    --hash=sha256:yyy
EOF
cat >"$TMP/pybin/python" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "-c" ]]; then
  exec python3 "\$@"
fi
printf 'py %s\n' "\$*" >>"$TMP/calls.log"
exit "\${FAIL_PIP:-0}"
EOF
printf 'fake-exe\n' >"$TMP/pybin/python.exe"
cat >"$TMP/gobin/go" <<EOF
#!/usr/bin/env bash
printf 'go %s:%s\n' "\${GOBIN:-}" "\$*" >>"$TMP/calls.log"
exit "\${FAIL_GO:-0}"
EOF
cat >"$TMP/stubbin/curl" <<EOF
#!/usr/bin/env bash
out=""
url=""
while [[ \$# -gt 0 ]]; do
  if [[ "\$1" == "-o" ]]; then out="\$2"; shift 2; continue; fi
  url="\$1"
  shift
done
printf 'curl %s\n' "\$url" >>"$TMP/calls.log"
if [[ "\${FAIL_CURL:-0}" -ne 0 ]]; then
  echo "curl should not run on cache hit" >&2
  exit 99
fi
python3 -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("shellcheck.exe", "#!/usr/bin/env bash\necho \"ShellCheck - shell script analysis tool\"\necho \"version: $shellcheck_version\"\n")
' "\$out"
EOF
cat >"$TMP/stubbin/sha256sum" <<EOF
#!/usr/bin/env bash
cat >/dev/null
if [[ "\${FAIL_SHA:-0}" -ne 0 ]]; then
  echo "checksum mismatch" >&2
  exit 1
fi
exit 0
EOF
chmod +x "$TMP/pybin/python" "$TMP/gobin/go" "$TMP/stubbin/curl" "$TMP/stubbin/sha256sum"

: >"$TMP/calls.log"
: >"$TMP/path"
(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/stubbin:$TMP/pybin:$TMP/gobin:/usr/bin:/bin" \
    RUNNER_TEMP="$TMP/rt" GITHUB_PATH="$TMP/path" GOIMPORTS_VERSION="v0.39.0" \
    SHELLCHECK_CACHE_DIR="$TMP/cache" bash "$SCRIPT" ruff pygments
)
rc=$?
if [[ "$rc" -eq 0 && -f "$TMP/pybin/python3.exe" && -x "$TMP/rt/shellcheck-bin/shellcheck.exe" && -f "$TMP/cache/$shellcheck_zip" ]] &&
  grep -qF 'ruff==0.15.0' "$TMP/rt/hook-tools-requirements.txt" &&
  grep -qF 'typos==1.53.0' "$TMP/rt/hook-tools-requirements.txt" &&
  ! grep -qF 'pyyaml' "$TMP/rt/hook-tools-requirements.txt" &&
  grep -qxF "curl https://github.com/koalaman/shellcheck/releases/download/v$shellcheck_version/$shellcheck_zip" "$TMP/calls.log" &&
  grep -qxF "go $TMP/rt/gobin:install golang.org/x/tools/cmd/goimports@v0.39.0" "$TMP/calls.log" &&
  grep -qxF "$TMP/rt/shellcheck-bin" "$TMP/path" &&
  grep -qxF "$TMP/rt/gobin" "$TMP/path"; then
  ok "installs requirements, downloads+verifies shellcheck zip into cache, installs goimports, and updates GITHUB_PATH"
else
  bad "installs requirements, downloads+verifies shellcheck zip into cache, installs goimports, and updates GITHUB_PATH" "rc=$rc calls=$(cat "$TMP/calls.log") path=$(cat "$TMP/path")"
fi

mkdir -p "$TMP/rt2"
: >"$TMP/path2"
(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/stubbin:$TMP/pybin:$TMP/gobin:/usr/bin:/bin" \
    FAIL_CURL=1 RUNNER_TEMP="$TMP/rt2" GITHUB_PATH="$TMP/path2" GOIMPORTS_VERSION="v0.39.0" \
    SHELLCHECK_CACHE_DIR="$TMP/cache" bash "$SCRIPT" ruff pygments
)
rc=$?
if [[ "$rc" -eq 0 && -x "$TMP/rt2/shellcheck-bin/shellcheck.exe" ]]; then
  ok "cache hit reuses cached shellcheck zip without invoking curl"
else
  bad "cache hit reuses cached shellcheck zip without invoking curl" "rc=$rc"
fi

mkdir -p "$TMP/rt3"
: >"$TMP/path3"
(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/stubbin:$TMP/pybin:$TMP/gobin:/usr/bin:/bin" \
    FAIL_SHA=1 RUNNER_TEMP="$TMP/rt3" GITHUB_PATH="$TMP/path3" GOIMPORTS_VERSION="v0.39.0" \
    SHELLCHECK_CACHE_DIR="$TMP/cache" bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -ne 0 && ! -e "$TMP/rt3/shellcheck-bin/shellcheck.exe" ]]; then
  ok "shellcheck checksum mismatch fails closed and installs nothing"
else
  bad "shellcheck checksum mismatch fails closed and installs nothing" "rc=$rc"
fi

mkdir -p "$TMP/rt4"
: >"$TMP/path4"
(
  cd "$TMP/repo" || exit 1
  PATH="$TMP/stubbin:$TMP/pybin:$TMP/gobin:/usr/bin:/bin" \
    FAIL_GO=1 RUNNER_TEMP="$TMP/rt4" GITHUB_PATH="$TMP/path4" GOIMPORTS_VERSION="v0.39.0" \
    SHELLCHECK_CACHE_DIR="$TMP/cache" bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -ne 0 ]]; then
  ok "fails closed when go install fails"
else
  bad "fails closed when go install fails" "rc=$rc"
fi

test_harness::report
