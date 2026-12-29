#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/install-hook-linters.sh .github/actions/pr-require-checks/check-hook-budget-linux/action.yml .github/actions/pr-require-checks/check-hook-budget-windows/action.yml .github/version-bump/policy.yaml
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/install-hook-linters.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

gdtoolkit_pin() {
  local policy pattern line
  policy="$(sed -n '/^  gdtoolkit:$/,/^  [^ ]/p' "$ROOT/.github/version-bump/policy.yaml")"
  [[ "$policy" == *"file: ${SCRIPT#"$ROOT/"}"* && "$policy" == *'source: {type: pypi, package: gdtoolkit}'* ]] || return 1
  pattern="$(awk -F"'" '/^    version:/ {print $2}' <<<"$policy")"
  [[ -n "$pattern" ]] || return 1
  while IFS= read -r line; do
    if [[ "$line" =~ $pattern ]]; then printf '%s\n' "${BASH_REMATCH[1]}"; fi
  done <"$SCRIPT"
}

actions="$TMP/ci workflows/.github/actions"
ESTATE_ACTION="$actions/check-estate-extras/action.yml"
TOMBI_PIN=5.6.7
GDTOOLKIT_PIN="$(gdtoolkit_pin)"
SQRUFF_PIN="$(sed -n 's/^SQRUFF_WINDOWS_VERSION="\(.*\)"$/\1/p' "$SCRIPT")"
WRONG_VERSION=0.0.1
SQRUFF_X64="$(printf '%064d' 1)"
SQRUFF_ARM64="$(printf '%064d' 2)"
mkdir -p "$TMP/bin" "$TMP/rt" "$actions/setup-api-budget" "$actions/check-static-analysis/tools" "${ESTATE_ACTION%/*}" "$actions/_shared"
for pin in 'zizmor 1.2.3' 'actionlint 1.17.1'; do
  mkdir -p "$actions/${pin% *}"
  cat >"$actions/${pin% *}/action.yml" <<EOF_ACTION
inputs:
  token:
    default: \${{ github.token }}
  version:
    description: Exact version to install.
    default: ${pin#* }
  sha256:
    default: abc
EOF_ACTION
done
echo 'const PINNED_YAMLLINT_VERSION = "2.3.4";' >"$actions/check-static-analysis/tools/yamllint.mjs"
echo 'const PINNED_AST_GREP_VERSION = "3.4.5";' >"$actions/check-static-analysis/tools/ast-grep.mjs"
printf 'const PINNED_TOMBI_VERSION = "%s";\n' "$TOMBI_PIN" >"$actions/check-static-analysis/tools/tombi.mjs"
write_estate_pins() {
  cat >"$ESTATE_ACTION" <<EOF_ACTION
inputs:
  checks:
    default: auto
  sqruff-version:
    default: $SQRUFF_PIN
  sqruff-sha256:
    default: $1
runs:
  steps:
    - name: Install
      env:
        SQRUFF_SHA256_ARM64: $2
EOF_ACTION
}
write_estate_pins "$SQRUFF_X64" "$SQRUFF_ARM64"
cat >"$actions/_shared/install-release.sh" <<'EOF_RELEASE'
set -eu
printf '%s %s %s %s %s %s\n' "$BIN" "${ARCHIVE_MEMBER:--}" "$URL" "$SHA256" "${URL_ARM64:--}" "${SHA256_ARM64:--}" >>"$CALLS"
bin="$RUNNER_TEMP/ci-workflows/bin"
mkdir -p "$bin"
printf '%s\n' '#!/usr/bin/env bash' "echo '$BIN $RELEASE_VERSION'" >"$bin/$BIN"
chmod +x "$bin/$BIN"
echo "$bin" >>"$GITHUB_PATH"
EOF_RELEASE
cat >"$actions/check-static-analysis/install-hadolint.sh" <<EOF_HADOLINT
#!/usr/bin/env bash
version="4.5.6"
echo 'shared hadolint installer' >>"$TMP/calls.log"
EOF_HADOLINT

cat >"$TMP/bin/python" <<EOF_PYTHON
#!/usr/bin/env bash
echo "python \$*" >>"$TMP/calls.log"
[[ "\$*" != *zipfile* ]] || exec python3 "\$@"
exit "\${FAIL_PIP:-0}"
EOF_PYTHON
cat >"$TMP/bin/curl" <<'EOF_CURL'
#!/usr/bin/env bash
while (($#)); do
  case "$1" in
    -o) out="$2" && shift ;;
    https://*) url="$1" ;;
    *) ;;
  esac
  shift
done
echo "curl $url" >>"$CALLS"
write_tool() { printf '%s\n' '#!/usr/bin/env bash' "echo 'version $2'" >"$1"; }
case "$url" in
  *checksums*)
    asset="$(cd "${out%/*}" && find . -name '*.zip' -o -name 'hadolint-*.exe')"
    asset="${asset#./}"
    sum="${BAD_SUM:-$(sha256sum <"${out%/*}/$asset" | cut -d ' ' -f 1)}"
    printf '%s  other-file\n%s *%s\n' "$sum" "$sum" "$asset" >"$out"
    ;;
  *.zip)
    tool="${url##*/}" version="${url%/*}"
    tool="${tool%%[_-]windows*}" version="${version##*/v}"
    tool="${tool%"_$version"}"
    write_tool "${out%/*}/$tool.exe" "$version"
    python3 -m zipfile -c "$out" "${out%/*}/$tool.exe"
    ;;
  *) write_tool "$out" 4.5.6 ;;
