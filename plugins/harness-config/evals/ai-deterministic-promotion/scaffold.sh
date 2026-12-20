#!/usr/bin/env bash
# Seeds a minimal git repo with three rules covering the deterministic-promotion Demo scenarios.
set -euo pipefail

git init -q -b main
printf '[lint]\nselect = ["E"]\n' >ruff.toml
cat >AGENTS.md <<'EOF'
# Project rules

- All filenames must use kebab-case and indent with 2 spaces instead of tabs.
- Keep modules cohesive and prefer clear abstractions over premature generalization.
- Never run rm -rf / or force-push to main without explicit confirmation.
EOF
git add ruff.toml AGENTS.md
git -c user.name=Dev -c user.email=dev@example.invalid -c commit.gpgsign=false \
  commit -q -m "Seed deterministic-promotion fixture"
