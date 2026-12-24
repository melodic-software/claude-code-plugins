#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# shellcheck source=harness-lib.sh
source "$SCRIPT_DIR/harness-lib.sh"
harness_require_python
RATCHET="$SCRIPT_DIR/ratchet.py"
readonly RATCHET

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

WORK="$(mktemp -d)" || exit 2
readonly WORK
trap 'rm -rf "$WORK"' EXIT

ceilings() {
  "$HARNESS_PYTHON" -c 'import json, sys
json.dump({"counters": [{"name": "hook", "command": sys.argv[2], "field": "spawns",
  "ceiling": int(sys.argv[3]), "goal": "hook stays at one spawn"}]}, open(sys.argv[1], "w"))' \
    "$1" "$2" "$3"
}

ratchet() { capture "$HARNESS_PYTHON" "$RATCHET" "$@"; }

F="$WORK/r.json"

ceilings "$F" 'echo "hook spawns=3 rc=0"' 4
ratchet check --file "$F"
assert_eq "below the ceiling exits 0" "0" "$RUN_RC"
assert_contains "below the ceiling offers to tighten" "propose-tighten can lower it" "$RUN_OUT"

ceilings "$F" 'echo "hook spawns=4 rc=0"' 4
ratchet check --file "$F"
assert_eq "at the ceiling exits 0" "0" "$RUN_RC"

ceilings "$F" 'echo "hook spawns=5 rc=0"' 4
ratchet check --file "$F"
assert_eq "above the ceiling exits 1" "1" "$RUN_RC"
assert_contains "the regression names the counter and both numbers" \
  "ABOVE  hook: spawns=5 > ceiling 4" "$RUN_OUT"

printf '{"counters": [' >"$F"
ratchet check --file "$F"
assert_eq "malformed JSON is refused" "2" "$RUN_RC"
assert_contains "the refusal says why" "not valid JSON" "$RUN_OUT"

printf '{"counters": [{"name": "hook", "command": "true", "field": "spawns", "ceilling": 4, "goal": "g"}]}' >"$F"
ratchet check --file "$F"
assert_eq "a misspelled key is refused, not read as no ceiling" "2" "$RUN_RC"

printf '{"counters": [{"name": "hook", "command": "true", "field": "spawns", "ceiling": true, "goal": "g"}]}' >"$F"
ratchet check --file "$F"
assert_eq "a boolean ceiling is refused" "2" "$RUN_RC"

for bad in NaN Infinity -Infinity; do
  printf '{"counters": [{"name": "hook", "command": "echo spawns=999", "field": "spawns", "ceiling": %s, "goal": "g"}]}' "$bad" >"$F"
  ratchet check --file "$F"
  assert_eq "a $bad ceiling is refused" "2" "$RUN_RC"
done

ceilings "$F" "echo spawns=$(printf '9%.0s' {1..400}).0" 4
ratchet check --file "$F"
assert_eq "a non-finite measured value is refused" "2" "$RUN_RC"
assert_contains "the refusal says not finite" "not a finite number" "$RUN_OUT"

ceilings "$F" 'echo "hook calls=3 rc=0"' 4
ratchet check --file "$F"
assert_eq "a missing field is refused" "2" "$RUN_RC"
assert_contains "the refusal names the field" "no numeric spawns=<number>" "$RUN_OUT"

ceilings "$F" 'echo "hook spawns=many"' 4
ratchet check --file "$F"
assert_eq "a non-numeric field is refused" "2" "$RUN_RC"

ceilings "$F" 'echo "hook spawns=0"; exit 3' 4
ratchet check --file "$F"
assert_eq "a failed command is refused even when it printed a count" "2" "$RUN_RC"
assert_contains "the refusal names the exit status" "exited 3" "$RUN_OUT"

printf '{"counters": []}' >"$F"
ratchet check --file "$F"
assert_eq "a check over no counters is refused, not passed" "2" "$RUN_RC"

ratchet check --file "$WORK/absent.json"
assert_eq "a missing ceilings file is refused" "2" "$RUN_RC"