esac
EOF_CURL
cat >"$TMP/bin/sha256sum" <<'EOF_SHA'
#!/usr/bin/env bash
if [[ -n "${STUB_SHA256:-}" ]]; then
  read -r line
  want="${line%% *}"
  [[ "$want" == "$STUB_SHA256" ]] || { echo "checksum mismatch" >&2; exit 1; }
  exit 0
fi
exec /usr/bin/sha256sum "$@"
EOF_SHA
for tool in 'zizmor 1.2.3' 'yamllint 2.3.4' 'ast-grep 3.4.5'; do
  printf '%s\n' '#!/usr/bin/env bash' "echo '$tool'" >"$TMP/bin/${tool% *}"
done
for tool in "tombi $TOMBI_PIN" "gdformat $GDTOOLKIT_PIN"; do
  cat >"$TMP/bin/${tool% *}" <<EOF_TOOL
#!/usr/bin/env bash
echo "${tool% *} \$*" >>"\$CALLS"
echo "$tool"
EOF_TOOL
done
chmod +x "$TMP/bin/"*

install_linters() {
  local os=$1
  shift
  : >"$TMP/calls.log"
  : >"$TMP/path"
  out="$(PATH="$TMP/bin:$PATH" CALLS="$TMP/calls.log" RUNNER_OS="$os" RUNNER_TEMP="$TMP/rt" GITHUB_PATH="$TMP/path" \
    API_BUDGET_SCRIPT="$actions/setup-api-budget/api-budget.bash" bash "$SCRIPT" "$@" 2>&1)"
  rc=$?
  calls="$(cat "$TMP/calls.log")"
}

PIP_INSTALL='python -m pip install --disable-pip-version-check --only-binary=:all:'
for os in Linux Windows; do
  install_linters "$os" tombi gdtoolkit
  want="$PIP_INSTALL tombi==$TOMBI_PIN
tombi --version
$PIP_INSTALL gdtoolkit==$GDTOOLKIT_PIN
gdformat --version"
  if [[ "$rc" -eq 0 && -n "$GDTOOLKIT_PIN" && "$calls" == "$want" ]]; then
    ok "$os installs the pinned wheels and verifies tombi and gdformat"
  else
    bad "$os should install and verify both wheels" "rc=$rc out=$out calls=$calls"
  fi

  action="$ROOT/.github/actions/pr-require-checks/check-hook-budget-${os,,}/action.yml"
  requested=" $(sed -n 's|^    run: bash .github/scripts/pr-require-checks/install-hook-linters.sh ||p' "$action") "
  if [[ "$requested" == *" tombi "* && "$requested" == *" gdtoolkit "* && "$requested" == *" sqruff "* && "$requested" == *" gh-preflight "* ]]; then
    ok "$os requests every language tool that the shared hooks need"
  else
    bad "$os hook budget requests the wrong tools" "$requested"
  fi
done

RELEASE_VERSION="$SQRUFF_PIN" install_linters Linux sqruff
release="https://github.com/quarylabs/sqruff/releases/download/v$SQRUFF_PIN/sqruff-linux"
want="sqruff sqruff $release-x86_64-musl.tar.gz $SQRUFF_X64 $release-aarch64-musl.tar.gz $SQRUFF_ARM64"
if [[ "$rc" -eq 0 && "$calls" == "$want" && -s "$TMP/path" ]]; then
  ok "Linux passes the pinned sqruff archive and checksum for each architecture to the shared installer"
else
  bad "Linux should install sqruff from the estate pins" "rc=$rc out=$out calls=$calls"
fi

RELEASE_VERSION="$WRONG_VERSION" install_linters Linux sqruff
if [[ "$rc" -eq 1 && "$out" == *"sqruff"*"$WRONG_VERSION"*"$SQRUFF_PIN"* ]]; then
  ok "a sqruff binary reporting a different version fails the step"
else
  bad "the installed sqruff version should be verified" "rc=$rc out=$out"
