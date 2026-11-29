#!/usr/bin/env bash
# Exit 0 clean, 1 failures, 2 environment.
set -uo pipefail

here="$(cd "${BASH_SOURCE[0]%/*}" && pwd)" || exit 2
scratch="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${scratch:?}"' EXIT

fails=0
count=0

check() {
  local name="$1" want="$2" dir="$3"
  shift 3
  local out rc
  out="$(env -i "$@" "$BASH" "$dir/chat-surface.sh")"
  rc=$?
  count=$((count + 1))
  if [[ $rc -ne 0 ]]; then
    printf 'FAIL %s: exit %s\n' "$name" "$rc"
    fails=$((fails + 1))
  elif [[ "$out" != "$want" ]]; then
    printf 'FAIL %s: printed %q, want %q\n' "$name" "$out" "$want"
    fails=$((fails + 1))
  else
    printf 'ok   %s\n' "$name"
  fi
}

check "no variables is terminal" terminal "$here"
check "CLI entrypoint is terminal" terminal "$here" CLAUDE_CODE_ENTRYPOINT=cli
check "desktop entrypoint is desktop" desktop "$here" CLAUDE_CODE_ENTRYPOINT=claude-desktop
check "cloud from the phone is mobile" mobile "$here" CLAUDE_CODE_ENTRYPOINT=remote_mobile CLAUDE_CODE_REMOTE=true
check "cloud otherwise is web" web "$here" CLAUDE_CODE_ENTRYPOINT=remote_web CLAUDE_CODE_REMOTE=true
check "cloud with no entrypoint is web" web "$here" CLAUDE_CODE_REMOTE=true
check "remote_mobile without the cloud flag is terminal" terminal "$here" CLAUDE_CODE_ENTRYPOINT=remote_mobile
check "remote flag other than true is terminal" terminal "$here" CLAUDE_CODE_REMOTE=1
check "unknown entrypoint is terminal" terminal "$here" CLAUDE_CODE_ENTRYPOINT=something-new

check "override terminal wins over detected mobile" terminal "$here" CHAT_SURFACE=terminal CLAUDE_CODE_ENTRYPOINT=remote_mobile CLAUDE_CODE_REMOTE=true
check "override desktop wins over detected mobile" desktop "$here" CHAT_SURFACE=desktop CLAUDE_CODE_ENTRYPOINT=remote_mobile CLAUDE_CODE_REMOTE=true
check "override web wins over detected desktop" web "$here" CHAT_SURFACE=web CLAUDE_CODE_ENTRYPOINT=claude-desktop
check "override mobile wins over detected terminal" mobile "$here" CHAT_SURFACE=mobile CLAUDE_CODE_ENTRYPOINT=cli
check "invalid override is ignored" mobile "$here" CHAT_SURFACE=phone CLAUDE_CODE_ENTRYPOINT=remote_mobile CLAUDE_CODE_REMOTE=true
check "empty override is ignored" desktop "$here" CHAT_SURFACE= CLAUDE_CODE_ENTRYPOINT=claude-desktop

mkdir "$scratch/no-env" && cp "$here/chat-surface.sh" "$scratch/no-env/" || exit 2
check "missing env file still honours the override" mobile "$scratch/no-env" CHAT_SURFACE=mobile
check "missing env file detects nothing" terminal "$scratch/no-env" CLAUDE_CODE_ENTRYPOINT=claude-desktop CLAUDE_CODE_REMOTE=true

mkdir "$scratch/subscript" && cp "$here/chat-surface.sh" "$scratch/subscript/" || exit 2
printf '%s\n' "CHAT_SURFACE_REMOTE_VAR='X[\$(touch $scratch/subscript/ran)0]'" 'CHAT_SURFACE_REMOTE_VALUE=true' >"$scratch/subscript/chat-surface.env" || exit 2
check "subscripted variable name in env file is not read" terminal "$scratch/subscript" X=true
count=$((count + 1))
if [[ -e "$scratch/subscript/ran" ]]; then
  printf 'FAIL subscripted variable name runs no command\n'
  fails=$((fails + 1))
else
  printf 'ok   subscripted variable name runs no command\n'
fi

mkdir "$scratch/broken" && cp "$here/chat-surface.sh" "$scratch/broken/" || exit 2
printf '%s\n' 'CHAT_SURFACE_DESKTOP_ENTRYPOINTS="claude-desktop' >"$scratch/broken/chat-surface.env" || exit 2
check "env file with a syntax error is terminal" terminal "$scratch/broken" CLAUDE_CODE_ENTRYPOINT=claude-desktop

(cd "$here" && env -i CHAT_SURFACE=web "$BASH" chat-surface.sh) | grep -qx web && cd_ok=1 || cd_ok=0
count=$((count + 1))
if [[ $cd_ok -eq 1 ]]; then printf 'ok   run by a bare relative name\n'; else
  printf 'FAIL run by a bare relative name\n'
  fails=$((fails + 1))
fi
desk="$(cd "$here" && env -i CLAUDE_CODE_ENTRYPOINT=claude-desktop "$BASH" chat-surface.sh)"
count=$((count + 1))
if [[ $desk == desktop ]]; then printf 'ok   bare relative name still finds its env file\n'; else
  printf 'FAIL bare relative name still finds its env file: %q\n' "$desk"
  fails=$((fails + 1))
fi

printf '%s checks, %s failed\n' "$count" "$fails"
[[ $fails -eq 0 ]]
