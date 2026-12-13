#!/usr/bin/env bash
set -euo pipefail

rm -rf .managed-files-guard-standards
git checkout --quiet --force --detach "${GITHUB_SHA:?GITHUB_SHA is required}"
left=$(git status --porcelain --untracked-files=all)
[[ -z "$left" ]] || {
  echo "::error::the managed-files guard left changes in the tree: $left"
  exit 1
}