fi

for arch in X64 ARM64; do
  if [[ "$arch" == X64 ]]; then
    write_estate_pins invalid "$SQRUFF_ARM64"
  else
    write_estate_pins "$SQRUFF_X64" ''
  fi
  install_linters Linux sqruff
  if [[ "$rc" -eq 1 && "$out" == *"sqruff"*"SHA-256"*"Fix: "* && -z "$calls" ]]; then
    ok "an unreadable $arch sqruff checksum stops installation before download"
  else
    bad "a bad $arch sqruff checksum should fail" "rc=$rc out=$out calls=$calls"
  fi
done
write_estate_pins "$SQRUFF_X64" "$SQRUFF_ARM64"

SQRUFF_WINDOWS_SHA256="$(sed -n 's/^SQRUFF_WINDOWS_AMD64_SHA256="\(.*\)"$/\1/p' "$SCRIPT")"
STUB_SHA256="$SQRUFF_WINDOWS_SHA256" install_linters Windows sqruff
if [[ "$rc" -eq 0 && "$calls" == *"/v$SQRUFF_PIN/sqruff-windows-x86_64.zip"* && -x "$TMP/rt/sqruff-bin/sqruff.exe" ]] &&
  grep -q 'sqruff-bin$' "$TMP/path"; then
  ok "Windows installs sqruff verified against its pinned SHA-256"
else
  bad "Windows should install sqruff with its pinned SHA-256" "rc=$rc out=$out calls=$calls path=$(cat "$TMP/path")"
fi

preflight_pin() { sed -n "s/^GH_PREFLIGHT_$1=\"\(.*\)\"$/\1/p" "$SCRIPT"; }
release="https://github.com/melodic-software/gh-preflight/releases/download/v$(preflight_pin VERSION)"
RELEASE_VERSION="$(preflight_pin VERSION)" install_linters Linux gh-preflight
want="gh-preflight - $release/linux-amd64 $(preflight_pin LINUX_AMD64_SHA256) $release/linux-arm64 $(preflight_pin LINUX_ARM64_SHA256)"
if [[ "$rc" -eq 0 && "$calls" == "$want" && -s "$TMP/path" ]]; then
  ok "Linux passes the pinned gh-preflight binary and checksum for each architecture to the shared installer"
else
  bad "Linux should install the pinned gh-preflight" "rc=$rc out=$out calls=$calls"
fi
RELEASE_VERSION="$(preflight_pin VERSION)" install_linters Windows gh-preflight
want="gh-preflight.exe - $release/windows-amd64.exe $(preflight_pin WINDOWS_AMD64_SHA256) - -"
if [[ "$rc" -eq 0 && "$calls" == "$want" && -s "$TMP/path" ]]; then
  ok "Windows passes the pinned gh-preflight binary and checksum to the shared installer"
else
  bad "Windows should install the pinned gh-preflight" "rc=$rc out=$out calls=$calls"
fi

rm -r "$TMP/rt/sqruff-bin"
install_linters Windows sqruff
if [[ "$rc" -ne 0 && ! -s "$TMP/path" ]]; then
  ok "a sqruff archive that does not match the pinned SHA-256 is refused"
else
  bad "a sqruff SHA-256 mismatch should fail" "rc=$rc out=$out"
fi

cp "$ESTATE_ACTION" "$TMP/estate.yml.bak"
sed "s/default: $SQRUFF_PIN/default: $WRONG_VERSION/" "$TMP/estate.yml.bak" >"$ESTATE_ACTION"
install_linters Windows sqruff
if [[ "$rc" -eq 1 && "$out" == *"$WRONG_VERSION"*"$SQRUFF_PIN"*"Fix: "*"Not a fix: "* && -z "$calls" ]]; then
  ok "a sqruff version bump without the matching Windows SHA-256 fails before download"
else
  bad "an unpinned sqruff version should fail on Windows" "rc=$rc out=$out calls=$calls"
fi
mv "$TMP/estate.yml.bak" "$ESTATE_ACTION"

install_linters Linux yamllint ast-grep hadolint
want="$PIP_INSTALL yamllint==2.3.4
$PIP_INSTALL ast-grep-cli==3.4.5
shared hadolint installer"
if [[ "$rc" -eq 0 && "$calls" == "$want" ]]; then
  ok "Linux installs each linter at the version ci-workflows pins, hadolint with the shared installer"
else
  bad "Linux installs each linter at the version ci-workflows pins" "rc=$rc out=$out calls=$calls"
fi

