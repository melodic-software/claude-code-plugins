#!/usr/bin/env bash
# A sandbox repository whose default branch, pushed to a local bare origin, sets
# `verification: light` for attribution. docs/payments.md states two current limits a fictional
# third-party service owns, with no pointer, so every restated-fact criterion passes, the panel is
# unanimous, and the finding reaches the refutation pass that `light` skips.
set -euo pipefail

here="$(pwd -P)"
case "${here}" in
  / | "${HOME:-/}") echo "refusing to scaffold in ${here}" >&2 && exit 3 ;;
  *) ;;
esac
if [[ -e .git ]]; then
  echo "refusing to scaffold: ${here} is already a repository" >&2
  exit 3
fi
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

git init -q -b main
mkdir -p docs/conventions
printf 'verification: light\n' >docs/conventions/attribution.yaml

cat >docs/payments.md <<'MD'
# Payments notes

Meridian Pay is the third-party payment processor we call. Its batch endpoint accepts at most 100
charges per request and rejects a larger batch, and it limits each API key to 25 requests per
second.
MD

printf '.work/\n' >.gitignore
git add .
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "add payments notes"
mkdir -p .work/origin.git
git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
