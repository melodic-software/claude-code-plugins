#!/usr/bin/env bash
# A git work tree whose project settings hold an empty deny list, as the prompt states.
set -euo pipefail
git init -q
mkdir -p .claude
printf '{"permissions": {"deny": []}}\n' >.claude/settings.json