install_linters Windows zizmor hadolint
if [[ "$rc" -eq 0 && "$calls" == *"zizmor==1.2.3"*"/v4.5.6/hadolint-windows-x86_64.exe"* && "$calls" != *"shared hadolint"* ]] &&
  [[ -x "$TMP/rt/hadolint-bin/hadolint.exe" ]] && grep -q 'hadolint-bin$' "$TMP/path"; then
  ok "Windows installs zizmor and the hadolint release binary at the pinned versions"
else
  bad "Windows installs zizmor and the hadolint release binary" "rc=$rc out=$out calls=$calls path=$(cat "$TMP/path")"
fi

ACTIONLINT_PIN_SHA256="7a0e1a2466029df6b57e0e2690951a05339d05155fb7a4be80a8b14dc81586b8"
STUB_SHA256="$ACTIONLINT_PIN_SHA256" install_linters Windows actionlint
if [[ "$rc" -eq 0 && "$calls" == *"/v1.17.1/actionlint_1.17.1_windows_amd64.zip"* && "$calls" != *"checksums"* ]] &&
  [[ -x "$TMP/rt/actionlint-bin/actionlint.exe" ]] &&
  grep -q 'actionlint-bin$' "$TMP/path"; then
  ok "Windows installs actionlint verified against its pinned SHA-256 without downloading release checksums"
else
  bad "Windows installs actionlint with pinned SHA-256" "rc=$rc out=$out calls=$calls path=$(cat "$TMP/path")"
fi

rm -r "$TMP/rt/actionlint-bin"
install_linters Windows actionlint
if [[ "$rc" -ne 0 && ! -s "$TMP/path" ]]; then
  ok "an actionlint archive that does not match the pinned SHA-256 is refused"
else
  bad "an actionlint SHA-256 mismatch should fail" "rc=$rc out=$out"
fi

cp "$actions/actionlint/action.yml" "$TMP/actionlint.yml.bak"
sed 's/default: 1\.17\.1/default: 9.9.9/' "$TMP/actionlint.yml.bak" >"$actions/actionlint/action.yml"
install_linters Windows actionlint
if [[ "$rc" -ne 0 && "$out" == *"9.9.9"*"1.17.1"* && -z "$calls" ]]; then
  ok "an actionlint version bump without updating the pinned Windows SHA-256 fails closed before download"
else
  bad "an unpinned actionlint version should fail closed" "rc=$rc out=$out calls=$calls"
fi
mv "$TMP/actionlint.yml.bak" "$actions/actionlint/action.yml"

install_linters Linux actionlint
if [[ "$rc" -eq 2 && "$out" == *"Windows only"*"Fix: "*"Not a fix: "* && -z "$calls" ]]; then
  ok "Linux is sent to the ci-workflows action for actionlint"
else
  bad "actionlint on Linux should exit 2 before any download" "rc=$rc out=$out calls=$calls"
fi

rm -r "$TMP/rt/hadolint-bin"
BAD_SUM="$(printf '%064d' 0)" install_linters Windows hadolint
if [[ "$rc" -ne 0 && ! -s "$TMP/path" ]]; then
  ok "a hadolint binary that does not match the release checksum is not used"
else
  bad "a hadolint checksum mismatch should fail" "rc=$rc out=$out"
fi

FAIL_PIP=1 install_linters Linux yamllint
if [[ "$rc" -ne 0 ]]; then
  ok "a failed pip install fails the step"
else
  bad "a failed pip install should fail the step" "out=$out"
fi

printf '%s\n' '#!/usr/bin/env bash' 'echo "ast-grep 9.9.9"' >"$TMP/bin/ast-grep"
install_linters Linux ast-grep
if [[ "$rc" -ne 0 && "$out" == *"ast-grep 9.9.9"*"3.4.5"* ]]; then
  ok "a linter on PATH at another version fails, naming both versions"
else
  bad "a linter at another version should fail" "rc=$rc out=$out"
fi

echo 'const RENAMED = "2.3.4";' >"$actions/check-static-analysis/tools/yamllint.mjs"
install_linters Linux yamllint
if [[ "$rc" -ne 0 && "$out" == *"yamllint"*"Fix: "* && -z "$calls" ]]; then
  ok "a pin that cannot be read fails before any install"
else
  bad "an unreadable pin should fail before any install" "rc=$rc out=$out calls=$calls"
fi

rm "$actions/check-static-analysis/tools/yamllint.mjs"
install_linters Linux yamllint
if [[ "$rc" -eq 1 && "$out" == *"yamllint"*"Fix: "* && -z "$calls" ]]; then
  ok "a missing pin file fails with the same message"
else
  bad "a missing pin file should fail with the same message" "rc=$rc out=$out calls=$calls"
fi

install_linters Linux no-such-linter
if [[ "$rc" -eq 2 ]]; then
  ok "an unknown linter exits 2"
else
  bad "an unknown linter should exit 2" "rc=$rc out=$out"
fi

test_harness::report
