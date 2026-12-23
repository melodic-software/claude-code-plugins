#!/usr/bin/env bash
# Seeds the report script, its behavior-pin test, a non-Conventional-Commits subject_pattern and the CLAUDE.md naming it on main, then switches to a feature branch.
set -euo pipefail

seed="$(dirname "${BASH_SOURCE[0]}")/../fixtures/td-seed.sh"
bash "$seed" td-build-report.sh=scripts/build-report.sh td-build-report.test.sh=tests/build-report.test.sh td-CLAUDE-subject-pattern.md=CLAUDE.md td-source-control.yaml=docs/conventions/source-control.yaml
git checkout -q -b feature/report-tooling
