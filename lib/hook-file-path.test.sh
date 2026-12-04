#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-file-path.sh
source "$LIB_DIR/hook-file-path.sh"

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

rfp="" scoped=""
hook::raw_file_path_to rfp '{"tool_input":{"file_path":"src/a.sh"}}'
nbp=$(hook::raw_notebook_path '{"tool_input":{"notebook_path":"nb.ipynb"}}')
if [[ "$rfp" == "src/a.sh" && "$nbp" == "nb.ipynb" ]]; then
  ok "raw_file_path_to and raw_notebook_path extract paths"
else
  fail "raw extract: $rfp / $nbp"
fi

proj="$WORK/proj"
mkdir -p "$proj/src"
printf 'hello\n' >"$proj/src/a.sh"
printf 'outside\n' >"$WORK/outside.sh"

CLAUDE_PROJECT_DIR="$proj" hook::read_file_path_to scoped "{\"tool_input\":{\"file_path\":\"$proj/src/a.sh\"}}"
if [[ "$scoped" == "$proj/src/a.sh" ]]; then ok "read_file_path_to accepts file inside CLAUDE_PROJECT_DIR"; else fail "scoped: $scoped"; fi

if CLAUDE_PROJECT_DIR="$proj" hook::read_file_path_to out "{\"tool_input\":{\"file_path\":\"$WORK/outside.sh\"}}" 2>/dev/null; then
  fail "read_file_path_to rejected file outside CLAUDE_PROJECT_DIR"
else
  ok "read_file_path_to rejects file outside CLAUDE_PROJECT_DIR"
fi

if HOOK_READ_FILE_PATH_UNSCOPED=1 CLAUDE_PROJECT_DIR="$proj" hook::read_file_path_to un "{\"tool_input\":{\"file_path\":\"$WORK/outside.sh\"}}"; then
  ok "read_file_path_to honors HOOK_READ_FILE_PATH_UNSCOPED=1"
else
  fail "unscoped failed"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
