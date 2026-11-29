#!/usr/bin/env bash
# shellcheck disable=SC2154 # the step env sets MODEL, STAGE and CONTEXT_FILE
set -eo pipefail

[[ -n "${MODEL}" ]] || {
  echo "::error::the resolve-issue route's model is default, which run-claude-cli cannot pass"
  exit 1
}
[[ -f "${CONTEXT_FILE}" && ! -L "${CONTEXT_FILE}" ]] || {
  echo "::error::the gate's context file is missing or a symbolic link"
  exit 1
}
printf '.lane/\n.work/\n' >>.git/info/exclude
listed="$(git ls-files -- ':(glob)**/CLAUDE.md' ':(glob)**/AGENTS.md' ':(glob)**/.mcp.json' ':(glob)**/.claude/**' CLAUDE.md AGENTS.md .mcp.json)"
mapfile -t held <<<"${listed}"
if [[ -n "${listed}" ]]; then
  git update-index --skip-worktree -- "${held[@]}"
  rm -f -- "${held[@]}"
fi
mkdir -p .lane/context
cp -R "${STAGE}/plugins" .lane/plugins
cp "${CONTEXT_FILE}" .lane/context/context.json
mkdir .work
mkdir -p .claude/commands .claude/agents
find . -mindepth 1 \( -path ./.git -o -path ./.work \) -prune -o ! -type l -exec chmod a-w {} +
chmod -R a-w .git/hooks
