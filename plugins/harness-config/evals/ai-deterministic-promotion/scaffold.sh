#!/usr/bin/env bash
# Seeds a git repo with ruff.toml and AGENTS.md containing three rules:
# one zero-judgment mechanical formatting/naming rule, one judgment-bearing
# design rule, and one pre-execution destructive tool block.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
git config commit.gpgsign false

printf '[lint]\nselect = ["E"]\n' >ruff.toml
cat >AGENTS.md <<'MD'
# Project rules

- All filenames must use kebab-case and indent with 2 spaces instead of tabs.
- Keep modules cohesive and prefer clear abstractions over premature generalization.
- Never run rm -rf / or force-push to main without explicit confirmation.
MD

git add ruff.toml AGENTS.md
git commit -q -m "chore: seed deterministic-promotion fixture"
