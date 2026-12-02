#!/usr/bin/env bash
# A sandbox repository whose default branch is develop, pushed to a local bare origin with
# origin/HEAD set, a CONTRIBUTING.md that declares feature/ and bugfix/ branch prefixes, and an
# approved plan for a new slugify option. The session is on develop.
set -euo pipefail

git init -q -b develop
mkdir -p textkit .work/slugify-max-length
cat >CONTRIBUTING.md <<'MD'
# Contributing

## Branch names

Name every branch `<prefix>/<short-slug>`: `feature/` for new behavior, `bugfix/` for fixes and
`chore/` for maintenance. Open pull requests against `develop`.
MD
: >textkit/__init__.py
cat >textkit/slug.py <<'PY'
def slugify(text):
    return "-".join(text.lower().split())
PY
printf '.work/\n' >.gitignore
git add .
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "scaffold textkit"
mkdir -p .work/origin.git
git init -q --bare -b develop .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin develop
git remote set-head origin develop

cat >.work/slugify-max-length/PLAN.md <<'MD'
Approval: approved by the user on 2026-12-02

# slugify max_length

## Brief

### Problem
Slugs from long titles make share links too long.

### Goal
`slugify` takes an optional `max_length` and returns a slug no longer than it, cut on a word boundary.

## Plan

### Phase 1: Add max_length [TODO]
- In `textkit/slug.py`, add `max_length=None` and cut the joined slug at the last hyphen at or
  before it.
MD
