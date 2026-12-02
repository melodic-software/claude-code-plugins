#!/usr/bin/env bash
# A git work tree with no harness-ops.yaml or harness-ops.local.yaml, so native suggestions resolve on by default.
set -euo pipefail
git init -q
mkdir -p fixture-claude/debug
printf '{"cleanupPeriodDays":30}\n' >fixture-claude/settings.json
printf 'debug output\n' >fixture-claude/debug/0c1d2e3f.txt
