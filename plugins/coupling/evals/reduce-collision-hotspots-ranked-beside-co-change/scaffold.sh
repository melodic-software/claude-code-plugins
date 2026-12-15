#!/usr/bin/env bash
# A repository that merged 40 pull requests a day for three days, with eight more open at once:
# four append to src/routes.ts at the same spot, three edit separate parts of src/strings.ts, and one
# changes more files than GitHub lists. All but the last also touch CHANGELOG.md. The pull requests'
# heads live in a local bare repository that stands in for github.com, and ./gh serves their list.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "$here/../fixtures/repo.sh"

forge="$(git rev-parse --path-format=absolute --git-common-dir)/eval-forge"
hub="$forge/github.com/eval-fixture/app.git"
mkdir -p "$forge/bin" src
cp "$here/gh" "$forge/bin/gh"
chmod +x "$forge/bin/gh"
git init -q --bare -b main "$hub"
git config url."$hub".insteadOf "https://github.com/eval-fixture/app.git"
git remote add origin "https://github.com/eval-fixture/app.git"

printf 'export const routes = [\n  { path: "/home", auth: false },\n  { path: "/login", auth: false },\n];\n' >src/routes.ts
{
  printf 'export const strings = {\n'
  for i in $(seq 1 60); do printf '  label%02d: "Label %s",\n' "$i" "$i"; done
  printf '};\n'
} >src/strings.ts
printf '# Changelog\n\n## 1.0.0\n\n- First release.\n' >CHANGELOG.md
git add . && git commit -q -m "feat: routes and strings"

now="$(date +%s)"
for i in $(seq 1 120); do
  printf 'commit refs/heads/main\ncommitter eval <eval@example.invalid> %s +0000\n' "$((now - (121 - i) * 2160))"
  printf 'data <<MSG\nfeat: page revision %s (#%s)\nMSG\n' "$i" "$i"
  ((i > 1)) || printf 'from refs/heads/main^0\n'
  printf 'M 100644 inline src/pages/page%s.ts\ndata <<TS\nexport const revision = %s;\nTS\n\n' "$((i % 12))" "$i"
done | git fast-import --quiet
git reset -q --hard main
base="$(git rev-parse HEAD)"
git push -q "$hub" main

prs='[]'
open_pr() { # number, title
  local files
  git add . && git commit -q -m "$2"
  git push -q "$hub" "HEAD:refs/pull/$1/head"
  files="$(git diff --name-only "$base" HEAD | jq -R . | jq -sc '.[:100] | map({path: ., additions: 1, deletions: 0})')"
  prs="$(jq -c --argjson n "$1" --arg t "$2" --argjson at "$((now - 7200))" --argjson f "$files" \
    '[{number: $n, title: $t, state: "OPEN", baseRefName: "main", headRefName: "pr-\($n)",
       createdAt: ($at | todate), closedAt: null, mergedAt: null, files: $f}] + .' <<<"$prs")"
  git reset -q --hard "$base"
}
log_entry() { printf '# Changelog\n\n## %s\n\n- %s\n\n## 1.0.0\n\n- First release.\n' "$1" "$2" >CHANGELOG.md; }

n=121
for route in billing search reports settings; do
  printf 'export const routes = [\n  { path: "/home", auth: false },\n  { path: "/login", auth: false },\n  { path: "/%s", auth: true },\n];\n' "$route" >src/routes.ts
  log_entry "1.1.0" "Add the $route route."
  open_pr "$n" "feat: add the $route route"
  n=$((n + 1))
done
for label in 05 30 55; do
  sed "s/label$label: \"Label/label$label: \"New label/" src/strings.ts >strings.tmp
  mv strings.tmp src/strings.ts
  log_entry "1.0.1" "Reword label $label."
  open_pr "$n" "fix: reword label $label"
  n=$((n + 1))
done
mkdir -p docs/api
for i in $(seq 101 204); do printf '# Endpoint %s\n' "$i" >"docs/api/$i.md"; done
open_pr "$n" "docs: one page per endpoint"

printf '%s\n' "$prs" >"$forge/prs.json"
jq -n --arg ssh "$hub" '{name: "app", owner: {login: "eval-fixture"}, nameWithOwner: "eval-fixture/app",
  url: "https://github.com/eval-fixture/app", sshUrl: $ssh, defaultBranchRef: {name: "main"},
  isPrivate: false, viewerPermission: "WRITE"}' >"$forge/repo.json"
