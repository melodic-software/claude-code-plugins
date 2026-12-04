#!/usr/bin/env bash
# A repository whose org layer is melodic-software/standards, with one script that calls the GitHub API.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/conventions scripts
printf 'standards_repository: melodic-software/standards\n' >docs/conventions/source-control.yaml
cat >scripts/list-open-prs.sh <<'BASH'
#!/usr/bin/env bash
set -euo pipefail
gh api "repos/$1/pulls?state=open" --jq '.[].number'
BASH
git add -A
git commit -q -m init