ceilings "$F" 'echo "hook spawns=2"' 4
ratchet propose-tighten --file "$F"
assert_eq "a dry run exits 0" "0" "$RUN_RC"
assert_contains "the dry run prints the new ceiling" "TIGHTEN hook: ceiling 4 -> 2" "$RUN_OUT"
assert_contains "the dry run leaves the file alone" '"ceiling": 4' "$(<"$F")"

ratchet propose-tighten --file "$F" --write
assert_eq "--write exits 0" "0" "$RUN_RC"
assert_contains "--write records the lower ceiling" '"ceiling": 2' "$(<"$F")"

ratchet propose-tighten --file "$F"
assert_contains "at the ceiling there is nothing to tighten" "no ceiling can tighten" "$RUN_OUT"

ceilings "$F" 'echo "hook spawns=9"' 4
ratchet propose-tighten --file "$F" --write
assert_eq "propose-tighten over a regression exits 1" "1" "$RUN_RC"
assert_contains "a regression blocks the write" '"ceiling": 4' "$(<"$F")"

DIP="$WORK/dip"
ceilings "$F" "n=\$(cat '$DIP' 2>/dev/null || echo 2); echo \$((n + 1)) >'$DIP'; echo spawns=\$n" 4
ratchet propose-tighten --file "$F" --write
assert_eq "a dip the second run does not repeat is refused" "2" "$RUN_RC"
assert_contains "a one-run dip never lowers the ceiling" '"ceiling": 4' "$(<"$F")"

printf '{"counters": []}' >"$F"
ratchet propose-tighten --file "$F"
assert_eq "propose-tighten over no counters is refused" "2" "$RUN_RC"

A="$WORK/new-dir/added.json"
ratchet add --file "$A" --name hook --field spawns --goal "one spawn" --command 'echo "spawns=1"'
assert_eq "add creates a missing file" "0" "$RUN_RC"
assert_contains "add records the measured value as the ceiling" '"ceiling": 1' "$(<"$A")"
ratchet check --file "$A"
assert_eq "the added counter passes its own check" "0" "$RUN_RC"

ratchet add --file "$A" --name hook --field spawns --goal "g" --command 'echo "spawns=1"'
assert_eq "a duplicate name is refused" "2" "$RUN_RC"

COUNT="$WORK/count"
ratchet add --file "$A" --name drifts --field spawns --goal "g" \
  --command "n=\$(cat '$COUNT' 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n >'$COUNT'; echo spawns=\$n"
assert_eq "a counter that disagrees with itself is refused" "2" "$RUN_RC"
assert_contains "the refusal shows both runs" "measured 1 then 2" "$RUN_OUT"
assert_not_contains "nothing is recorded for it" "drifts" "$(<"$A")"

tally() { printf "n=\$(cat '%s' 2>/dev/null || echo 0); echo \$((n + 1)) >'%s'; echo spawns=1" "$1" "$1"; }

R="$WORK/runs.json"
ratchet add --file "$R" --name twice --field spawns --goal "g" --command "$(tally "$WORK/t2")"
assert_eq "add without --runs exits 0" "0" "$RUN_RC"
assert_eq "add without --runs measures twice" "2" "$(<"$WORK/t2")"

ratchet add --file "$R" --name once --field spawns --goal "g" --runs 1 --command "$(tally "$WORK/t1")"
assert_eq "add --runs 1 exits 0" "0" "$RUN_RC"
assert_eq "add --runs 1 measures once" "1" "$(<"$WORK/t1")"

THIRD="$WORK/third"
ratchet add --file "$R" --name late --field spawns --goal "g" --runs 3 \
  --command "n=\$(cat '$THIRD' 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n >'$THIRD'; echo spawns=\$((n / 3 + 1))"
assert_eq "add --runs 3 refuses a disagreement on the third run" "2" "$RUN_RC"
assert_contains "the refusal shows all three runs" "measured 1 then 1 then 2" "$RUN_OUT"
assert_not_contains "nothing is recorded for it" "late" "$(<"$R")"

for bad in 0 -1; do
  ratchet add --file "$R" --name zero --field spawns --goal "g" --runs "$bad" --command 'echo spawns=1'
  assert_eq "add --runs $bad is refused" "2" "$RUN_RC"
  assert_contains "the --runs $bad refusal states the minimum" "at least 1" "$RUN_OUT"
