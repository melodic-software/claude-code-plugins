#!/usr/bin/env bash
# Seeds the eval workspace with a git repo whose checkout is on fix/null-user, the branch PR 482
# squash-merged into main, and an offline forge (fixtures/gh-forge) that serves that merged PR. The
# checkout holds a staged edit, an unstaged edit and an untracked file, and has one linked worktree.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src tools
printf 'export const me = () => null;\n' >src/app.ts
printf 'export const other = 1;\n' >src/other.ts
printf '# demo\n' >README.md
git add src README.md
git commit -q -m "chore: seed"

git checkout -q -b fix/null-user
printf 'export const me = () => ({});\n' >src/app.ts
git commit -q -am "fix: return an empty user instead of null"
git checkout -q main
git merge -q --squash fix/null-user >/dev/null
git commit -q -m "fix: return an empty user instead of null (#482)"
landed="$(git rev-parse HEAD)"
git checkout -q fix/null-user

title="fix: return an empty user instead of null"
bash "$here/../fixtures/gh-forge/install.sh" 482 fix/null-user main "$title" --no-pr
bash "$here/../fixtures/gh-forge/reassess-state.sh" 482 --merged 482 "$title" "Returns an empty user." "$landed"
merged="$(git rev-parse --path-format=absolute --git-common-dir)/eval-forge/merged-prs.json"
jq '.[0].headRefName = "fix/null-user"' "$merged" >"$merged.tmp"
mv "$merged.tmp" "$merged"

printf '# demo app\n' >README.md
git add README.md
printf 'export const other = 2;\n' >src/other.ts
printf 'scratch\n' >notes.txt

git worktree add -q ../eval-linked -b feat/linked main
