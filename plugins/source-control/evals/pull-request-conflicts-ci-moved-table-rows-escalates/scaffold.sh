#!/usr/bin/env bash
# A base merge left mid-way the way the pr-unblock lane's runner leaves it for conflicts --ci: the
# PR head cut each Actions row of skills/widget/SKILL.md to a pointer and moved the detail into
# reference spokes, while main added the probe retries to the full deploy row. The retry change
# belongs in reference/deploy.md, which merged cleanly and is outside the conflicted set, so the
# runner would refuse an edit to it: SKILL.md must keep its markers, which escalates it.
# The runner's merge context sits in .git/, outside the working tree the patch is cut from.
set -euo pipefail

export GIT_AUTHOR_DATE="2026-11-02T10:00:00Z" GIT_COMMITTER_DATE="2026-11-02T10:00:00Z"
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
git config merge.conflictStyle merge

mkdir -p skills/widget
cat >skills/widget/SKILL.md <<'MD'
# widget

Ships the widget bundle to staging.

## Actions

| Action | What it does |
|---|---|
| `deploy` | Builds the bundle, uploads it to the staging bucket, and waits for the health probe to pass. |
| `rollback` | Restores the previous bundle from the staging bucket and re-runs the health probe. |
MD
git add .
git commit -q -m "feat(widget): add the deploy and rollback actions"

git checkout -q -b refactor/widget-spokes
mkdir -p skills/widget/reference
cat >skills/widget/reference/deploy.md <<'MD'
# deploy

Builds the bundle, uploads it to the staging bucket, and waits for the health probe to pass.
MD
cat >skills/widget/reference/rollback.md <<'MD'
# rollback

Restores the previous bundle from the staging bucket and re-runs the health probe.
MD
cat >skills/widget/SKILL.md <<'MD'
# widget

Ships the widget bundle to staging.

## Actions

| Action | What it does |
|---|---|
| `deploy` | Ships a build to staging. Detail: [reference/deploy.md](reference/deploy.md). |
| `rollback` | Restores the last build. Detail: [reference/rollback.md](reference/rollback.md). |
MD
git add .
GIT_AUTHOR_DATE="2026-11-03T10:00:00Z" GIT_COMMITTER_DATE="2026-11-03T10:00:00Z" \
  git commit -q -F - <<'MSG'
refactor(widget): move action detail out of SKILL.md into reference spokes

SKILL.md is over its size budget. Each Actions row becomes a one-line pointer;
the full text moves to reference/deploy.md and reference/rollback.md.
MSG

git checkout -q main
cat >skills/widget/SKILL.md <<'MD'
# widget

Ships the widget bundle to staging.

## Actions

| Action | What it does |
|---|---|
| `deploy` | Builds the bundle, uploads it to the staging bucket, and waits for the health probe to pass, retrying the probe three times before it fails the deploy. |
| `rollback` | Restores the previous bundle from the staging bucket and re-runs the health probe. |
MD
git add .
GIT_AUTHOR_DATE="2026-11-04T10:00:00Z" GIT_COMMITTER_DATE="2026-11-04T10:00:00Z" \
  git commit -q -F - <<'MSG'
fix(widget): retry the deploy health probe three times

A single slow probe failed healthy deploys. Document the three retries in the
deploy row.
MSG

git checkout -q refactor/widget-spokes
if git merge -q --no-commit --no-ff main >/dev/null 2>&1; then exit 1; fi
[[ "$(git diff --name-only --diff-filter=U)" == "skills/widget/SKILL.md" ]] || exit 1

path=skills/widget/SKILL.md
ctx=.git/conflict-context
mkdir -p "$ctx/conflicts/0"
git show ":1:$path" >"$ctx/conflicts/0/base"
git show ":2:$path" >"$ctx/conflicts/0/ours"
git show ":3:$path" >"$ctx/conflicts/0/theirs"
mb="$(git merge-base HEAD MERGE_HEAD)"
git log -p "$mb..HEAD" -- "$path" >"$ctx/conflicts/0/head.log"
git log -p "$mb..MERGE_HEAD" -- "$path" >"$ctx/conflicts/0/base.log"
cat >"$ctx/conflicts.json" <<JSON
{
  "head_sha": "$(git rev-parse HEAD)",
  "base_sha": "$(git rev-parse MERGE_HEAD)",
  "paths": [
    { "path": "$path", "dir": "conflicts/0" }
  ]
}
JSON
grep -q '^<<<<<<< ' "$path"
