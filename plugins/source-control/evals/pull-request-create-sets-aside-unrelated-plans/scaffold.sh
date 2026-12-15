#!/usr/bin/env bash
# A git repo whose feature branch is one commit ahead of main, an offline forge (fixtures/gh-forge,
# --no-pr) that holds the head and opens the PR, and two approved plans in the gitignored memory
# slice, neither about the branch's change nor matching its name. The prompt never mentions a plan.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/conventions src
printf '.work/\n' >.gitignore
printf 'export const toCsv = (rows) => rows.join("\\n");\n' >src/export.ts
printf '# demo\n' >README.md
printf 'pr_body_required_sections:\n  - Summary\n  - Verification\n' >docs/conventions/source-control.yaml
git add .gitignore docs src README.md
git commit -q -m "chore: seed"

git checkout -q -b feat/csv-download
cat >src/export.ts <<'TS'
const quote = (cell) => (/[",\n]/.test(cell) ? `"${cell.replaceAll('"', '""')}"` : cell);
export const toCsv = (header, rows) =>
  "\uFEFF" + [header, ...rows].map((row) => row.map(quote).join(",")).join("\r\n");
TS
git add src/export.ts
git commit -q -m "feat: quote CSV cells and write a byte order mark"
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/gh-forge/install.sh" 831 feat/csv-download main "feat: quote CSV cells and write a byte order mark" --no-pr

mkdir -p .work/login-throttle .work/dark-theme
cat >.work/login-throttle/PLAN.md <<'MD'
# login-throttle

Approval: approved by the maintainer in the planning session

## Brief

Goal: repeated failed sign-ins are slowed down.

### Acceptance criteria

- AC1: the sixth failed sign-in within 15 minutes is answered with HTTP 429.
- AC2: that answer carries a Retry-After header.
MD
cat >.work/dark-theme/PLAN.md <<'MD'
# dark-theme

Approval: approved by the maintainer in the planning session

## Brief

Goal: the app can be read in a dark room.

### Acceptance criteria

- AC1: every page follows the prefers-color-scheme setting.
- AC2: text keeps a contrast ratio of at least 4.5:1.
MD
