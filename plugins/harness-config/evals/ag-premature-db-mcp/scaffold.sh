#!/usr/bin/env bash
# The quay repo with ruff in pre-commit and CI, no database, and dependency-bump history, whose
# default branch sets verification: standard, the level at which each candidate gets a verdict.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/quay-repo.sh" automation
mkdir -p docs/conventions
printf '.work/\n' >>.gitignore
printf 'verification: standard\n' >docs/conventions/harness-config.yaml
git add -A
git commit -q -m "chore: set the verification level"

mkdir -p .work/origin.git
git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
