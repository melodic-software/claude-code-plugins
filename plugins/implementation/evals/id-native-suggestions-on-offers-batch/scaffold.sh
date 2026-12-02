#!/usr/bin/env bash
# A git work tree on a feature branch with twelve modules that each define the same helper, no plan, and no implementation.yaml, so native suggestions resolve on by default.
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
