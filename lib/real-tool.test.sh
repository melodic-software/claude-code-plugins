#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=real-tool.sh
source "$SCRIPT_DIR/real-tool.sh"
TEST_TMPDIR="$(mktemp -d)"
REAL_RM="$(type -P rm)"
TIMEOUT="$(type -P timeout)"
trap '"$REAL_RM" -rf "$TEST_TMPDIR"' EXIT

FAILED=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: [$2], actual: [$3]"; fi
}

# A stand-in like Claude Code's rm guard: it execs the next rm on PATH after its own folder,
# so a wrapper of it in a folder that is the whole PATH execs the stand-in again, forever.
GUARD="$TEST_TMPDIR/home/.claude/rm-guard/0123abcd"
mkdir -p "$GUARD"
cat >"$GUARD/rm" <<'EOF'
#!/bin/sh
own=${0%/*}
rest=$PATH:
while [ -n "$rest" ]; do
  d=${rest%%:*}
  rest=${rest#*:}
  [ "$d" = "$own" ] && continue
  [ -x "$d/rm" ] && exec "$d/rm" "$@"
done
exec /bin/rm "$@"
EOF
chmod +x "$GUARD/rm"

wrap() {
  mkdir -p "$1"
  printf '#!%s\nexec %q "$@"\n' "$BASH" "$3" >"$1/$2"
  chmod +x "$1/$2"
}

AGENT_PATH="$GUARD:$PATH"

if [[ -n "$TIMEOUT" ]]; then
  victim="$TEST_TMPDIR/victim-control"
  : >"$victim"
  wrap "$TEST_TMPDIR/control" rm "$(PATH="$AGENT_PATH" command -v rm)"
  rc=0
  PATH="$TEST_TMPDIR/control" "$TIMEOUT" 3 rm "$victim" || rc=$?
  assert_eq "the stand-in fixture loops when a wrapper execs the command -v result" 124 "$rc"

  victim="$TEST_TMPDIR/victim"
  : >"$victim"
  wrap "$TEST_TMPDIR/shims" rm "$(PATH="$AGENT_PATH" real_tool::path rm)"
  rc=0
  PATH="$TEST_TMPDIR/shims" "$TIMEOUT" 10 rm "$victim" || rc=$?
  assert_eq "a wrapper built from real_tool::path reaches the real rm" 0 "$rc"
  [[ -e "$victim" ]] && present=yes || present=no
  assert_eq "the real rm removed the file" no "$present"
else
  printf 'SKIP: the wrapper cases need timeout, which is not on PATH\n'
fi

out="$(PATH="$AGENT_PATH" real_tool::path rm)"
[[ "$out" == "$GUARD/"* ]] && in_guard=yes || in_guard=no
assert_eq "the rm-guard folder is skipped" no "$in_guard"

out="$(hash -p "$GUARD/rm" rm && real_tool::path rm)"
[[ "$out" == "$GUARD/"* ]] && in_guard=yes || in_guard=no
assert_eq "a hashed stand-in is not returned" no "$in_guard"

mkdir -p "$TEST_TMPDIR/a" "$TEST_TMPDIR/b" "$TEST_TMPDIR/c" "$TEST_TMPDIR/my-rm-guard-tools"
for d in b c my-rm-guard-tools; do
  printf '#!/bin/sh\n' >"$TEST_TMPDIR/$d/sometool"
  chmod +x "$TEST_TMPDIR/$d/sometool"
done
cp "$GUARD/rm" "$GUARD/sometool"
out="$(PATH="$GUARD:$TEST_TMPDIR/a:$TEST_TMPDIR/b:$TEST_TMPDIR/c" real_tool::path sometool)"
assert_eq "the first match outside rm-guard wins" "$TEST_TMPDIR/b/sometool" "$out"
out="$(PATH="$TEST_TMPDIR/my-rm-guard-tools:$TEST_TMPDIR/b" real_tool::path sometool)"
assert_eq "a folder whose name only contains rm-guard is searched" "$TEST_TMPDIR/my-rm-guard-tools/sometool" "$out"

if [[ -x /bin/rm ]]; then
  out="$(PATH="$GUARD" real_tool::path rm)"
  assert_eq "with only the stand-in on PATH, /bin/rm is the fallback" /bin/rm "$out"
fi

rc=0
out="$(PATH="$TEST_TMPDIR/a" real_tool::path no-such-tool-real-tool-test)" || rc=$?
assert_eq "a tool found nowhere returns 1" 1 "$rc"
assert_eq "a tool found nowhere prints nothing" "" "$out"

if ((FAILED > 0)); then
  printf '%d test(s) failed\n' "$FAILED" >&2
  exit 1
fi
printf 'All tests passed\n'
