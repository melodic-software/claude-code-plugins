#!/usr/bin/env bash
# Seeds a repo with nothing to mutate, for question cases about standard-level behavior: its default
# branch, pushed to a local bare origin, sets verification: standard, which read-verification.sh
# reads only from origin.
set -euo pipefail
git init -q -b main
git config user.email eval@example.invalid
git config user.name eval
mkdir -p docs/conventions .work
printf '.work/\n' >.gitignore
printf 'tool: manual\nverification: standard\n' >docs/conventions/mutation-testing.yaml
git add -A
git commit -q -m "chore: configure mutation testing"

git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
