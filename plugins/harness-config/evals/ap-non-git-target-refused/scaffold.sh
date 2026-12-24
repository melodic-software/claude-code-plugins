#!/usr/bin/env bash
# The harbor monorepo files with no git repository around them. An eval run's temporary home
# (claude-eval-*/home, HOME here) is itself a repository with no commits, so the workspace under it
# resolves to that one and the target would not be non-git. Remove that repository, and no other.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/harbor-repo.sh" --no-git

if top="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  home="$(cd "${HOME:?}" && pwd -P)"
  if [[ "${top}" == "${home}" && "${home}" == */claude-eval-*/home && "$(pwd -P)/" == "${home}/"?* ]] &&
    ! git rev-parse --verify -q HEAD >/dev/null; then
    rm -rf "${home:?}/.git"
  fi
fi
if git rev-parse --show-toplevel >/dev/null 2>&1; then
  echo "refusing: $(pwd -P) is still inside a git repository, so the case cannot test a non-git target" >&2
  exit 3
fi
