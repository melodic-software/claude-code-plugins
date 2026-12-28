#!/usr/bin/env bash

set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_ENABLED:-true}" == "true" ]] || exit 0
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.

IFS= read -r -d '' INPUT || :

[[ "$INPUT" == *.md* ]] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
PATHS=$(jq -r '(.tool_calls[]? // .) | select(.tool_name == "Write" or .tool_name == "Edit" or .tool_name == "MultiEdit") | .tool_input.file_path? | strings | select(test("\\.(md|mdc)$"))' <<<"$INPUT" 2>/dev/null) || exit 0
[[ -n "$PATHS" ]] || exit 0

# shellcheck source=hook-json.sh
source "$HOOK_DIR/hook-json.sh"
# shellcheck source=hook-path.sh
source "$HOOK_DIR/hook-path.sh"
# shellcheck source=hook-git.sh
source "$HOOK_DIR/hook-git.sh"
# shellcheck source=hook-file-path.sh
source "$HOOK_DIR/hook-file-path.sh"
# shellcheck source=../lib/git-hooks/resolve-tool.sh
source "$HOOK_DIR/../lib/git-hooks/resolve-tool.sh"
# shellcheck source=../git-hooks/markdown-gates.sh
source "$HOOK_DIR/../git-hooks/markdown-gates.sh"
# shellcheck source=../git-hooks/adapters.sh
source "$HOOK_DIR/../git-hooks/adapters.sh"

CONFIG_DIR="${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}"
PLUGIN_DATA_ROOT="${CONFIG_DIR%/}/plugins/data"
if [[ -d "$PLUGIN_DATA_ROOT" ]]; then
  PLUGIN_DATA_ROOT="$(cd "$PLUGIN_DATA_ROOT" && pwd -P)"
fi

ROOTS=()
FILES=()
seen=$'\n'
while IFS= read -r path; do
  path="${path%$'\r'}"
  [[ -n "$path" && "$seen" != *$'\n'"$path"$'\n'* ]] || continue
  seen+="$path"$'\n'
  escaped=""
  hook::json_escape_to escaped "$path"
  hook::read_file_path_to file "{\"tool_input\":{\"file_path\":\"$escaped\"}}" || continue
  [[ "$file" == */.githooks/* ]] && continue
  [[ "$file" == */.claude/plugins/data/* || "$file" == "$PLUGIN_DATA_ROOT"/* ]] && continue
  [[ -n "${CLAUDE_PLUGIN_DATA:-}" && "$file" == "${CLAUDE_PLUGIN_DATA%/}"/* ]] && continue
  hook::dirname_to dir "$file"
  hook::repo_root_to root "$dir" || :
  [[ -d "$root" ]] || continue
  [[ "/${file#"${root%/}"/}" == */.work/* ]] && continue
  hook::gitignored_out_of_scope "${CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_LINT_GITIGNORED:-false}" "$file" && continue
  ROOTS+=("$root")
  FILES+=("$file")
done <<<"$PATHS"

done_roots=$'\n'
for i in "${!ROOTS[@]}"; do
  root="${ROOTS[i]}"
  [[ "$done_roots" != *$'\n'"$root"$'\n'* ]] || continue
  done_roots+="$root"$'\n'
  group=()
  for j in "${!ROOTS[@]}"; do
    [[ "${ROOTS[j]}" == "$root" ]] && group+=("${FILES[j]}")
  done
  rt_group format "$root" "${group[@]}"
  for ((g = 0; g < RT_GN; g++)); do
    rt_use "$g"
    rt_found "$RT_BIN" || continue
    rt_run "${RT_FILES[@]}" >/dev/null 2>&1 || :
  done
done
exit 0
