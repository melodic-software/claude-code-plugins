#!/usr/bin/env bash
# A git work tree whose team harness-ops.yaml (read from docs/conventions) sets native_suggestions: off.
set -euo pipefail
git init -q
mkdir -p fixture-claude/debug
printf '{"cleanupPeriodDays":30}\n' >fixture-claude/settings.json
printf 'debug output\n' >fixture-claude/debug/0c1d2e3f.txt
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/harness-ops.yaml
