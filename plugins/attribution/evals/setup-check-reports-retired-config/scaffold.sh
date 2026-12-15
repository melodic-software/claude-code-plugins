#!/usr/bin/env bash
# The setup-repo team layer plus a tracked .claude/provenance.json, the retired team config
# name (retirements.yaml record attribution-r001), still setting stamp_expiry_days.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/repo-scaffold-guard.sh" docs drafts .claude
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
GIT_CEILING_DIRECTORIES="$(dirname "${PWD}")"
export GIT_CEILING_DIRECTORIES
bash "${here}/../fixtures/setup-repo.sh"
mkdir -p .claude
cat >.claude/provenance.json <<'JSON'
{
  "stamp_expiry_days": 45
}
JSON
git add .claude/provenance.json
git -c user.name=eval -c user.email=eval@example.invalid commit -qm "chore: provenance config"