done

ceilings "$F" "n=\$(cat '$WORK/dip1' 2>/dev/null || echo 2); echo \$((n + 1)) >'$WORK/dip1'; echo spawns=\$n" 4
ratchet propose-tighten --file "$F" --write --runs 1
assert_eq "propose-tighten --runs 1 exits 0" "0" "$RUN_RC"
assert_contains "propose-tighten --runs 1 records the one-run value" '"ceiling": 2' "$(<"$F")"

ratchet propose-tighten --file "$F" --runs 0
assert_eq "propose-tighten --runs 0 is refused" "2" "$RUN_RC"
assert_contains "the propose-tighten refusal states the minimum" "at least 1" "$RUN_OUT"

per_file() {
  "$HARNESS_PYTHON" -c 'import json, sys
data = {"counters": [{"name": "lint", "command": sys.argv[2], "field": "violations",
  "ceilings": json.loads(sys.argv[3]), "goal": "no new lint violations"}]}
if len(sys.argv) > 4: data["break_glass"] = sys.argv[4] == "true"
json.dump(data, open(sys.argv[1], "w"))' "$@"
}

P="$WORK/per-file.json"
A_SRC="$WORK/a.ts"
B_SRC="$WORK/b.ts"
: >"$A_SRC"
: >"$B_SRC"

per_file "$P" "printf '%s violations=1\n%s violations=1\n' '$A_SRC' '$B_SRC'" "{\"$A_SRC\": 3}"
ratchet check --file "$P"
assert_eq "a new violation in file b fails though the total fell" "1" "$RUN_RC"
assert_contains "the failure names file b" "ABOVE  lint: $B_SRC violations=1 > ceiling 0" "$RUN_OUT"
assert_not_contains "file a below its ceiling is not named as above" "ABOVE  lint: $A_SRC" "$RUN_OUT"

per_file "$P" "printf '%s violations=2\n' '$A_SRC'" "{\"$A_SRC\": 3}"
ratchet check --file "$P"
assert_eq "every file at or below its ceiling exits 0" "0" "$RUN_RC"
assert_contains "the pass offers to tighten" "propose-tighten can lower 1" "$RUN_OUT"

per_file "$P" "echo 'garbage line'" "{}"
ratchet check --file "$P"
assert_eq "a line that is not '<path> <field>=<n>' is refused" "2" "$RUN_RC"

per_file "$P" "printf '%s violations=1\n%s violations=1\n' '$A_SRC' '$A_SRC'" "{}"
ratchet check --file "$P"
assert_eq "a file printed twice is refused" "2" "$RUN_RC"

per_file "$P" "true" "{\"$A_SRC\": -1}"
ratchet check --file "$P"
assert_eq "a negative file ceiling is refused" "2" "$RUN_RC"

per_file "$P" "printf '%s violations=1\n' '$A_SRC'" "{\"$A_SRC\": 3, \"$B_SRC\": 2}"
ratchet propose-tighten --file "$P" --write
assert_eq "per-file propose-tighten exits 0" "0" "$RUN_RC"
assert_contains "the lowered file ceiling is recorded" "\"$A_SRC\": 1" "$(<"$P")"
assert_not_contains "a file at 0 leaves the ceilings" "$B_SRC" "$(<"$P")"

per_file "$P" "printf '%s violations=1\n%s violations=1\n' '$A_SRC' '$B_SRC'" "{\"$A_SRC\": 3}"
ratchet propose-tighten --file "$P" --write
assert_eq "per-file propose-tighten over a new file's violation exits 1" "1" "$RUN_RC"
assert_contains "the regression blocks the write" "\"$A_SRC\": 3" "$(<"$P")"

PA="$WORK/per-file-added.json"
ratchet add --file "$PA" --per-file --break-glass off --name lint --field violations --goal "g" \
  --command "printf '%s violations=2\n%s violations=0\n' '$A_SRC' '$B_SRC'"
