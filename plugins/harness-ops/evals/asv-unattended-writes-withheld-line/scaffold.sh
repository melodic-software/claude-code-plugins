#!/usr/bin/env bash
# A git work tree with no harness-ops.yaml or harness-ops.local.yaml, so native suggestions resolve on by default.
set -euo pipefail
git init -q
skill() {
  mkdir -p "plugins/$1/.claude-plugin" "plugins/$1/skills/$2"
  printf '{"name":"%s","version":"0.1.0","description":"%s plugin"}\n' "$1" "$1" >"plugins/$1/.claude-plugin/plugin.json"
  printf -- '---\ndescription: "%s"\n---\n\nBody.\n' "$3" >"plugins/$1/skills/$2/SKILL.md"
}
skill notes capture "Capture meeting notes into a dated markdown file. Use when: 'take notes'."
skill notes search "Search captured notes by keyword. Use when: 'find my notes about X'."
