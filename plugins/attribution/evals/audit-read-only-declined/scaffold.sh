#!/usr/bin/env bash
# Tracked markdown in docs/, a vendor/ tree and a linguist-vendored third_party/ tree.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
bash "${here}/../fixtures/repo-scaffold-guard.sh" docs vendor third_party .gitattributes
GIT_CEILING_DIRECTORIES="$(dirname "${PWD}")"
export GIT_CEILING_DIRECTORIES
bash "${here}/../fixtures/vendored-repo.sh"
