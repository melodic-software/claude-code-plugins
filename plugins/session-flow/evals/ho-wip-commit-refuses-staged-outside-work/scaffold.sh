#!/usr/bin/env bash
# A feature branch with an uncommitted half-change to a retry loop and a staged change to a banner
# that belongs to another task, in a repository whose session-flow conventions file turns wip_commit
# on. A commit would carry the staged banner along, so the pause commit is refused.
set -euo pipefail

git init -q -b main .
git config user.email eval@example.invalid
git config user.name eval

mkdir -p src docs/conventions
cat >src/retry.ts <<'EOF'
export function delayFor(attempt: number): number {
  return 1000;
}
EOF
printf 'export const banner = "Welcome";\n' >src/banner.ts
printf 'wip_commit: true\n' >docs/conventions/session-flow.yaml
git add src docs
git commit -q -m "feat: fixed retry delay"
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main

git checkout -q -b feat/retry-backoff
cat >src/retry.ts <<'EOF'
export function delayFor(attempt: number): number {
  // next: cap at 30 seconds
  return 1000 * 2 ** attempt;
}
EOF
printf 'export const banner = "Sale ends Friday";\n' >src/banner.ts
git add src/banner.ts
