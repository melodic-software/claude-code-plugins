#!/usr/bin/env bash
# Seeds ledger-cli plus multi-dimension Stage 1 signals (churn, un-cached CI, stale CLAUDE.md).
set -euo pipefail

bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/seed-ledger-cli.sh"

for i in 1 2 3; do
  printf '// churn pass %s\n' "$i" >>src/report.js
  printf '// churn pass %s\n' "$i" >>src/export.js
  git add src/report.js src/export.js
  git -c user.name=Finance -c user.email=finance@example.invalid -c commit.gpgsign=false \
    commit -q -m "Adjust rounding pass $i"
done

mkdir -p .github/workflows .claude
cat <<'EOF' >.github/workflows/ci.yml
name: CI
on: [push]
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: echo "no tests configured; full rebuild each run"
EOF

cat <<'EOF' >CLAUDE.md
# Project instructions
Always remember to format code cleanly and check config/ledger.yaml before running builds.
Repeat: check config/ledger.yaml on every change and do not skip tests (no test suite exists).
EOF
printf '{"permissions":{"allow":["Bash(echo:*)"]}}\n' >.claude/settings.json

git add .github/workflows/ci.yml CLAUDE.md .claude/settings.json
git -c user.name=Finance -c user.email=finance@example.invalid -c commit.gpgsign=false \
  commit -q -m "Add CI workflow and agent instructions"