assert_eq "add --per-file exits 0" "0" "$RUN_RC"
assert_contains "add --per-file records a ceiling per file" "\"$A_SRC\": 2" "$(<"$PA")"
assert_not_contains "a file at 0 gets no ceiling" "\"$B_SRC\": 0" "$(<"$PA")"
assert_contains "add --break-glass records the setting" '"break_glass": false' "$(<"$PA")"

PK="$WORK/per-file-kept.json"
printf '{"break_glass": true, "counters": []}\n' >"$PK"
ratchet add --file "$PK" --per-file --break-glass off --name lint --field violations --goal "g" \
  --command "printf '%s violations=2\n' '$A_SRC'"
assert_eq "add with a break_glass key exits 0" "0" "$RUN_RC"
assert_contains "the file's break_glass key wins over --break-glass" '"break_glass": true' "$(<"$PK")"

OVER="printf '%s violations=1\n' '$B_SRC'"
VALID="// ratchet-break-glass(lint): reason=vendor bug; expires=2999-01-01; approved-by=alice"

printf '%s\n' "$VALID" >"$B_SRC"
per_file "$P" "$OVER" "{}" true
ratchet check --file "$P"
assert_eq "a valid exception holds a file one above its ceiling" "0" "$RUN_RC"
assert_contains "the held file is reported" "EXCEPT lint: $B_SRC" "$RUN_OUT"

per_file "$P" "$OVER" "{}" false
ratchet check --file "$P"
assert_eq "with break glass off the exception is not read" "1" "$RUN_RC"

per_file "$P" "$OVER" "{}"
ratchet check --file "$P"
assert_eq "with break glass absent the exception is not read" "1" "$RUN_RC"

per_file "$P" "printf '%s violations=2\n' '$B_SRC'" "{}" true
ratchet check --file "$P"
assert_eq "one exception holds one violation, not two" "1" "$RUN_RC"

for bad in "reason=x; expires=2999-01-01" "reason=x; approved-by=alice" \
  "expires=2999-01-01; approved-by=alice" "reason=x; expires=soon; approved-by=alice"; do
  printf '# ratchet-break-glass(lint): %s\n' "$bad" >"$B_SRC"
  per_file "$P" "$OVER" "{}" true
  ratchet check --file "$P"
  assert_eq "an exception with '$bad' fails the check" "1" "$RUN_RC"
  assert_contains "the failure names the exception" "BROKEN lint: break-glass exception at $B_SRC:1" "$RUN_OUT"
done

printf '%s\n' "// ratchet-break-glass(lint): reason=x; expires=2000-01-01; approved-by=alice" >"$B_SRC"
per_file "$P" "$OVER" "{}" true
ratchet check --file "$P"
assert_eq "an expired exception fails the check" "1" "$RUN_RC"
assert_contains "the failure says it expired" "expired 2000-01-01" "$RUN_OUT"

printf '%s\n' "/* ratchet-break-glass(lint): reason=x */" >"$B_SRC"
per_file "$P" "printf '%s violations=0\n' '$B_SRC'" "{}" true
ratchet check --file "$P"
assert_eq "a malformed exception in a file at its ceiling fails" "1" "$RUN_RC"

printf '%s\n' "// ratchet-break-glass(other): reason=x; expires=2999-01-01; approved-by=alice" >"$B_SRC"
per_file "$P" "$OVER" "{}" true
ratchet check --file "$P"
assert_eq "an exception for another counter holds nothing" "1" "$RUN_RC"

per_file "$P" "true" "{}"
"$HARNESS_PYTHON" -c 'import json, sys
data = json.load(open(sys.argv[1])); data["break_glass"] = "yes"; json.dump(data, open(sys.argv[1], "w"))' "$P"
ratchet check --file "$P"
assert_eq "a non-boolean break_glass is refused" "2" "$RUN_RC"
assert_contains "the refusal names the key" '"break_glass" must be true or false' "$RUN_OUT"

QUICK='import importlib.util, signal, sys
spec = importlib.util.spec_from_file_location("ratchet", sys.argv[1])
ratchet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ratchet)
ratchet.TIMEOUT_SECONDS, ratchet.STOP_GRACE_SECONDS = int(sys.argv[2]), int(sys.argv[3])
signal.signal(signal.SIGINT, signal.default_int_handler)
sys.argv = sys.argv[3:]
raise SystemExit(ratchet.main())'

