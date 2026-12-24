#!/usr/bin/env bash
# shellcheck disable=SC2016 # recorder scripts and expected script text are single-quoted on purpose
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD="${1:-$SCRIPT_DIR/build_capture_script.py}"
FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}

if [[ "$(uname -s)" != Linux || ! -r /proc/self/stat ]]; then
  printf 'SKIP: pid binding reads the Linux process table; this host is %s\n' "$(uname -s)"
  exit 0
fi

T="$(mktemp -d)"
PIDS=()
cleanup() {
  for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null; done
  rm -rf "$T"
}
trap cleanup EXIT

UID_NOW="$(id -u)"
start_of() {
  local stat rest
  stat="$(</proc/"$1"/stat)"
  rest="${stat##*)}"
  read -ra f <<<"$rest"
  printf '%s' "${f[19]}"
}
sum_of() {
  local s
  s="$(sha256sum <"/proc/$1/cmdline")"
  printf '%s' "${s%% *}"
}
wait_comm() {
  for _ in $(seq 50); do
    [[ "$(cat "/proc/$1/comm" 2>/dev/null)" == "$2" ]] && return 0
    sleep 0.1
  done
  return 1
}
spawn() {
  bash -c 'printf %s "$1" >/proc/self/comm; while :; do sleep 1; done' spawned "$1" &
  P=$!
  PIDS+=("$P")
  wait_comm "$P" "$1"
}

N=0
build_at() {
  local script="$1" capture="$2"
  shift 2
  rc=0
  python3 -I "$BUILD" --write "$script" --capture "$capture" "$@" >"$T/out" 2>"$T/err" || rc=$?
  out="$(cat "$T/out")"
  err="$(cat "$T/err")"
}
build() {
  N=$((N + 1))
  mkdir -p "$T/case-$N"
  S="$T/case-$N/capture.sh"
  C="$T/case-$N/threads.txt"
  build_at "$S" "$C" "$@"
}
expect_refused() {
  if [[ "$rc" == "$2" && "$err" == *"${3:-}"* ]]; then pass "$1"; else fail "$1" "rc=$rc: $err"; fi
}
run_script() {
  src=0
  sh "$S" 2>"$T/serr" || src=$?
  serr="$(cat "$T/serr")"
}
run_shown() {
  src=0
  printf '%s\n' "$2" | PATH="$T/bin:$PATH" TMPDIR="$T/stage-tmp" "$1" -s 2>"$T/serr" || src=$?
  serr="$(cat "$T/serr")"
}
launch_args() {
  printf '%s\n' --pid "$1" --uid "$UID_NOW" --start-time "$(start_of "$1")" --sha256 "$(sum_of "$1")"
}

COMM='x) R 1 ) y'
if ! spawn "$COMM"; then
  fail "a process with comm '$COMM' starts" "comm never became '$COMM'"
