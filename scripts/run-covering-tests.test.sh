#!/usr/bin/env bash
set -uo pipefail
script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/run-covering-tests.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pass=0 fail=0

check() {
  local name=$1 want_status=$2 want_out=$3 status out
  out=$(RUN_COVERING_TESTS_SELECT="$work/select" RUN_COVERING_TESTS_RUN="$work/run" bash "$script" "${@:4}" 2>"$work/err")
  status=$?
  if [[ $status -eq $want_status && $out == "$want_out" ]]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n  status %s, want %s\n  stdout: %s\n  want:   %s\n  stderr: %s\n' \
      "$name" "$status" "$want_status" "$out" "$want_out" "$(<"$work/err")"
  fi
}

cat >"$work/select" <<'EOF'
[[ $1 == src.sh && $AFFECTED_TESTS_ROOT == "$PWD" ]] || exit 1
printf '%s\n' $SUITES
EOF
cat >"$work/run" <<'EOF'
echo "noise on stdout"
[[ $1 != *red* ]] || exit 3
EOF

SUITES="a.test.sh b.test.mjs" check "every suite passes" 0 \
  $'PASS a.test.sh\nPASS b.test.mjs\ncovering suites: 2, failed: 0' src.sh
SUITES="a.test.sh red.test.sh c.test.sh" check "a failing suite is a kill and the rest still run" 1 \
  $'PASS a.test.sh\nFAIL red.test.sh (exit 3)\nPASS c.test.sh\ncovering suites: 3, failed: 1' src.sh
SUITES="" check "no covering suite" 2 "" src.sh
SUITES="a.test.sh" check "a failed selection" 2 "" other.sh
SUITES="a.test.sh" check "no argument" 2 ""
SUITES="a.test.sh" check "two arguments" 2 "" src.sh src.sh
SUITES="a.test.sh" AFFECTED_TESTS_ROOT=/elsewhere check "a root the caller set is kept" 2 "" src.sh

env_root="$work/env-root"
mkdir -p "$env_root/.work/venv/bin" "$env_root/node_modules/.bin"
printf '%s\n' "/opt/fake-tc/lib" >"$env_root/.work/venv/.ld-library-path"
cat >"$work/select-env" <<'EOF'
printf '%s\n' env.test.sh
EOF
cat >"$work/run-env" <<EOF
[[ ":\$PATH:" == *":$env_root/.work/venv/bin:"* ]] || exit 11
[[ ":\$PATH:" == *":$env_root/node_modules/.bin:"* ]] || exit 12
[[ ":\${LD_LIBRARY_PATH:-}:" == *":/opt/fake-tc/lib:"* ]] || exit 13
EOF
out=$(AFFECTED_TESTS_ROOT="$env_root" LD_LIBRARY_PATH="" \
  RUN_COVERING_TESTS_SELECT="$work/select-env" RUN_COVERING_TESTS_RUN="$work/run-env" \
  bash "$script" src.sh 2>"$work/err")
status=$?
if [[ $status -eq 0 && $out == $'PASS env.test.sh\ncovering suites: 1, failed: 0' ]]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  printf 'FAIL venv PATH and LD_LIBRARY_PATH propagation\n  status %s\n  stdout: %s\n  stderr: %s\n' \
    "$status" "$out" "$(<"$work/err")"
fi

echo "run-covering-tests: $pass passed, $fail failed"
[[ $fail -eq 0 ]]
