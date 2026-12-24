#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/verify-gate.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

export READY_VERIFY_DIR="$TEST_TMPDIR/state"
HEAD_A=$(printf 'a%.0s' $(seq 40))
HEAD_B=$(printf 'b%.0s' $(seq 40))

out=$(bash "$SCRIPT" check --head "$HEAD_A" 2>&1)
assert_exit "a missing result refuses the flip" 2 "$?"
assert_contains "the missing-result refusal names the head" "$out" "$HEAD_A"

bash "$SCRIPT" record --head "$HEAD_A" --result fail
assert_exit "recording a failed result succeeds" 0 "$?"
out=$(bash "$SCRIPT" check --head "$HEAD_A" 2>&1)
assert_exit "a failed result refuses the flip" 3 "$?"
assert_contains "the failure refusal says the gate failed" "$out" "failed"

bash "$SCRIPT" record --head "$HEAD_A" --result pass
out=$(bash "$SCRIPT" check --head "$HEAD_A" 2>&1)
assert_exit "a recorded pass lets the flip go on" 0 "$?"
assert_silent "a pass prints nothing" "$out"

bash "$SCRIPT" check --head "$HEAD_B" >/dev/null 2>&1
assert_exit "a pass on another head does not cover this head" 2 "$?"

bash "$SCRIPT" record --head "$HEAD_B" --result skipped
bash "$SCRIPT" check --head "$HEAD_B" >/dev/null 2>&1
assert_exit "a recorded skip for the head lets the flip go on" 0 "$?"

bash "$SCRIPT" record --head "$HEAD_A" --result fail
bash "$SCRIPT" check --head "$HEAD_A" >/dev/null 2>&1
assert_exit "a later failure replaces an earlier pass" 3 "$?"

HEAD_C=$(printf 'c%.0s' $(seq 40))
printf 'garbage\n' >"$READY_VERIFY_DIR/$HEAD_C"
bash "$SCRIPT" check --head "$HEAD_C" >/dev/null 2>&1
assert_exit "an unknown recorded value refuses the flip" 2 "$?"

bash "$SCRIPT" check --head "$HEAD_B" --result pass >/dev/null 2>&1
assert_exit "check with --result is a usage error" 1 "$?"

bash "$SCRIPT" record --head "$HEAD_A" --result maybe >/dev/null 2>&1
assert_exit "an unknown result is a usage error" 1 "$?"
bash "$SCRIPT" check --head abc123 >/dev/null 2>&1
assert_exit "a short sha is a usage error" 1 "$?"
bash "$SCRIPT" bogus >/dev/null 2>&1
assert_exit "an unknown subcommand is a usage error" 1 "$?"

unset READY_VERIFY_DIR
REPO="$TEST_TMPDIR/main" WT="$TEST_TMPDIR/host-run-1"
git init -q "$REPO" && git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$REPO" worktree add -q -b feat "$WT"
HEAD_W=$(git -C "$WT" rev-parse HEAD)
(cd "$REPO" && bash "$SCRIPT" record --head "$HEAD_W" --result pass)
(cd "$WT" && bash "$SCRIPT" check --head "$HEAD_W")
assert_exit "a pass recorded from the main checkout covers a check from a linked worktree" 0 "$?"
(cd "$WT" && bash "$SCRIPT" record --head "$HEAD_W" --result fail)
(cd "$REPO" && bash "$SCRIPT" check --head "$HEAD_W" >/dev/null 2>&1)
assert_exit "a failure recorded from a linked worktree reaches a check from the main checkout" 3 "$?"