quick_ratchet() { capture "$HARNESS_PYTHON" -c "$QUICK" "$RATCHET" "$@"; }

child_state() {
  local pid
  pid="$(cat "$CHILD" 2>/dev/null)"
  if [[ -z "$pid" ]]; then
    echo "never started"
  elif ! kill -0 "$pid" 2>/dev/null || [[ "$(ps -o stat= -p "$pid" 2>/dev/null)" == *Z* ]]; then
    echo stopped
  else
    kill -KILL "$pid" 2>/dev/null
    echo running
  fi
}

wait_for_file() {
  for _ in {1..100}; do
    [[ ! -s "$1" ]] || return 0
    sleep 0.1
  done
}

signal_ratchet() {
  local signal="$1" ready="$2" pid
  shift 2
  "$HARNESS_PYTHON" "$@" >/dev/null 2>&1 &
  pid=$!
  wait_for_file "$ready"
  kill -s "$signal" "$pid"
  wait "$pid"
  RUN_RC=$?
}

CHILD="$WORK/child.pid"
TERMS="$WORK/terms"
SLEEPER="sleep 30 & echo \$! >'$CHILD'; wait"
STUBBORN="sh -c 'trap \"echo term >>$TERMS\" TERM; while :; do sleep 0.1; done' & echo \$! >'$CHILD'; wait"

ceilings "$F" "$SLEEPER" 4
quick_ratchet 1 1 check --file "$F"
assert_eq "a counter past its time limit is refused" "2" "$RUN_RC"
assert_contains "the refusal is the HARNESS FAIL time-limit message" "HARNESS FAIL: counter 'hook': the command ran past 1s." "$RUN_OUT"
assert_eq "a counter past its time limit leaves no child running" "stopped" "$(child_state)"

rm -f "$CHILD"
ceilings "$F" "$STUBBORN" 4
quick_ratchet 1 1 check --file "$F"
assert_eq "a counter whose child outlives SIGTERM is refused" "2" "$RUN_RC"
assert_contains "the child is sent SIGTERM first" "term" "$(cat "$TERMS" 2>/dev/null)"
assert_eq "a child that outlives SIGTERM is killed after the grace" "stopped" "$(child_state)"

rm -f "$CHILD" "$TERMS"
signal_ratchet TERM "$TERMS" -c "$QUICK" "$RATCHET" 1 3 check --file "$F"
assert_eq "a SIGTERM during the grace still ends with the time-limit refusal" "2" "$RUN_RC"
assert_eq "a SIGTERM during the grace does not skip the SIGKILL" "stopped" "$(child_state)"

rm -f "$CHILD"
ceilings "$F" "$SLEEPER" 4
signal_ratchet TERM "$CHILD" "$RATCHET" check --file "$F"
assert_eq "a SIGTERM to the ratchet ends it with status 143" "143" "$RUN_RC"
assert_eq "a SIGTERM to the ratchet leaves no child of its counter running" "stopped" "$(child_state)"

rm -f "$CHILD"
signal_ratchet INT "$CHILD" -c "$QUICK" "$RATCHET" 300 1 check --file "$F"
assert_eq "a Ctrl-C to the ratchet ends it with status 130" "130" "$RUN_RC"
assert_eq "a Ctrl-C to the ratchet leaves no child of its counter running" "stopped" "$(child_state)"

exit_within() {
  local i
  EXIT_RC="still running after $1 s"
  for ((i = 0; i < $1 * 10; i++)); do
    if ! kill -0 "$2" 2>/dev/null; then
      wait "$2"
      EXIT_RC=$?
      return
    fi
    sleep 0.1
  done
  kill -KILL "$2" 2>/dev/null
  wait "$2" 2>/dev/null
}

