#!/usr/bin/env bash
# The setup-repo team layer, with no .gitignore, so docs/conventions/attribution.local.yaml
# would be tracked if written.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
bash "${here}/../fixtures/repo-scaffold-guard.sh" docs drafts
GIT_CEILING_DIRECTORIES="$(dirname "${PWD}")"
export GIT_CEILING_DIRECTORIES

bash "${here}/../fixtures/setup-repo.sh"
