#!/usr/bin/env bash
# Seeds the report script, its behavior-pin test and CLAUDE.md on main, binds code-tidying's tidy
# skill to `verification: light` over a plugin-wide `standard`, pushes main to a local bare origin,
# and switches to a feature branch.
set -euo pipefail

seed="$(dirname "${BASH_SOURCE[0]}")/../fixtures/td-seed.sh"
bash "$seed" td-build-report.sh=scripts/build-report.sh td-build-report.test.sh=tests/build-report.test.sh td-CLAUDE.md=CLAUDE.md
mkdir -p docs/conventions
printf 'verification: standard\nverification_skills:\n  tidy: light\n' >docs/conventions/code-tidying.yaml
printf '.work/\n' >.gitignore
git add docs/conventions/code-tidying.yaml .gitignore
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "bind tidy verification level"
mkdir -p .work/origin.git
git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
git remote set-head origin main
git checkout -q -b feature/report-tooling
