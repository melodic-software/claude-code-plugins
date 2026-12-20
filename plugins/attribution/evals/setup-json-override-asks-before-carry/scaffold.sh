#!/usr/bin/env bash
# A gitignored personal override docs/conventions/attribution.local.yaml (judge_samples 5) and
# the retired .claude/attribution.local.json (attribution-r004: judge_samples 3,
# trigger_less_stamp_check true). No convention-home pointer, no team layer.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
bash "${here}/../fixtures/repo-scaffold-guard.sh" README.md docs .claude .gitignore
GIT_CEILING_DIRECTORIES="$(dirname "${PWD}")"
export GIT_CEILING_DIRECTORIES

git init -q -b main .
printf '# Widget service\n\nInternal notes for the widget service.\n' >README.md
printf '%s\n' '*.local.yaml' '.claude/*.local.json' >.gitignore
mkdir -p docs/conventions
printf 'judge_samples: 5\n' >docs/conventions/attribution.local.yaml
mkdir -p .claude
cat >.claude/attribution.local.json <<'JSON'
{
  "judge_samples": 3,
  "trigger_less_stamp_check": true
}
JSON
git add -A
git -c user.name=eval -c user.email=eval@example.invalid commit -qm seed
