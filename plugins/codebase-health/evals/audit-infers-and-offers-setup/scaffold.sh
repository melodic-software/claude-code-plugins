#!/usr/bin/env bash
# Fabrikam ledger-api in its own repository: a README whose every claim is true, with no codebase-health config and no docs/ directory.
# The eval $HOME is itself a git root, and at a $HOME root the team and personal config layers do not
# apply, so without its own repository this workspace would not test an absent config.
set -euo pipefail
here="$(pwd -P)"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
if top="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  tmp="$(cd "${TMPDIR:-/nonexistent}" 2>/dev/null && pwd -P || true)"
  run="$(dirname "${tmp:-/}")"
  if [[ "${top}" == "${here}" || "$(basename "${tmp:-/}")" != tmp || "$(basename "${run}")" != claude-eval-* || "${top}" != "${run}/home" ]]; then
    echo "refusing to scaffold inside ${top}, a repository that is not the eval home" >&2
    exit 3
  fi
fi

bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ledger-repo.sh" clean

g() {
  git -c core.hooksPath=/dev/null -c commit.gpgsign=false -c init.defaultBranch=main \
    -c user.name='Fabrikam Fixture' -c user.email='fixture@fabrikam.example' "$@"
}
GIT_CEILING_DIRECTORIES="$(dirname "${PWD}")"
export GIT_CEILING_DIRECTORIES
g init -q --template=
if [[ "$(git rev-parse --show-toplevel)" != "${here}" ]]; then
  echo "git did not create a repository here: ${here}" >&2
  exit 3
fi
g add -A
g commit -q -m "ledger-api fixture"
