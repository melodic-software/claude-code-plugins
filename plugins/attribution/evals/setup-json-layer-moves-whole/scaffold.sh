#!/usr/bin/env bash
# A tracked .claude/attribution.json (attribution-r003) setting excluded_paths and
# budgets.corpus_fetch_ceiling, with no docs/conventions/attribution.yaml and no pointer.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
bash "${here}/../fixtures/repo-scaffold-guard.sh" README.md docs drafts .claude
GIT_CEILING_DIRECTORIES="$(dirname "${PWD}")"
export GIT_CEILING_DIRECTORIES

git init -q -b main .
printf '# Widget service\n\nInternal notes for the widget service.\n' >README.md
mkdir -p .claude drafts
printf '# Ideas\n\nUnreviewed notes.\n' >drafts/ideas.md
cat >.claude/attribution.json <<'JSON'
{
  "excluded_paths": ["drafts/**"],
  "budgets": {
    "corpus_fetch_ceiling": 40
  }
}
JSON
git add -A
git -c user.name=eval -c user.email=eval@example.invalid commit -qm seed
