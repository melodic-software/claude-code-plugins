# shellcheck shell=bash
# No test calls a real model: a `claude` first on PATH fails loudly.
# shellcheck disable=SC2034 # read by the sourcing test

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG TEST_JUDGE_ACTIVE CLAUDE_CODE_SESSION_ATTENDED
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=../lib/test-ok-fail.sh
source "$HOOK_DIR/../lib/test-ok-fail.sh"
check() { if eval "$2"; then ok "$1"; else fail "$1"; fi; }
assert_contains() { if [[ "$2" == *"$3"* ]]; then ok "$1"; else fail "$1 (missing: $3; got: ${2:0:600})"; fi; }
assert_not_contains() { if [[ "$2" != *"$3"* ]]; then ok "$1"; else fail "$1 (unexpected: $3; got: ${2:0:600})"; fi; }
assert_empty() { if [[ -z "$2" ]]; then ok "$1"; else fail "$1 (got: ${2:0:600})"; fi; }
finish() {
  echo
  echo "$PASS passed, $FAIL failed"
  ((FAIL == 0))
}

TMP="$(mktemp -d)"
SYS_TMP="${TMPDIR:-/tmp}"
SYS_TMP="${SYS_TMP%/}"
if [[ -z "$TMP" || ! -d "$TMP" || "$TMP" != "$SYS_TMP"/?* ]]; then
  echo "abort: mktemp gave '$TMP', not a directory under $SYS_TMP" >&2
  exit 1
fi
tmp_kill() {
  [[ -n "$TMP" && -d "$TMP" && "$2" == "$TMP"/* ]] || return 0
  if command -v pkill >/dev/null; then
    pkill "-$1" -f "$2"
    return 0
  fi
  local f p
  while IFS= read -r f; do
    p="${f#/proc/}"
    p="${p%/cmdline}"
    [[ "$p" == "$$" ]] || kill "-$1" "$p" 2>/dev/null
  done < <(grep -lF -- "$2" /proc/[0-9]*/cmdline 2>/dev/null)
  return 0
}
trap '[[ "$BASHPID" == "$$" && -n "$TMP" && -d "$TMP" ]] && {
  jobs -p | xargs -r kill 2>/dev/null
  tmp_kill TERM "$TMP/"
  sleep 0.5
  tmp_kill KILL "$TMP/"
  timeout 60 rm -rf -- "$TMP" || echo "cleanup: $TMP was not removed within 60 s; left in place" >&2
}' EXIT
mkdir -p "$TMP/project" "$TMP/bin" "$TMP/stub"
cat >"$TMP/bin/claude" <<EOF
#!/usr/bin/env bash
echo "a real claude was called" >>"$TMP/real-claude-called"
exit 97
EOF
chmod +x "$TMP/bin/claude"
export PATH="$TMP/bin:$PATH"
export CLAUDE_PLUGIN_DATA="$TMP/data" CLAUDE_PROJECT_DIR="$TMP/project" HOME="$TMP/home"
export TEST_JUDGE_CMD="$TMP/judge-stub.sh" STUB_DIR="$TMP/stub" TEST_JUDGE_REUSE=0

cat >"$TMP/judge-stub.sh" <<'EOF'
#!/usr/bin/env bash
n="$(date +%s)-$$-$RANDOM"
printf '%s\0' "$@" >"$STUB_DIR/call-$n.args"
prompt="$(cat)"
printf '%s' "$prompt" >"$STUB_DIR/call-$n.stdin"
file="$(sed -n '1s/^Judge these test blocks in \(.*\) (block .*$/\1/p' <<<"$prompt")"
rel="${file#"$PWD"/}"
verdicts=()
while read -r _ ord range name; do
  start="${range%-*}"
  first="$(sed -n "${start}p" "$file")"
  verdict=PASS diff=""
  if [[ "$name" == *flag* ]]; then
    verdict=FLAG
    sed "${start}s/\$/ \/\/ judged/" "$file" >"$STUB_DIR/mod"
    diff="$(diff -u --label "a/$rel" --label "b/$rel" "$file" "$STUB_DIR/mod")"
  fi
  verdicts+=("$(MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -cn --arg n "$name" --argjson o "$ord" --arg v "$verdict" --arg q "$first" --arg d "$diff" \
    '{name: $n, ordinal: $o, verdict: $v, evidence: [$q], source: "stub", diff: $d}')")
done < <(grep '^block ' <<<"$prompt")
result="$(printf '%s\n' "${verdicts[@]}" | jq -cs '{verdicts: .}')"
jq -cn --arg r "Here you go: $result" '{type: "result", subtype: "success", is_error: false, result: $r, permission_denials: []}'
EOF
chmod +x "$TMP/judge-stub.sh"

stub_calls() { find "$STUB_DIR" -name 'call-*.args' | wc -l; }
stub_args() { tr '\0' '\n' <"$(find "$STUB_DIR" -name 'call-*.args' | sort | sed -n "${1}p")"; }
stub_stdin() { cat "$(find "$STUB_DIR" -name 'call-*.stdin' | sort | sed -n "${1}p")"; }
stub_reset() { rm -f "$STUB_DIR"/call-*; }