OUTSIDE="$TEST_TMPDIR/outside"
mkdir -p "$OUTSIDE"
(cd "$OUTSIDE" && bash "$SCRIPT" record --head "$HEAD_W" --result pass --dir "$WT")
assert_exit "a record with --dir from outside the checkout succeeds" 0 "$?"
(cd "$REPO" && bash "$SCRIPT" check --head "$HEAD_W")
assert_exit "a pass recorded with --dir from outside covers a check from the checkout" 0 "$?"
(cd "$OUTSIDE" && bash "$SCRIPT" check --head "$HEAD_W" --dir "$REPO")
assert_exit "a check with --dir from outside the checkout reads the same record" 0 "$?"
(cd "$OUTSIDE" && bash "$SCRIPT" check --head "$HEAD_W" >/dev/null 2>&1)
assert_exit "without --dir, a shell outside every checkout cannot read the record" 2 "$?"
(cd "$OUTSIDE" && READY_VERIFY_DIR="$TEST_TMPDIR/override" bash "$SCRIPT" check --head "$HEAD_W" --dir "$REPO" >/dev/null 2>&1)
assert_exit "READY_VERIFY_DIR wins over --dir" 2 "$?"
bash "$SCRIPT" check --head "$HEAD_W" --dir >/dev/null 2>&1
assert_exit "--dir without a value is a usage error" 1 "$?"
bash "$SCRIPT" check --head "$HEAD_W" --dir "$TEST_TMPDIR/missing" >/dev/null 2>&1
assert_exit "--dir naming no directory is a usage error" 1 "$?"
bash "$SCRIPT" check --head "$HEAD_W" --dir "$REPO" --dir "$WT" >/dev/null 2>&1
assert_exit "--dir given twice is a usage error" 1 "$?"

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/gh" <<STUB_EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TEST_TMPDIR/calls"
if [[ " \$* " == *" -i "* ]]; then
  [[ -f "$TEST_TMPDIR/response" ]] || exit 1
  cat "$TEST_TMPDIR/response"
else
  printf 'main\n'
fi
STUB_EOF
chmod +x "$STUB_DIR/gh"
config() { printf 'HTTP/2.0 200 OK\r\n\r\npre_ready:\n  - step: verify\n    enabled: %s\n' "$1" >"$TEST_TMPDIR/response"; }
from_config() {
  local head="$1" base="$2"
  PATH="$STUB_DIR:$PATH" bash "$SCRIPT" record --from-pre-ready --repo acme/app --base "$base" --head "$head" --dir "$WT"
}
HEAD_D=$(printf 'd%.0s' $(seq 40)) HEAD_E=$(printf 'e%.0s' $(seq 40)) HEAD_F=$(printf 'f%.0s' $(seq 40))
HEAD_9=$(printf '9%.0s' $(seq 40))

config false
: >"$TEST_TMPDIR/calls"
from_config "$HEAD_D" main
assert_exit "a default branch that disables verify records skipped" 0 "$?"
assert_contains "the record read the file at the base" "$(cat "$TEST_TMPDIR/calls")" "ref=main"
bash "$SCRIPT" check --head "$HEAD_D" --dir "$WT"
assert_exit "a skip recorded from the config lets the flip go on" 0 "$?"

config true
out=$(from_config "$HEAD_E" main 2>&1)
assert_exit "a default branch that keeps verify on refuses the skip" 4 "$?"
assert_contains "the refusal says verify is not disabled" "$out" "does not disable verify"
bash "$SCRIPT" check --head "$HEAD_E" --dir "$WT" >/dev/null 2>&1
assert_exit "a refused skip records nothing" 2 "$?"

config false
from_config "$HEAD_F" stack/layer-2 >/dev/null 2>&1
assert_exit "a base other than the default branch refuses the skip" 4 "$?"
bash "$SCRIPT" check --head "$HEAD_F" --dir "$WT" >/dev/null 2>&1
assert_exit "a skip refused on a non-default base records nothing" 2 "$?"

rm -f "$TEST_TMPDIR/response"
from_config "$HEAD_9" main >/dev/null 2>&1
assert_exit "a base read that fails refuses the skip" 4 "$?"
bash "$SCRIPT" check --head "$HEAD_9" --dir "$WT" >/dev/null 2>&1
assert_exit "a skip refused on a read error records nothing" 2 "$?"

config false
PATH="$STUB_DIR:$PATH" bash "$SCRIPT" record --from-pre-ready --repo acme/app --base main --head "$HEAD_9" --result pass --dir "$WT" >/dev/null 2>&1
assert_exit "--from-pre-ready with --result is a usage error" 1 "$?"
PATH="$STUB_DIR:$PATH" bash "$SCRIPT" record --from-pre-ready --base main --head "$HEAD_9" --dir "$WT" >/dev/null 2>&1
assert_exit "--from-pre-ready without --repo is a usage error" 1 "$?"
PATH="$STUB_DIR:$PATH" bash "$SCRIPT" check --from-pre-ready --repo acme/app --base main --head "$HEAD_9" --dir "$WT" >/dev/null 2>&1
assert_exit "check with --from-pre-ready is a usage error" 1 "$?"
bash "$SCRIPT" check --head "$HEAD_9" --dir "$WT" >/dev/null 2>&1
assert_exit "no usage error records anything" 2 "$?"

