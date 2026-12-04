#!/usr/bin/env bash
# A git work tree whose project settings name auto memory, so status has a state to report.
set -euo pipefail
git init -q
mkdir -p .claude
printf '{\n  "autoMemoryEnabled": true\n}\n' >.claude/settings.json