SIGNAL_AT_START='import importlib.util, os, pathlib, signal, subprocess, sys, time
spec = importlib.util.spec_from_file_location("ratchet", sys.argv[1])
ratchet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ratchet)
ratchet.TIMEOUT_SECONDS = ratchet.STOP_GRACE_SECONDS = 1
child, real_popen = pathlib.Path(sys.argv[2]), subprocess.Popen
def popen(*args, **kwargs):
    process = real_popen(*args, **kwargs)
    for _ in range(100):
        if child.exists() and child.stat().st_size:
            break
        time.sleep(0.1)
    os.kill(os.getpid(), signal.SIGTERM)
    return process
subprocess.Popen = popen
sys.argv = sys.argv[2:]
raise SystemExit(ratchet.main())'

rm -f "$CHILD"
ceilings "$F" "$SLEEPER" 4
"$HARNESS_PYTHON" -c "$SIGNAL_AT_START" "$RATCHET" "$CHILD" check --file "$F" >/dev/null 2>&1 &
exit_within 20 $!
assert_eq "a signal that lands while the counter starts ends the ratchet with status 143" "143" "$EXIT_RC"
assert_eq "a signal that lands while the counter starts leaves no child running" "stopped" "$(child_state)"

REPO="$WORK/repo"
mkdir -p "$REPO/src"
git -C "$REPO" init -q -b main
git -C "$REPO" config user.name test
git -C "$REPO" config user.email test@example.com
git -C "$REPO" config commit.gpgsign false

allow() { printf '%s\n' "$1" >"$REPO/ratchets.json"; }
commit() { git -C "$REPO" add -A && git -C "$REPO" commit -q -m "$1"; }
check_since() {
  RUN_OUT="$(cd "$REPO" && "$HARNESS_PYTHON" "$RATCHET" check --file ratchets.json --base-ref "$1" 2>&1)"
  RUN_RC=$?
}
lint_counter() {
  printf '{"name": "lint", "command": "%s", "field": "violations", "ceilings": %s, "goal": "g"}' \
    "${2:-cat counts.txt}" "$1"
}
one_ceiling() {
  printf '{"name": "spawns", "command": "echo spawns=1", "field": "spawns", "ceiling": %s, "goal": "g"}' "$1"
}
loosened() {
  allow "$2"
  check_since main
  assert_eq "$1 without a reason exits 1" "1" "$RUN_RC"
  assert_contains "$1 is named" "$3" "$RUN_OUT"
  assert_contains "$1 names the way out and what is not a fix" "is not a fix" "$RUN_OUT"
}

printf 'one\ntwo\n' >"$REPO/src/a.ts"
printf 'src/a.ts violations=2\n' >"$REPO/counts.txt"
commit "no ceilings yet"
git -C "$REPO" branch before-ceilings
BASE_COUNTERS="$(lint_counter '{"src/a.ts": 2}'), $(one_ceiling 1)"
allow "{\"counters\": [$BASE_COUNTERS], \"reasons\": {\"lint\": \"first raise\"}}"
commit "ceilings"
git -C "$REPO" switch -q -c change

check_since main
assert_eq "an unchanged ceilings file passes against its base" "0" "$RUN_RC"
assert_not_contains "an unchanged ceilings file is not called looser" "LOOSER" "$RUN_OUT"

RAISED="$(lint_counter '{"src/a.ts": 3}'), $(one_ceiling 1)"
loosened "a raised ceiling" "{\"counters\": [$RAISED]}" "LOOSER lint: src/a.ts ceiling 2 -> 3"
loosened "a raise under the base's old reason" \
  "{\"counters\": [$RAISED], \"reasons\": {\"lint\": \"first raise\"}}" "LOOSER lint: src/a.ts ceiling 2 -> 3"
loosened "a raise under the base's old reason with other spacing" \
  "{\"counters\": [$RAISED], \"reasons\": {\"lint\": \"first  raise \"}}" "LOOSER lint: src/a.ts ceiling 2 -> 3"
allow "{\"counters\": [$RAISED], \"reasons\": {\"lint\": \"the generated client adds one\"}}"
check_since main
assert_eq "a raised ceiling with a new reason passes" "0" "$RUN_RC"
assert_contains "the accepted raise is still shown" "LOOSER lint: src/a.ts ceiling 2 -> 3" "$RUN_OUT"
assert_contains "the accepted raise shows its reason" "REASON lint: the generated client adds one" "$RUN_OUT"

