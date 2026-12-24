#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="${SCRIPT_DIR}/check-drift.sh"
# shellcheck source=plugins/kindle-dedrm/lib/gh-seam-test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/gh-seam-test-helpers.sh"

fails=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}

assert_file() {
  local label="$1" path="$2"
  if [[ -f "${path}" ]]; then
    pass "${label}"
  else
    fail "${label} (missing ${path})"
  fi
}

assert_contains() {
  local label="$1" haystack="$2" needle="$3"
  if grep -qF -- "${needle}" <<<"${haystack}"; then
    pass "${label}"
  else
    fail "${label} (does not contain: ${needle})"
  fi
}

assert_lacks() {
  local label="$1" haystack="$2" needle="$3"
  if grep -qF -- "${needle}" <<<"${haystack}"; then
    fail "${label} (unexpectedly contains: ${needle})"
  else
    pass "${label}"
  fi
}

assert_eq() {
  local label="$1" want="$2" got="$3"
  if [[ "${got}" == "${want}" ]]; then
    pass "${label}"
  else
    fail "${label} (want ${want}, got ${got})"
  fi
}

assert_file "check-drift.sh is present" "${SUT}"

src="$(cat "${SUT}")"
# Needles are literal SUT source. ${SCRIPT_DIR} must not expand here.
# shellcheck disable=SC2016
assert_contains "versions pin path is reference/" "${src}" \
  'VERSIONS_MD="${SCRIPT_DIR}/../reference/versions.md"'
# shellcheck disable=SC2016
assert_contains "sources pin path is reference/" "${src}" \
  'SOURCES_MD="${SCRIPT_DIR}/../reference/sources.md"'
assert_lacks "no leftover references/ pin path" "${src}" "../references/"

assert_file "shipped versions.md sits next to the script" \
  "${SCRIPT_DIR}/../reference/versions.md"
assert_file "shipped sources.md sits next to the script" \
  "${SCRIPT_DIR}/../reference/sources.md"

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

load_sut_function() {
  sed -n "/^$1()/,/^}\$/p" "${SUT}" >"${TMP}/$1.sh"
  # shellcheck source=/dev/null
  source "${TMP}/$1.sh"
}

cat >"${TMP}/versions.md" <<'EOF'
## Kindle for PC

| Field | Value |
|---|---|
| Installer URL | `https://example.test/kindle.exe` |
| SHA256 | `abc123` |

## Other

| Field | Value |
|---|---|
| Installer URL | `https://example.test/other.exe` |
EOF

load_sut_function pin
got="$(pin "${TMP}/versions.md" "Kindle for PC" "Installer URL")"
assert_eq "pin() reads the labeled row in the named section" \
  "https://example.test/kindle.exe" "${got}"

got_sha="$(pin "${TMP}/versions.md" "Kindle for PC" "SHA256")"
assert_eq "pin() reads a second label in the same section" \
  "abc123" "${got_sha}"

if (pin "${TMP}/versions.md" "Kindle for PC" "Missing row" >/dev/null 2>"${TMP}/pin.err"); then
  fail "pin() exits non-zero when the label is absent"
else
  pass "pin() exits non-zero when the label is absent"
fi
assert_contains "missing-pin error names the file" "$(cat "${TMP}/pin.err")" \
  "${TMP}/versions.md"

load_sut_function http_status

mkdir -p "${TMP}/bin-ok" "${TMP}/bin-down"
printf '#!/usr/bin/env bash\nprintf 200\n' >"${TMP}/bin-ok/curl"
printf '#!/usr/bin/env bash\nprintf 000\nexit 6\n' >"${TMP}/bin-down/curl"
chmod +x "${TMP}/bin-ok/curl" "${TMP}/bin-down/curl"

got_ok="$(PATH="${TMP}/bin-ok:${PATH}" http_status "https://example.test/")"
assert_eq "http_status() passes a reachable host's code through" "200" "${got_ok}"
got_down="$(PATH="${TMP}/bin-down:${PATH}" http_status "https://example.test/")"
assert_eq "http_status() reports 000 when curl prints 000 and exits non-zero (host unreachable), matching the [UNREACH] arms" \
  "000" "${got_down}"

mkdir -p "${TMP}/cool/bin" "${TMP}/home"
cp "${TMP}/bin-ok/curl" "${TMP}/cool/bin/curl"
cool_out="$(run_under_gh_cool_down "${TMP}/cool" env HOME="${TMP}/home" bash "${SUT}" 2>&1)"
assert_contains "a live GitHub cool-down reports the release lookup unreachable" "${cool_out}" \
  "[UNREACH] gh api Satsuoni/DeDRM_tools/releases"
assert_eq "a live GitHub cool-down: gh goes through lib/gh.sh and is not called" absent \
  "$([[ -e "${TMP}/cool/gh-called" ]] && echo present || echo absent)"

mkdir -p "${TMP}/refused/bin"
printf '#!/usr/bin/env bash\nprintf 403\n' >"${TMP}/refused/bin/curl"
chmod +x "${TMP}/refused/bin/curl"
refused_out="$(run_under_gh_cool_down "${TMP}/refused" env HOME="${TMP}/home" bash "${SUT}" 2>&1)"
assert_lacks "a refused request (HTTP 403) is not reported as stale" "${refused_out}" "[STALE]   http"

if ((fails > 0)); then
  printf 'FAIL: %d assertion(s) failed\n' "${fails}" >&2
  exit 1
fi
printf 'PASS\n'
exit 0
