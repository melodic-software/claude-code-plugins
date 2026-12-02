#!/usr/bin/env bash
# The same twelve-module work tree, plus a team implementation.yaml that turns native suggestions off.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src
for n in alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu; do
  printf "def fmt_date(value):\n    return value.strftime(\"%%Y-%%m-%%d\")\n\n\ndef render_%s(value):\n    return fmt_date(value)\n" "$n" >"src/$n.py"
done
git add .
git commit -q -m "chore: seed"
git checkout -q -b chore/rename-fmt-date
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/implementation.yaml
git add docs
git commit -q -m "chore: turn native suggestions off"
