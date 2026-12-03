#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-lifecycle.sh
source "$LIB_DIR/hook-lifecycle.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
WORK="$(cd -P "$WORK" && pwd)"

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

R="$WORK/repo"
mkdir -p "$R/src"
git -c init.defaultBranch=main init -q "$R"
printf 'echo hi\n' >"$R/src/app.sh"
git -C "$R" -c user.name=t -c user.email=t@example.invalid add src/app.sh
git -C "$R" -c user.name=t -c user.email=t@example.invalid commit -qm init

out=$(
  CLAUDE_PROJECT_DIR="$R" bash -c '
    source "$1/hook-lifecycle.sh"
    hook::begin --relative demo PostToolUse "*.sh"
    hook::finish --context "checked $FILE_REL" ok
  ' _ "$LIB_DIR" <<<"{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$R/src/app.sh\"}}"
)
if [[ "$out" == '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"checked src/app.sh"}}' ]]; then
  ok "begin + finish processes payload and emits relative context"
else
  fail "begin + finish: $out"
fi

skip_out=$(
  CLAUDE_PROJECT_DIR="$R" bash -c '
    source "$1/hook-lifecycle.sh"
    hook::begin demo PostToolUse "*.py"
    echo "SHOULD_NOT_RUN"
  ' _ "$LIB_DIR" <<<"{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$R/src/app.sh\"}}"
)
if [[ -z "$skip_out" ]]; then
  ok "begin exits 0 cleanly when file does not match glob"
else
  fail "begin skip_out: $skip_out"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
