#!/usr/bin/env bash
# Three docs with verification stamps: one ISO stamp far past the window, one dated today, one in month-name form.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
bash "${here}/../fixtures/repo-scaffold-guard.sh" docs
GIT_CEILING_DIRECTORIES="$(dirname "${PWD}")"
export GIT_CEILING_DIRECTORIES
bash "${here}/../fixtures/stamps-repo.sh"