bash "$SCRIPT" record --head "$HEAD_9" --result base-fail --dir "$WT" >/dev/null 2>&1
assert_exit "base-fail cannot be recorded by hand" 1 "$?"

export READY_VERIFY_DIR="$TEST_TMPDIR/run-state"
RR="$TEST_TMPDIR/run-repo" RT="$TEST_TMPDIR/run-tree"
git init -q -b main "$RR"
cat >"$RR/run-tests.sh" <<'EOF'
#!/usr/bin/env bash
n=0
while IFS= read -r t; do
  [[ -n "$t" ]] || continue
  n=$((n + 1))
  if [[ "${1:-tap}" == helpers ]]; then
    printf 'FAIL: [%d] %s — expected 0 got %s\n' "$n" "$t" "$RANDOM"
  else
    printf 'not ok %d - %s\n' "$n" "$t"
  fi
done <failures.txt
((n == 0)) && echo 'ok 1 - all'
((n == 0))
EOF
cat >"$RR/exit.sh" <<'EOF'
echo boom
exit "$(cat code.txt)"
EOF
cp "$SCRIPT_DIR"/verify-gate-samples/*.txt "$RR/"
cat >"$RR/formats.sh" <<'EOF'
cat go-test.txt pester.txt node-spec.txt node-tap.txt
cat <<'OUT'
FAILED tests/test_x.py::test_y - AssertionError: boom
FAIL npm-deps (exit 1). Reproduce: bash scripts/setup-env.sh --node
  Failed Ns.Class.Method [5 ms]
not ok 9 - todo thing # TODO later
OUT
exit 1
EOF
commit() { git -C "$RR" add -A && git -C "$RR" -c user.name=t -c user.email=t@t commit -q -m "$1" && git -C "$RR" rev-parse HEAD; }
: >"$RR/failures.txt"
echo 0 >"$RR/code.txt"
C0=$(commit c0)
printf 'a\nb\n' >"$RR/failures.txt"
echo 5 >"$RR/code.txt"
C1=$(commit c1)
echo feature >"$RR/feature.md"
C2=$(commit c2)
printf 'a\nb\nc\n' >"$RR/failures.txt"
echo 7 >"$RR/code.txt"
C3=$(commit c3)
printf 'a\n' >"$RR/failures.txt"
C4=$(commit c4)
git -C "$RR" worktree add -q --detach "$RT" "$C2"
run_at() {
  local head="$1" base="$2"
  shift 2
  git -C "$RT" checkout -q --detach "$head"
  bash "$SCRIPT" run --dir "$RT" --head "$head" --base "$base" -- "$@"
}

out=$(run_at "$C2" "$C1" bash run-tests.sh 2>&1)
assert_exit "head and base failing the same tests: run exits 0" 0 "$?"
out=$(bash "$SCRIPT" check --head "$C2" --dir "$RT" 2>&1)
assert_exit "head and base failing the same tests: base-fail lets the flip go on" 0 "$?"
assert_eq "base-fail is recorded" "base-fail" "$(head -n 1 "$READY_VERIFY_DIR/$C2")"
assert_contains "the base-fail line names the base" "$out" "base $C1"
assert_contains "the base-fail line names the failing tests" "$out" "a, b"
assert_contains "the base-fail line says it compared test names" "$out" "compared by failing test names"
assert_eq "the throwaway base worktree is removed" "2" "$(git -C "$RR" worktree list | wc -l | tr -d ' ')"

out=$(run_at "$C3" "$C1" bash run-tests.sh 2>&1)
assert_exit "a head that adds a failing test: run exits 3" 3 "$?"
assert_contains "the refusal names the new failure" "$out" "head only: c; base only: none"
bash "$SCRIPT" check --head "$C3" --dir "$RT" >/dev/null 2>&1
assert_exit "a head that adds a failing test: fail blocks the flip" 3 "$?"

out=$(run_at "$C4" "$C3" bash run-tests.sh 2>&1)
assert_exit "a base failing tests the head does not: run exits 3" 3 "$?"
assert_contains "the refusal says the failing sets differ" "$out" "head only: none; base only: b, c"

out=$(run_at "$C1" "$C0" bash run-tests.sh 2>&1)
assert_exit "a base that passes: run exits 3" 3 "$?"
assert_contains "the refusal says the base passes" "$out" "passes on base $C0"
bash "$SCRIPT" check --head "$C1" --dir "$RT" >/dev/null 2>&1
assert_exit "a base that passes: fail blocks the flip" 3 "$?"

run_at "$C2" "$C1" bash run-tests.sh helpers >/dev/null 2>&1
assert_exit "failure details that differ between runs still compare by name" 0 "$?"
assert_eq "the helpers form records the names, not the details" "method names|failing a|failing b" "$(sed -n '3,5p' "$READY_VERIFY_DIR/$C2" | paste -sd '|' -)"

run_at "$C2" "$C1" bash formats.sh >/dev/null 2>&1
assert_eq "each known runner form yields its test name, and a TAP TODO is not a failure" \
  "Ns.Class.Method|Pester.It|TestGo|node spec test|node spec test|node spec test|npm-deps (exit 1)|tests/test_x.py::test_y" \
  "$(sed -n 's/^failing //p' "$READY_VERIFY_DIR/$C2" | paste -sd '|' -)"

run_at "$C2" "$C1" bash exit.sh >/dev/null 2>&1
assert_exit "no test names and the same exit: run exits 0" 0 "$?"
out=$(bash "$SCRIPT" check --head "$C2" --dir "$RT" 2>&1)
assert_contains "the exit-only base-fail says how it compared" "$out" "compared by exit status"
run_at "$C3" "$C1" bash exit.sh >/dev/null 2>&1
assert_exit "no test names and a different exit: fail" 3 "$?"

run_at "$C0" "$C0" bash run-tests.sh >/dev/null 2>&1
assert_exit "a passing command records pass" 0 "$?"
assert_eq "pass is recorded" "pass" "$(cat "$READY_VERIFY_DIR/$C0")"

run_at "$C2" "$C1" bash "$RT/run-tests.sh" >/dev/null 2>&1
assert_exit "a command naming the head tree is a usage error" 1 "$?"
bash "$SCRIPT" run --dir "$RT" --head "$C3" --base "$C1" -- bash run-tests.sh >/dev/null 2>&1
assert_exit "a tree not at --head is a usage error" 1 "$?"
out=$(bash "$SCRIPT" run --dir "$RT" --head "$C2" -- bash run-tests.sh 2>&1)
assert_exit "a failure without --base records fail" 3 "$?"
assert_contains "the refusal says nothing was compared" "$out" "no --base"
assert_eq "no base worktree is left" "2" "$(git -C "$RR" worktree list | wc -l | tr -d ' ')"
probe() {
  local r="$TEST_TMPDIR/probe-$1"
  git init -q -b main "$r"
  printf '%s\n' "$2" >"$r/t.sh"
  git -C "$r" add -A && git -C "$r" -c user.name=t -c user.email=t@t commit -q -m base
  PB=$(git -C "$r" rev-parse HEAD)
  printf '%s\n' "$3" >"$r/t.sh"
  git -C "$r" add -A && git -C "$r" -c user.name=t -c user.email=t@t commit -q -m head
  PH=$(git -C "$r" rev-parse HEAD)
  shift 3
  PROBE_OUT=$(bash "$SCRIPT" run --dir "$r" --head "$PH" --base "$PB" -- "$@" 2>&1)
  PROBE_RC=$?
}

probe dup-names 'echo "not ok 1 - works"; exit 1' 'echo "not ok 1 - works"; echo "not ok 3 - works"; exit 1' bash t.sh
assert_exit "a second failure sharing a base failure's name records fail" 3 "$PROBE_RC"
assert_contains "the duplicate is named as head only" "$PROBE_OUT" "head only: works; base only: none"

probe partial-abort 'echo "not ok 1 - a"; echo "ok 2 - b"; exit 1' 'echo "not ok 1 - a"; exit 139' bash t.sh
assert_exit "a head killed after the shared failure records fail" 3 "$PROBE_RC"
assert_contains "the refusal names the signal exit of the head" "$PROBE_OUT" "exit 139 means the command was killed by a signal"

probe unnamed-tap 'echo "not ok 1 - a"; exit 1' 'echo "not ok 1 - a"; echo "not ok 2"; exit 1' bash t.sh
assert_exit "a new TAP failure with no description records fail" 3 "$PROBE_RC"
assert_contains "it is counted as <unnamed>" "$PROBE_OUT" "head only: <unnamed>"

probe exit-fallback-diff 'echo "mise: config not trusted"; exit 1' 'echo "SyntaxError in src/new.py"; exit 1' bash t.sh
assert_exit "unnamed failures with the same exit but different output record fail" 3 "$PROBE_RC"
assert_contains "the refusal says the output differs" "$PROBE_OUT" "output differs"

probe exit-fallback-same "printf '%s took 12ms at %s\n' \"\$PWD\" $(printf 'f%.0s' $(seq 40)); exit 1" \
  "printf '%s took 30ms at %s\n' \"\$PWD\" $(printf 'e%.0s' $(seq 40)); exit 1" bash t.sh
assert_exit "unnamed failures whose output differs only in tree path, sha and duration record base-fail" 0 "$PROBE_RC"

probe exit2-infra 'echo "cannot compute the merge-base" >&2; exit 2' 'echo "origin/main names no commit" >&2; exit 2' bash t.sh
assert_exit "an exit 2 with no test names records fail" 3 "$PROBE_RC"
assert_contains "the refusal says the command could not run" "$PROBE_OUT" "exit 2 means the command could not run"

REF="$SCRIPT_DIR/../reference/ready-for-review-publish.md"
RUNNER=$(grep -oE 'rc=0; step\(\) \{ .*rc=1; \}; \};' "$REF" | head -n 1)
# shellcheck disable=SC2016 # the literal runner text, not an expansion
assert_contains "the ready reference prescribes the step runner" "$RUNNER" 'echo "FAIL $n (exit $r)"'
# shellcheck disable=SC2016 # literal script text for the probe repository
probe and-chain 'case $1 in env) echo "FAILED tests/t.py::test_env - mise"; exit 1 ;; *) exit 0 ;; esac' \
  'case $1 in env) echo "FAILED tests/t.py::test_env - mise"; exit 1 ;; *) echo "lint error: new"; exit 1 ;; esac' \
  bash -c "$RUNNER step env bash t.sh env; step lint bash t.sh lint; exit \$rc"
assert_exit "a later step failing only on the head records fail under the step runner" 3 "$PROBE_RC"
assert_contains "the failing step is named" "$PROBE_OUT" "head only: lint (exit 1); base only: none"

probe same-name-new-reason 'echo "FAILED tests/t.py::test_x - mise not trusted"; exit 1' \
  'echo "FAILED tests/t.py::test_x - AssertionError: the PR broke it"; exit 1' bash t.sh
assert_exit "the same name with a different reason still matches by name" 0 "$PROBE_RC"
assert_contains "the base-fail line shows both details" "$PROBE_OUT" "tests/t.py::test_x [head: AssertionError: the PR broke it; base: mise not trusted]"
out=$(bash "$SCRIPT" check --head "$PH" --dir "$TEST_TMPDIR/probe-same-name-new-reason" 2>&1)
assert_contains "check prints the same details from the record" "$out" "[head: AssertionError: the PR broke it; base: mise not trusted]"
assert_contains "the ready reference states the name-only limit" "$(tr '\n' ' ' <"$REF" | tr -s ' ')" "the comparison is by name only"

probe unrecognized-format 'echo "FAILED tests/t.py::test_env - mise"; exit 1' \
  'echo "FAILED tests/t.py::test_env - mise"; echo "  1) mocha suite new regression:"; exit 1' bash t.sh
assert_exit "a new failure in an unread form beside a shared named one is not caught" 0 "$PROBE_RC"
assert_contains "the ready reference states that only the listed forms are compared" "$(tr '\n' ' ' <"$REF" | tr -s ' ')" "A failure printed in any other form is not compared"

# shellcheck disable=SC2016 # literal script text for the probe repository
probe osc-noise 'printf "not ok 1 - \033]8;;file://%s/a\033\\\\a\033]8;;\033\\\\\n" "$PWD"; exit 1' \
  'printf "not ok 1 - \033]8;;file://%s/a\033\\\\a\033]8;;\033\\\\\n" "$PWD"; true; exit 1' bash t.sh
assert_exit "an OSC 8 hyperlink around a name is stripped before comparing" 0 "$PROBE_RC"

probe step-crash-masked 'echo "not ok 1 - a"; exit 1' 'echo "not ok 1 - a"; exit 139' \
  bash -c "$RUNNER step tests bash t.sh; exit \$rc"
assert_exit "a step that crashes where the base's step fails records fail" 3 "$PROBE_RC"
assert_contains "the crashed step is refused" "$PROBE_OUT" "a step was killed by a signal"

# shellcheck disable=SC2016 # literal script text for the probe repository
probe names-signal-both 'echo "not ok 1 - a"; kill -SEGV $$' 'echo "not ok 1 - a"; echo more; kill -SEGV $$' bash t.sh
assert_exit "named failures under a signal exit on both runs record fail" 3 "$PROBE_RC"
assert_contains "the refusal names the signal exit" "$PROBE_OUT" "killed by a signal"

probe names-exit2-both 'echo "ERROR tests/t.py - ModuleNotFoundError: mise"; exit 2' \
  'echo "ERROR tests/t.py - ModuleNotFoundError: mise"; exit 2 # head' bash t.sh
assert_exit "a named exit-2 collection error already on the base still records base-fail" 0 "$PROBE_RC"

probe silent-both 'exit 1' 'true; exit 1' bash t.sh
assert_exit "two silent failures record fail" 3 "$PROBE_RC"
assert_contains "the refusal says there was nothing to compare" "$PROBE_OUT" "the command printed nothing to compare"

probe tab-in-name 'printf "not ok 1 - works\told\n"; exit 1' 'printf "not ok 1 - works\tnew-regression\n"; exit 1' bash t.sh
assert_exit "a name differing after a tab records fail" 3 "$PROBE_RC"

probe pytest-dash-id 'echo "FAILED t.py::test_x[a - b] - mise not trusted"; exit 1' \
  'echo "FAILED t.py::test_x[a - c] - AssertionError"; exit 1' bash t.sh
assert_exit "pytest ids that differ after a ' - ' inside the brackets record fail" 3 "$PROBE_RC"
assert_contains "the whole parameter id is the name" "$PROBE_OUT" "head only: t.py::test_x[a - c]"

probe pytest-bracket-detail 'echo "FAILED t.py::test_x - assert [1] == [2]"; echo "FAILED t.py::test_y[p] - KeyError: [\"a\"]"; exit 1' \
  'echo "FAILED t.py::test_x - assert [1] == [3]"; echo "FAILED t.py::test_y[p] - KeyError: [\"b\"]"; exit 1' bash t.sh
assert_exit "brackets in a pytest failure detail do not change the compared name" 0 "$PROBE_RC"

probe duration-swallow 'echo "error: 3 m"; exit 1' 'echo "error: 9 m"; exit 1' bash t.sh
assert_exit "a number followed by a spaced unit is not normalized as a duration" 3 "$PROBE_RC"

probe duration-in-word 'echo "error in case_1s: config"; exit 1' 'echo "error in case_7s: config"; exit 1' bash t.sh
assert_exit "a number inside a word is not normalized as a duration" 3 "$PROBE_RC"

# shellcheck disable=SC2016 # literal script text for the probe repository
probe step-signal-both 'echo "not ok 1 - a"; echo "ok 2 - b"; kill -SEGV $$' 'echo "not ok 1 - a"; kill -SEGV $$' \
  bash -c "$RUNNER step tests bash t.sh; exit \$rc"
assert_exit "a step killed by a signal on both runs records fail" 3 "$PROBE_RC"
assert_contains "the refusal says a step was killed" "$PROBE_OUT" "a step was killed by a signal"
assert_contains "the ready reference warns against fail-fast steps" "$(tr '\n' ' ' <"$REF" | tr -s ' ')" "Give no step a fail-fast flag"

mkdir -p "$TEST_TMPDIR/shim"
cat >"$TEST_TMPDIR/shim/awk" <<EOF
#!/usr/bin/env bash
[[ "\$*" == *failing-checks.awk* ]] && exit 2
exec "$(command -v awk)" "\$@"
EOF
chmod +x "$TEST_TMPDIR/shim/awk"
PATH="$TEST_TMPDIR/shim:$PATH" probe unlisted 'echo "not ok 1 - a"; exit 1' 'echo "not ok 1 - a"; echo "ok 2 - b"; exit 1' bash t.sh
assert_exit "failing tests that cannot be listed record fail" 3 "$PROBE_RC"
assert_contains "the refusal says that the tests cannot be listed" "$PROBE_OUT" "cannot list the failing tests of the head"

bash "$SCRIPT" check --head "$C2" --dir "$RT" -- true >/dev/null 2>&1
assert_exit "a command on check is a usage error" 1 "$?"

[[ $FAILED -eq 0 ]] || exit 1