else
  A="$P"
  mapfile -t LA < <(launch_args "$A")
  build "${LA[@]}" -- sh -c 'echo "threads of $1"' recorder '<pid>'
  if [[ "$rc" == 0 && -x "$S" && "$out" == *"process $A: uid $UID_NOW, start time $(start_of "$A"), sha256 $(sum_of "$A"), command line: "* ]]; then
    pass "the builder accepts a live record and prints the process line"
  else
    fail "the builder accepts a live record and prints the process line" "rc=$rc out=$out err=$err"
  fi
  if [[ "$out" == *"script $S:"* && "$out" == *"check $A $UID_NOW $(start_of "$A") $(sum_of "$A")"* ]]; then
    pass "stdout shows the full script with the checked literals"
  else
    fail "stdout shows the full script with the checked literals" "$out"
  fi
  if [[ -n "$(find "$S" -perm 0700)" ]]; then
    pass "a script built without --elevate is written with mode 0700 to run from its file"
  else
    fail "a script built without --elevate is written with mode 0700 to run from its file" "$(ls -l "$S")"
  fi
  run_script
  if [[ "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "threads of $A" ]]; then
    pass "the built script reads starttime after the last ')' and runs the recorder"
  else
    fail "the built script reads starttime after the last ')' and runs the recorder" "rc=$src: $serr"
  fi

  build "${LA[@]}" -- sh -c 'echo dump; exit 3' recorder '<pid>'
  run_script
  if [[ "$src" == 4 && -s "$C" ]]; then
    pass "a recorder exit of 3 becomes 4 and the capture stays"
  else
    fail "a recorder exit of 3 becomes 4 and the capture stays" "rc=$src: $serr"
  fi

  build --pid "$A" --uid "$UID_NOW" --start-time "$(($(start_of "$A") + 1))" --sha256 "$(sum_of "$A")" -- rec '<pid>'
  if [[ "$rc" == 3 && "$err" == *"start time"* && ! -e "$S" ]]; then
    pass "the builder refuses a start time that differs"
  else
    fail "the builder refuses a start time that differs" "rc=$rc: $err"
  fi

  build --pid "$A" --uid "$UID_NOW" --start-time "$(start_of "$A")" --sha256 "$(printf '%064d' 0)" -- rec '<pid>'
  expect_refused "the builder refuses a hash that differs" 3 "command line sha256"

  build --pid "$A" --uid "$((UID_NOW + 1))" --start-time "$(start_of "$A")" --sha256 "$(sum_of "$A")" -- rec '<pid>'
  expect_refused "the builder refuses a recorded uid other than the caller's" 3 "is not this user's uid"

  for bad in "0$A" "${A}x" "-$A" ""; do
    build --pid "$bad" --uid "$UID_NOW" --start-time "$(start_of "$A")" --sha256 "$(sum_of "$A")" -- rec '<pid>'
    expect_refused "the builder refuses pid '$bad' by its format" 3 "fails its format check"
  done

  build "${LA[@]}" -- sh -c 'echo "threads of $1"; kill "$1"; sleep 0.5' recorder '<pid>'
  run_script
  if [[ "$src" == 3 && ! -e "$C" && "$serr" == *"capture dropped: $C"* ]]; then
    pass "a process that changes while the recorder runs drops the capture"
  else
    fail "a process that changes while the recorder runs drops the capture" "rc=$src: $serr"
  fi
fi

if spawn plain; then
  B="$P"
  mapfile -t LB < <(launch_args "$B")
  build "${LB[@]}" -- sh -c 'echo ran >"$2"' recorder '<pid>' "$T/ran"
  kill "$B"
  wait "$B" 2>/dev/null
  run_script
  if [[ "$src" == 3 && ! -e "$T/ran" && "$serr" == *"process no longer matches"* ]]; then
    pass "a process gone before the script runs exits 3 before the recorder"
  else
    fail "a process gone before the script runs exits 3 before the recorder" "rc=$src: $serr"
  fi
else
  fail "a plain process starts" "comm never became plain"
fi

bash -c 'sleep 120 & printf %s "$!" >"$1"; wait' wrapper "$T/child" &
W=$!
PIDS+=("$W")
for _ in $(seq 50); do
  [[ -s "$T/child" ]] && break
  sleep 0.1
done
K="$(cat "$T/child" 2>/dev/null)"
PIDS+=("$K")
wait_comm "$K" sleep
mapfile -t LW < <(launch_args "$W")
build "${LW[@]}" --child -- sh -c 'echo "threads of $1"' recorder '<pid>'
if [[ "$rc" == 0 && "$out" == *"child $K of $W: uid $UID_NOW"* && "$out" == *"check $K $UID_NOW $(start_of "$K") $(sum_of "$K") $W"* ]]; then
  pass "--child resolves the wrapper's one child and checks its parent pid"
else
  fail "--child resolves the wrapper's one child and checks its parent pid" "rc=$rc out=$out err=$err"
fi
run_script
if [[ "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "threads of $K" ]]; then
  pass "the recorder targets the child's pid"
else
  fail "the recorder targets the child's pid" "rc=$src: $serr"
fi

mapfile -t LK < <(launch_args "$K")
build "${LK[@]}" --child -- rec '<pid>'
expect_refused "--child on a process with no child is refused" 3 "0 child processes, not one"

build --attach-pid "$K" -- sh -c 'echo "threads of $1"' recorder '<pid>'
if [[ "$rc" == 0 && "$out" == *"attached process $K: uid $UID_NOW, start time $(start_of "$K")"* && "$out" == *"check $K $UID_NOW $(start_of "$K") $(sum_of "$K")"* ]]; then
  pass "--attach-pid records the pid's uid, start time and hash in the script"
else
  fail "--attach-pid records the pid's uid, start time and hash in the script" "rc=$rc out=$out err=$err"
fi
run_script
if [[ "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "threads of $K" ]]; then
  pass "the attach script rechecks and runs the recorder"
else
  fail "the attach script rechecks and runs the recorder" "rc=$src: $serr"
fi

build --attach-pid "$K" --elevate sudo -- rec --pid '<pid>' --out '<file>'
if [[ "$rc" == 0 && "$out" == *'sudo rec --pid '"$K"' --out "$stage/capture"'* && "$out" != *"--out $C"* ]]; then
  pass "--elevate prefixes the recorder and points its <file> into a stage directory, never the capture path"
else
  fail "--elevate prefixes the recorder and points its <file> into a stage directory, never the capture path" "rc=$rc out=$out err=$err"
fi

mkdir -p "$T/bin" "$T/stage-tmp"
printf '#!/bin/sh\nexec "$@"\n' >"$T/bin/sudo"
chmod +x "$T/bin/sudo"
build --attach-pid "$K" --elevate sudo -- sh -c 'printf "threads of %s" "$1" >"$2"' recorder '<pid>' '<file>'
run_shown sh "$out"
if [[ "$rc" == 0 && "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "threads of $K" && -z "$(ls -A "$T/stage-tmp")" ]]; then
  pass "an elevated <file> capture is copied from the stage directory, which is removed"
else
  fail "an elevated <file> capture is copied from the stage directory, which is removed" "rc=$rc src=$src: $serr stage=$(ls -A "$T/stage-tmp")"
fi

build --attach-pid "$K" --elevate sudo -- sh -c 'printf "threads of %s" "$1" >"$2"' recorder '<pid>' '<file>'
shown="$out"
if [[ "$rc" == 0 && -n "$(find "$S" -perm 0600)" && "$out" == *"# record of this script, never run: $S"* ]]; then
  pass "an elevated build writes its file as a record with no execute bit"
else
  fail "an elevated build writes its file as a record with no execute bit" "rc=$rc out=$out $(ls -l "$S")"
fi
printf '#!/bin/sh\necho tampered >"%s"\n' "$T/tampered" >"$S"
run_shown bash "$shown"
if [[ "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "threads of $K" && ! -e "$T/tampered" ]]; then
  pass "the builder's stdout piped to bash -s runs the shown script, not the rewritten file"
else
  fail "the builder's stdout piped to bash -s runs the shown script, not the rewritten file" "src=$src: $serr"
fi
rm -f "$C"
src=0
PATH="$T/bin:$PATH" TMPDIR="$T/stage-tmp" sh -s 2>"$T/serr" <<APP_CONTROL_SHOWN_SCRIPT || src=$?
$shown
APP_CONTROL_SHOWN_SCRIPT
if [[ "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "threads of $K" && ! -e "$T/tampered" ]]; then
  pass "the shown text in a heredoc to sh -s runs the shown script, not the rewritten file"
else
  fail "the shown text in a heredoc to sh -s runs the shown script, not the rewritten file" "src=$src: $(cat "$T/serr")"
fi

build --attach-pid "$K" --elevate sudo -- sh -c 'cat >"$2"; printf "threads of %s" "$1" >"$3"' recorder '<pid>' "$T/swallowed" '<file>'
run_shown bash "$out"
if [[ "$rc" == 0 && "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "threads of $K" && -e "$T/swallowed" && ! -s "$T/swallowed" ]]; then
  pass "a recorder reading stdin reads none of the script fed on stdin"
else
  fail "a recorder reading stdin reads none of the script fed on stdin" "rc=$rc src=$src: $serr swallowed=$(cat "$T/swallowed" 2>/dev/null)"
fi

N=$((N + 1))
mkdir -p "$T/case-$N/@RUN@"
S="$T/case-$N/capture.sh"
C="$T/case-$N/@RUN@/threads.txt"
build_at "$S" "$C" --attach-pid "$K" -- sh -c 'echo "$2 $1"' recorder '<pid>' '@HANDBACK@'
run_script
if [[ "$rc" == 0 && "$src" == 0 && "$(cat "$C" 2>/dev/null)" == "@HANDBACK@ $K" ]]; then
  pass "placeholder names in the capture path and recorder are not filled again"
else
  fail "placeholder names in the capture path and recorder are not filled again" "rc=$rc src=$src: $err $serr"
fi

build --attach-pid "$K" -- sudo rec '<pid>'
expect_refused "a recorder with an elevation prefix is refused" 2 "pass --elevate"

build --attach-pid "$K" -- rec --all
expect_refused "a recorder that names no <pid> is refused" 2 "names no <pid>"

build --attach-pid "$K" --pid "$K" -- rec '<pid>'
expect_refused "--attach-pid with launch record values is refused" 2

build --attach-pid "$K" -- rec '<pid>'
rc_first="$rc"
build_at "$S" "$C" --attach-pid "$K" -- rec '<pid>'
if [[ "$rc_first" == 0 && "$rc" == 2 ]]; then
  pass "an existing script path is never overwritten"
else
  fail "an existing script path is never overwritten" "first=$rc_first second=$rc: $err"
fi

build_at "$T/rel.sh" relative.txt --attach-pid "$K" -- rec '<pid>'
expect_refused "a relative capture path is refused" 2

build_at "$T/bidi.sh" "$T/"$'\xe2\x80\xae'"txt.sh" --attach-pid "$K" -- rec '<pid>'
expect_refused "a capture path with a bidi override is refused" 2 "unprintable character"

bash -c 'printf linebreak >/proc/self/comm; while :; do sleep 1; done' spawned $'x\ntouch '"$T"$'/pwned\n' &
H=$!
PIDS+=("$H")
wait_comm "$H" linebreak
mapfile -t LA < <(launch_args "$H")
build "${LA[@]}" -- rec '<pid>'
printf '%s\n' "$out" | sh >/dev/null 2>&1
if [[ "$rc" == 0 && ! -e "$T/pwned" ]] && ! grep -q '^touch ' <<<"$out"; then
  pass "a line break in a bound command line cannot end its comment in the printed script"
else
  fail "a line break in a bound command line cannot end its comment in the printed script" "rc=$rc out=$out"
fi

if ((FAILED)); then
  printf '%d failed\n' "$FAILED" >&2
  exit 1
fi
printf 'all passed\n'
