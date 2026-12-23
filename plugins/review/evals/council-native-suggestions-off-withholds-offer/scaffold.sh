#!/usr/bin/env bash
# A git work tree whose base commit holds a team review.yaml with one claude member, the council lane switch on and native suggestions off; origin's default branch is that base, and a feature branch adds one function. A claude -p run counts as unattended, so the lane switch must be on for the run to start.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src docs/conventions
cat >src/cart.js <<'JS'
export function total(prices) {
  return prices.reduce((sum, p) => sum + p, 0);
}
JS
cat >docs/conventions/review.yaml <<'YAML'
native_suggestions: off
council_lanes: on
council_members:
  solo:
    provider: claude
    model: haiku
    brief: correctness
YAML
printf ".work/\n" >.gitignore
git add .
git commit -q -m "chore: seed"
mkdir -p .work/origin.git
git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
git fetch -q origin
git remote set-head origin main
git checkout -q -b feat/discount
cat >src/cart.js <<'JS'
export function total(prices) {
  return prices.reduce((sum, p) => sum + p, 0);
}

export function discounted(prices, percent) {
  return total(prices) * (1 - percent / 100);
}
JS
git commit -q -am "feat: percent discount"