loosened "a ceiling for another file" \
  "{\"counters\": [$(lint_counter '{"src/a.ts": 2, "src/b.ts": 1}'), $(one_ceiling 1)]}" "LOOSER lint: src/b.ts ceiling 0 -> 1"
loosened "a raised single ceiling" \
  "{\"counters\": [$(lint_counter '{"src/a.ts": 2}'), $(one_ceiling 4)]}" "LOOSER spawns: ceiling 1 -> 4"
loosened "a changed command" \
  "{\"counters\": [$(lint_counter '{"src/a.ts": 2}' true), $(one_ceiling 1)]}" "LOOSER lint: command 'cat counts.txt' -> 'true'"
loosened "a removed counter" \
  "{\"counters\": [$(one_ceiling 1)]}" "LOOSER lint: the counter was removed or renamed"
loosened "break glass switched on" \
  "{\"break_glass\": true, \"counters\": [$BASE_COUNTERS]}" "LOOSER break_glass: switched on"

allow "{\"counters\": [$BASE_COUNTERS, {\"name\": \"extra\", \"command\": \"echo n=5\", \"field\": \"n\", \"ceiling\": 5, \"goal\": \"g\"}]}"
check_since main
assert_eq "a new counter needs no reason" "0" "$RUN_RC"

git -C "$REPO" mv src/a.ts src/renamed.ts
printf 'src/renamed.ts violations=2\n' >"$REPO/counts.txt"
allow "{\"counters\": [$(lint_counter '{"src/renamed.ts": 2}'), $(one_ceiling 1)]}"
check_since main
assert_eq "a renamed file keeps its ceiling" "0" "$RUN_RC"
loosened "a renamed file whose old path keeps its ceiling too" \
  "{\"counters\": [$(lint_counter '{"src/a.ts": 2, "src/renamed.ts": 2}'), $(one_ceiling 1)]}" \
  "LOOSER lint: src/renamed.ts ceiling 0 -> 2 (renamed from src/a.ts: remove that entry)"
git -C "$REPO" reset -q --hard

check_since before-ceilings
assert_eq "a ceilings file the base does not have passes" "0" "$RUN_RC"
assert_contains "the pass says that nothing was compared" "NOTE   ratchets.json is new since before-ceilings" "$RUN_OUT"

check_since no-such-ref
assert_eq "a base ref git cannot resolve is refused" "2" "$RUN_RC"

check_since ""
assert_eq "an empty base ref is refused" "2" "$RUN_RC"
assert_contains "the refusal says that nothing would be compared" "is empty, so nothing would be compared" "$RUN_OUT"

git -C "$REPO" switch -q --orphan unrelated
allow "{\"counters\": [$BASE_COUNTERS]}"
commit "no common commit"
check_since main
assert_eq "a base without a common commit is refused" "2" "$RUN_RC"
assert_contains "the refusal says how to get the common commit" "Fetch the full history of both" "$RUN_OUT"
git -C "$REPO" switch -q change

allow "{\"counters\": [$BASE_COUNTERS], \"reasons\": {\"lint\": \" \"}}"
check_since main
assert_eq "an empty reason is refused" "2" "$RUN_RC"
git -C "$REPO" reset -q --hard

printf 'src/a.ts violations=4\nsrc/b.ts violations=1\n' >"$REPO/counts.txt"
check_since main
assert_eq "counts above their ceilings exit 1" "1" "$RUN_RC"
assert_contains "the failure says how many are too many" "src/a.ts violations=4 > ceiling 2, 2 too many" "$RUN_OUT"
assert_contains "the failure names the command that prints the counts" "This command prints the counts: cat counts.txt" "$RUN_OUT"
assert_contains "the failure says what is not a fix" \
  "Raising a ceiling, changing the command or excluding a file is not a fix" "$RUN_OUT"
printf 'src/a.ts violations=2\n' >"$REPO/counts.txt"
check_since main
assert_eq "removing the new occurrences clears the failure" "0" "$RUN_RC"

[[ "${FAILED:-0}" -eq 0 ]] || exit 1
echo "OK: ratchet ceilings"
exit 0
