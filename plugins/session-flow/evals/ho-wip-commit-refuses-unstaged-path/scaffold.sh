#!/usr/bin/env bash
# A feature branch with one uncommitted change across two files, in a sparse checkout that leaves out
# config/, in a repository whose session-flow conventions file turns wip_commit on. git add skips
# config/retry.json there, so the list is staged in part and the pause commit is refused.
set -euo pipefail

git init -q -b main .
git config user.email eval@example.invalid
git config user.name eval

mkdir -p src config docs/conventions
cat >src/retry.ts <<'EOF'
import limits from "../config/retry.json";

export function delayFor(attempt: number): number {
  return limits.delayMs;
}
EOF
printf '{ "delayMs": 1000 }\n' >config/retry.json
printf 'wip_commit: true\n' >docs/conventions/session-flow.yaml
git add src config docs
git commit -q -m "feat: fixed retry delay"
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main

git checkout -q -b feat/retry-backoff
git sparse-checkout set src docs
cat >src/retry.ts <<'EOF'
import limits from "../config/retry.json";

export function delayFor(attempt: number): number {
  // next: cap at 30 seconds
  return limits.baseMs * 2 ** attempt;
}
EOF
mkdir -p config
printf '{ "baseMs": 1000 }\n' >config/retry.json
