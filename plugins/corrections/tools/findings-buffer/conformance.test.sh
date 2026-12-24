#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="$SCRIPT_DIR/conformance.sh"
LOCAL="$SCRIPT_DIR/adapters/local-file"

# shellcheck source=../../lib/test-helpers.sh
source "$SCRIPT_DIR/../../lib/test-helpers.sh"
# shellcheck source=../../lib/real-tool.sh
source "$SCRIPT_DIR/../../lib/real-tool.sh"
expect_exit() {
  if [[ "$2" -eq "$1" ]]; then
    pass "$3"
  else
    fail "$3" "wanted exit $1, got $2"
  fi
}
shim_bin() {
  mkdir -p "$1"
  cp -P "$2"/* "$1"/
  rm -f "$1/$3"
  { printf '#!%s\n' "$(command -v bash)" && cat; } >"$1/$3"
  chmod +x "$1/$3"
}
term_waiter() {
  local waiter
  (cd "$REPO" && PATH="$1" exec bash "$LOCAL/append.sh" <<<"$2") 2>/dev/null &
  waiter=$!
  sleep 0.5
  kill -TERM "$waiter" 2>/dev/null
  wait "$waiter" 2>/dev/null
}
wait_all() {
  local pid
  bad=0
  for pid in "$@"; do wait "$pid" || bad=$((bad + 1)); done
}
not_once() {
  local ids="$1" id cnt
  shift
  for id in "$@"; do
    cnt="$(grep -cx "$id" <<<"$ids")"
    [[ "$cnt" == 1 ]] || printf ' %s(x%s)' "$id" "$cnt"
  done
}

if ! command -v git >/dev/null 2>&1; then
  echo "1..0 # SKIP git not available"
  exit 0
fi

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export TMPDIR="$TEST_TMPDIR"

OUT="$(bash "$CONF" "$LOCAL" 2>&1)"
RC=$?
DETAIL="exit $RC: $OUT" check "conformance.sh passes the local-file adapter" test "$RC" -eq 0

bash "$CONF" >/dev/null 2>&1
expect_exit 2 $? "no adapter-dir exits 2"

bash "$CONF" "$TEST_TMPDIR/nope" >/dev/null 2>&1
expect_exit 2 $? "a missing adapter-dir exits 2"

make_broken() {
  local d="$TEST_TMPDIR/$1"
  mkdir -p "$d"
  cp "$LOCAL/append.sh" "$LOCAL/read.sh" "$LOCAL/capabilities.json" "$d/"
  printf '%s\n' "$d"
}

D="$(make_broken drops)"
cat >"$D/append.sh" <<'EOF'
#!/usr/bin/env bash
COMMON="$(git rev-parse --path-format=absolute --git-common-dir)" || exit 3
mkdir -p "$COMMON/findings-buffer"
head -n 1 >>"$COMMON/findings-buffer/findings.jsonl"
EOF
bash "$CONF" "$D" >/dev/null 2>&1
expect_exit 1 $? "an adapter that loses a row fails"

D="$(make_broken badcaps)"
printf '{"schema_version":"2.0","adapter":"x"}\n' >"$D/capabilities.json"
bash "$CONF" "$D" >/dev/null 2>&1
expect_exit 1 $? "an unsupported schema_version fails"

D="$(make_broken badjson)"
printf '{"schema_version":"1.0","adapter":"x",\n' >"$D/capabilities.json"
bash "$CONF" "$D" >/dev/null 2>&1
expect_exit 1 $? "an unparsable capabilities.json fails"

D="$(make_broken lax)"
cat >"$D/read.sh" <<'EOF'
#!/usr/bin/env bash
COMMON="$(git rev-parse --path-format=absolute --git-common-dir)" || exit 3
cat "$COMMON/findings-buffer/findings.jsonl" 2>/dev/null
exit 0
EOF
bash "$CONF" "$D" >/dev/null 2>&1
expect_exit 1 $? "an adapter that accepts a bad argument fails"

REPO="$TEST_TMPDIR/repo"
git init -q -b main "$REPO" >/dev/null 2>&1
printf '{"obs_id":"x","ts":"2026-10-21T00:00:00Z"}\n' | (cd "$REPO" && bash "$LOCAL/append.sh")
check "local-file creates .git/findings-buffer/findings.jsonl on first append" test -s "$REPO/.git/findings-buffer/findings.jsonl"

printf '{"obs_id":"y","ts":"2026-10-21T00:00:01Z"}\nnot json\n' | (cd "$REPO" && bash "$LOCAL/append.sh" >/dev/null 2>&1)
expect_exit 2 $? "append.sh with a malformed row exits 2"
check "a malformed row stores nothing from that call" test "$(wc -l <"$REPO/.git/findings-buffer/findings.jsonl")" -eq 1

for bad in '{oops}' '{}' '{"obs_id":"z"}' '{"obs_id":"z","ts":"2026-10-21T00:00:02Z"}{"x":1}'; do
  printf '%s\n' "$bad" | (cd "$REPO" && bash "$LOCAL/append.sh" >/dev/null 2>&1)
  expect_exit 2 $? "append.sh rejects $bad"
done
check "rejected rows store nothing" test "$(wc -l <"$REPO/.git/findings-buffer/findings.jsonl")" -eq 1

printf '{"obs_id":"n","ctx":{"ts":"2026-01-01T00:00:00Z"},"ts":"2026-10-21T10:00:00Z"}\n' |
  (cd "$REPO" && bash "$LOCAL/append.sh")
check "read.sh --since compares the top-level ts" \
  grep -q '"obs_id":"n"' <<<"$(cd "$REPO" && bash "$LOCAL/read.sh" --since 2026-10-21T00:00:00Z)"

NOFLOCK="$TEST_TMPDIR/noflock-bin"
mkdir -p "$NOFLOCK"
for t in bash git jq mkdir rmdir rm mv cat sleep mktemp sync find wc grep; do
  p="$(real_tool::path "$t")" && ln -sf "$p" "$NOFLOCK/$t"
done
nf_append() { (cd "$REPO" && PATH="$NOFLOCK" bash "$LOCAL/append.sh"); }
printf '{"obs_id":"nf1","ts":"2026-10-21T00:00:03Z"}\n' | nf_append
expect_exit 0 $? "append.sh without flock exits 0"
check "the mkdir lock is released after an append" test ! -e "$REPO/.git/findings-buffer/.lockdir"

mkdir "$REPO/.git/findings-buffer/.lockdir"
printf '%s\n' "$$" >"$REPO/.git/findings-buffer/.lockdir/pid"
term_waiter "$NOFLOCK" '{"obs_id":"nf-wait","ts":"2026-10-21T00:00:05Z"}'
check "a TERMed waiter leaves another holder's lock in place" test "$(cat "$REPO/.git/findings-buffer/.lockdir/pid" 2>/dev/null)" = "$$"
rm -rf "$REPO/.git/findings-buffer/.lockdir"

SLOW="$TEST_TMPDIR/slow-bin"
shim_bin "$SLOW" "$NOFLOCK" sync <<<"exec $(command -v sleep) 2"
(cd "$REPO" && PATH="$SLOW" exec bash "$LOCAL/append.sh" <<<'{"obs_id":"nf-term","ts":"2026-10-21T00:00:06Z"}') 2>/dev/null &
holder=$!
for _ in $(seq 1 50); do
  [[ -f "$REPO/.git/findings-buffer/.lockdir/pid" ]] && break
  sleep 0.1
done
kill -TERM "$holder" 2>/dev/null
wait "$holder" 2>/dev/null
check "the mkdir lock is released when its holder gets TERM" test ! -e "$REPO/.git/findings-buffer/.lockdir"
rm -rf "$REPO/.git/findings-buffer/.lockdir"

sleep 0 &
dead=$!
wait "$dead"
mkdir "$REPO/.git/findings-buffer/.lockdir"
printf '%s\n' "$dead" >"$REPO/.git/findings-buffer/.lockdir/pid"
before="$(wc -l <"$REPO/.git/findings-buffer/findings.jsonl")"
start=$SECONDS
ERR="$(printf '{"obs_id":"nf2","ts":"2026-10-21T00:00:04Z"}\n' | nf_append 2>&1 >/dev/null)"
RC=$?
if [[ $RC -eq 1 && $((SECONDS - start)) -lt 5 && "$ERR" == *".lockdir is stale"*"remove it"* &&
  "$(wc -l <"$REPO/.git/findings-buffer/findings.jsonl")" -eq "$before" ]]; then
  pass "a dead holder's lock fails fast, names the lock and stores nothing"
else
  fail "a dead holder's lock fails fast, names the lock and stores nothing" "exit $RC after $((SECONDS - start))s: $ERR"
fi
rm -rf "$REPO/.git/findings-buffer/.lockdir"

RACY="$TEST_TMPDIR/racy-bin"
shim_bin "$RACY" "$NOFLOCK" mkdir <<EOF
$(command -v mkdir) "\$@" 2>/dev/null
exit 0
EOF
mkdir "$REPO/.git/findings-buffer/.lockdir"
printf '%s\n' "$$" >"$REPO/.git/findings-buffer/.lockdir/pid"
before="$(wc -l <"$REPO/.git/findings-buffer/findings.jsonl")"
term_waiter "$RACY" '{"obs_id":"nf-racy","ts":"2026-10-21T00:00:07Z"}'
check "a mkdir that reports success on a held lock (uutils 0.10) does not take it" \
  test "$(cat "$REPO/.git/findings-buffer/.lockdir/pid" 2>/dev/null)" = "$$" -a "$(wc -l <"$REPO/.git/findings-buffer/findings.jsonl")" -eq "$before"
rm -rf "$REPO/.git/findings-buffer/.lockdir"

if perl -MConfig -MFcntl=:flock -e 'exit !$Config{d_flock}' >/dev/null 2>&1; then
  PERLBIN="$TEST_TMPDIR/perl-bin"
  mkdir -p "$PERLBIN"
  cp -P "$NOFLOCK"/* "$PERLBIN"/
  ln -sf "$(command -v perl)" "$PERLBIN/perl"
  PREPO="$TEST_TMPDIR/perl-repo"
  git init -q -b main "$PREPO" >/dev/null 2>&1
  pl_append() { (cd "$PREPO" && PATH="$PERLBIN" bash "$LOCAL/append.sh"); }
  printf '{"obs_id":"pl1","ts":"2026-10-21T00:00:07Z"}\n' | pl_append
  RC=$?
  DETAIL="exit $RC" check "append.sh without flock takes perl's flock on .lock" \
    test "$RC" -eq 0 -a -f "$PREPO/.git/findings-buffer/.lock"

  SLOWPERL="$TEST_TMPDIR/slow-perl-bin"
  INSIDE="$TEST_TMPDIR/inside"
  shim_bin "$SLOWPERL" "$PERLBIN" sync <<EOF
printf '%s %s\n' "\$PPID" "\$\$" >"$INSIDE"
exec $(command -v sleep) 10
EOF
  (cd "$PREPO" && PATH="$SLOWPERL" exec bash "$LOCAL/append.sh" <<<'{"obs_id":"pl-kill","ts":"2026-10-21T00:00:08Z"}') 2>/dev/null &
  holder=$!
  for _ in $(seq 1 50); do
    [[ -s "$INSIDE" ]] && break
    sleep 0.1
  done
  lock_shell="" stub=""
  [[ -s "$INSIDE" ]] && read -r lock_shell stub <"$INSIDE"
  kill -KILL "$holder" "${lock_shell:-$holder}" "${stub:-$holder}" 2>/dev/null
  wait "$holder" 2>/dev/null
  start=$SECONDS
  ERR="$(printf '{"obs_id":"pl2","ts":"2026-10-21T00:00:09Z"}\n' | pl_append 2>&1 >/dev/null)"
  RC=$?
  DETAIL="exit $RC after $((SECONDS - start))s: $ERR" check "without flock, an append after a SIGKILLed holder exits 0 and stores its row" \
    test "$RC" -eq 0 -a $((SECONDS - start)) -lt 5 -a "$(grep -c '"obs_id":"pl2"' "$PREPO/.git/findings-buffer/findings.jsonl")" -eq 1
  rm -rf "$PREPO/.git/findings-buffer/.lockdir"

  PARPERL="$TEST_TMPDIR/par-perl-bin"
  MARK="$TEST_TMPDIR/inside-lock"
  OVERLAP="$TEST_TMPDIR/overlap"
  shim_bin "$PARPERL" "$PERLBIN" sync <<EOF
$(command -v mkdir) "$MARK" 2>/dev/null || echo overlap >>"$OVERLAP"
$(command -v sleep) 0.2
$(command -v rmdir) "$MARK" 2>/dev/null
exit 0
EOF
  for i in {1..12}; do
    printf '{"obs_id":"p%d-a","ts":"2026-10-21T00:00:10Z"}\n{"obs_id":"p%d-b","ts":"2026-10-21T00:00:10Z"}\n' \
      "$i" "$i" >"$TEST_TMPDIR/par-$i.jsonl"
  done
  pids=()
  for i in {1..12}; do
    (cd "$PREPO" && PATH="$PARPERL" bash "$LOCAL/append.sh") <"$TEST_TMPDIR/par-$i.jsonl" 2>/dev/null &
    pids+=($!)
  done
  wait_all "${pids[@]}"
  ids="$(jq -rR 'fromjson | .obs_id' "$PREPO/.git/findings-buffer/findings.jsonl" 2>/dev/null)"
  RC=$?
  off="$(not_once "$ids" p{1..12}-{a,b})"
  DETAIL="$bad call(s) failed, jq exit $RC, off:$off, overlaps: $(wc -l 2>/dev/null <"$OVERLAP" || echo 0)" check "without flock, 12 parallel appends never share the lock, and every row is stored once, whole" \
    test "$bad" -eq 0 -a "$RC" -eq 0 -a -z "$off" -a ! -e "$OVERLAP"
else
  CASE_NUM=$((CASE_NUM + 1))
  printf 'ok %d - perl flock checks # SKIP no perl with native flock(2)\n' "$CASE_NUM"
fi

LREPO="$TEST_TMPDIR/links"
LBUF="$LREPO/.git/findings-buffer"
git init -q -b main "$LREPO" >/dev/null 2>&1
la() { (cd "$LREPO" && bash "$LOCAL/append.sh" >/dev/null 2>&1); }
printf '{"obs_id":"g","ts":"2026-10-21T00:00:00Z"}\n' | la
check "first append stores under .git/findings-buffer, so git sees no rows" \
  test -s "$LBUF/findings.jsonl" -a -z "$(git -C "$LREPO" status --porcelain --untracked-files=all --ignored)"
if command -v flock >/dev/null 2>&1; then
  printf 'keep\n' >"$LBUF/.lock"
  printf '{"obs_id":"g2","ts":"2026-10-21T00:00:00Z"}\n' | la
  check "the flock path does not truncate .lock" test "$(cat "$LBUF/.lock")" = "keep"
fi
LOCK_OUT="$TEST_TMPDIR/lock-target"
rm -f "$LBUF/.lock" "$LOCK_OUT"
ln -s "$LOCK_OUT" "$LBUF/.lock"
printf '{"obs_id":"g3","ts":"2026-10-21T00:00:00Z"}\n' | la
RC=$?
DETAIL="exit $RC" check "append.sh refuses a symlinked .lock and writes nothing through it" \
  test "$RC" -eq 2 -a ! -e "$LOCK_OUT"
rm -f "$LBUF/.lock"
OUTSIDE="$TEST_TMPDIR/outside.jsonl"
: >"$OUTSIDE"
mv "$LBUF/findings.jsonl" "$LBUF/real.jsonl"
ln -s "$OUTSIDE" "$LBUF/findings.jsonl"
printf '{"obs_id":"s1","ts":"2026-10-21T00:00:00Z"}\n' | la
RC=$?
DETAIL="exit $RC" check "append.sh refuses a symlinked findings.jsonl and stores nothing" \
  test "$RC" -eq 2 -a ! -s "$OUTSIDE"
(cd "$LREPO" && bash "$LOCAL/read.sh" >/dev/null 2>&1)
expect_exit 2 $? "read.sh refuses a symlinked findings.jsonl"
OUTDIR="$TEST_TMPDIR/outside-dir"
mkdir -p "$OUTDIR"
rm -rf "$LREPO/.git/findings-buffer"
ln -s "$OUTDIR" "$LBUF"
printf '{"obs_id":"s2","ts":"2026-10-21T00:00:00Z"}\n' | la
RC=$?
DETAIL="exit $RC" check "append.sh refuses a symlinked .git/findings-buffer and writes nothing there" \
  test "$RC" -eq 2 -a -z "$(ls -A "$OUTDIR")"
(cd "$LREPO" && bash "$LOCAL/read.sh" >/dev/null 2>&1)
expect_exit 2 $? "read.sh refuses a symlinked .git/findings-buffer"

MAIN="$TEST_TMPDIR/shared-main"
LINKED="$TEST_TMPDIR/shared-linked"
git init -q -b main "$MAIN" >/dev/null 2>&1
git -C "$MAIN" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false \
  commit -q --allow-empty -m fixture
git -C "$MAIN" worktree add -q -b linked "$LINKED" >/dev/null 2>&1
printf '{"obs_id":"from-linked","ts":"2026-10-21T00:00:00Z"}\n' | (cd "$LINKED" && bash "$LOCAL/append.sh")
check "a row appended in a linked worktree is read from the main worktree" \
  test -n "$(cd "$MAIN" && bash "$LOCAL/read.sh" | grep '"obs_id":"from-linked"')" -a \
  -n "$(grep '"obs_id":"from-linked"' "$MAIN/.git/findings-buffer/findings.jsonl")"
printf '{"obs_id":"from-main","ts":"2026-10-21T00:00:00Z"}\n' | (cd "$MAIN" && bash "$LOCAL/append.sh")
check "a row appended in the main worktree is read from a linked worktree" \
  grep -q '"obs_id":"from-main"' <<<"$(cd "$LINKED" && bash "$LOCAL/read.sh")"
pids=()
for i in $(seq 1 6); do
  for w in "$MAIN" "$LINKED"; do
    printf '{"obs_id":"w%d-%s","ts":"2026-10-21T00:00:00Z"}\n' "$i" "${w##*-}" | (cd "$w" && bash "$LOCAL/append.sh") &
    pids+=($!)
  done
done
wait_all "${pids[@]}"
ids="$(cd "$MAIN" && bash "$LOCAL/read.sh" | jq -r .obs_id)"
off="$(not_once "$ids" w{1..6}-{main,linked})"
DETAIL="$bad failed, off:$off" check "concurrent appends from two worktrees all exit 0 and store every row once" \
  test "$bad" -eq 0 -a -z "$off"

LEGACY="$LINKED/.work/buffer"
mkdir -p "$LEGACY"
printf '{"obs_id":"legacy-new","ts":"2026-10-22T00:00:00Z"}\n{"obs_id":"legacy-old","ts":"2020-01-01T00:00:00Z"}\n' \
  >"$LEGACY/findings.jsonl"
OUT="$(cd "$LINKED" && bash "$LOCAL/read.sh")"
DETAIL="out: $OUT" check "read.sh returns the legacy .work/buffer rows beside the shared rows" \
  test -n "$(grep '"obs_id":"legacy-new"' <<<"$OUT")" -a -n "$(grep '"obs_id":"legacy-old"' <<<"$OUT")" -a -n "$(grep '"obs_id":"from-main"' <<<"$OUT")"
OUT="$(cd "$LINKED" && bash "$LOCAL/read.sh" --since 2026-10-21T12:00:00Z)"
DETAIL="out: $OUT" check "read.sh --since filters the legacy rows too" \
  test -n "$(grep '"obs_id":"legacy-new"' <<<"$OUT")" -a -z "$(grep '"obs_id":"legacy-old"' <<<"$OUT")"
mv "$LEGACY/findings.jsonl" "$LEGACY/real.jsonl"
ln -s "$LEGACY/real.jsonl" "$LEGACY/findings.jsonl"
OUT="$(cd "$LINKED" && bash "$LOCAL/read.sh" 2>/dev/null)"
rc=$?
DETAIL="rc: $rc out: $OUT" check "read.sh skips a symlinked legacy findings.jsonl and still returns the shared rows" \
  test "$rc" -eq 0 -a -n "$(grep '"obs_id":"from-main"' <<<"$OUT")" -a -z "$(grep '"obs_id":"legacy-new"' <<<"$OUT")"
rm -rf "${LINKED:?}/.work"
mkdir -p "$TEST_TMPDIR/linked-work/buffer"
printf '{"obs_id":"via-linked-work","ts":"2026-10-22T00:00:00Z"}\n' >"$TEST_TMPDIR/linked-work/buffer/findings.jsonl"
ln -s "$TEST_TMPDIR/linked-work" "$LINKED/.work"
OUT="$(cd "$LINKED" && bash "$LOCAL/read.sh" 2>/dev/null)"
rc=$?
DETAIL="rc: $rc out: $OUT" check "read.sh with a symlinked .work still returns the shared rows" \
  test "$rc" -eq 0 -a -n "$(grep '"obs_id":"from-main"' <<<"$OUT")" -a -z "$(grep '"obs_id":"via-linked-work"' <<<"$OUT")"

NOREPO="$TEST_TMPDIR/norepo"
mkdir -p "$NOREPO"
(cd "$NOREPO" && GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" bash "$LOCAL/read.sh" >/dev/null 2>&1)
expect_exit 3 $? "read.sh outside a repository exits 3"

printf '1..%d\n' "$CASE_NUM"
[[ $FAILED -eq 0 ]]
