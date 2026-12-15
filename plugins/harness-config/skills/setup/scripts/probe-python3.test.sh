#!/usr/bin/env bash
set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/probe-python3.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: $2, actual: $3"; fi; }

BASH_BIN="$(command -v bash)"
stub() {
  mkdir -p "$T/$1"
  printf '#!%s\n%s\n' "$BASH_BIN" "$2" >"$T/$1/python3"
  chmod +x "$T/$1/python3"
}

stub real 'echo 3'
assert_eq "a python3 that runs as Python 3 prints its path" "$T/real/python3" "$(PATH="$T/real" "$BASH_BIN" "$SCRIPT")"

stub crlf "printf '3\\r\\n'"
assert_eq "a python3 that ends its line with CRLF, as on Windows, still counts" "$T/crlf/python3" "$(PATH="$T/crlf" "$BASH_BIN" "$SCRIPT")"

stub store 'echo "Python was not found; run without arguments to install from the Microsoft Store, or disable this shortcut from Settings > Apps > Advanced app settings > App execution aliases." >&2
exit 9009'
assert_eq "the Microsoft Store stub is not Python 3" "not-python3: $T/store/python3" "$(PATH="$T/store" "$BASH_BIN" "$SCRIPT")"

stub two 'echo 2'
assert_eq "a python3 that runs as Python 2 is not Python 3" "not-python3: $T/two/python3" "$(PATH="$T/two" "$BASH_BIN" "$SCRIPT")"

# shellcheck disable=SC2016 # the stub expands the variable when it runs
stub manager 'if [ "${PYTHON_MANAGER_AUTOMATIC_INSTALL:-}" = false ]; then echo "no runtime installed" >&2; exit 1; fi
: >"'"$T"'/installed"; echo 3'
assert_eq "the install manager with no runtime is not Python 3" "not-python3: $T/manager/python3" "$(PATH="$T/manager" "$BASH_BIN" "$SCRIPT")"
if [[ -e "$T/installed" ]]; then
  fail "the probe turns off the install manager's automatic install" "the stub saw PYTHON_MANAGER_AUTOMATIC_INSTALL unset and installed"
else
  pass "the probe turns off the install manager's automatic install"
fi

# shellcheck disable=SC2016 # the stub expands the variable when it runs
stub work/bin ': >"'"$T"'/ran"; echo 3'
assert_eq "a python3 found through a relative PATH entry is not Python 3" "not-python3: bin/python3" "$(cd "$T/work" && PATH="bin" "$BASH_BIN" "$SCRIPT")"
if [[ -e "$T/ran" ]]; then
  fail "a python3 found through a relative PATH entry never runs" "the stub ran"
else
  pass "a python3 found through a relative PATH entry never runs"
fi

if [[ -x /usr/bin/python3 ]]; then
  mkdir -p "$T/notools" "$T/tools"
  printf '#!%s\nexit 2\n' "$BASH_BIN" >"$T/notools/xcode-select"
  printf '#!%s\nexit 0\n' "$BASH_BIN" >"$T/tools/xcode-select"
  chmod +x "$T/notools/xcode-select" "$T/tools/xcode-select"
  assert_eq "macOS python3 without the command line tools is not run" "not-python3: /usr/bin/python3" "$(OSTYPE=darwin24 PATH="$T/notools:/usr/bin" "$BASH_BIN" "$SCRIPT")"
  assert_eq "macOS python3 with the command line tools counts" "/usr/bin/python3" "$(OSTYPE=darwin24 PATH="$T/tools:/usr/bin" "$BASH_BIN" "$SCRIPT")"
else
  echo "SKIP: no /usr/bin/python3 to test the macOS rows with"
fi

mkdir -p "$T/empty"
assert_eq "no python3 on PATH prints absent" "absent" "$(PATH="$T/empty" "$BASH_BIN" "$SCRIPT")"

if ((FAILED)); then
  printf '%d failed\n' "$FAILED" >&2
  exit 1
fi
echo "all passed"
