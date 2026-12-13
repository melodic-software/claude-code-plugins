#!/usr/bin/env bash
set -euo pipefail

globs='**/*.md'
if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only --diff-filter=d "$DIFF_BASE...HEAD") &&
  ! grep -qE '(^|/)\.markdownlint[^/]*$|^\.github/(workflows/pr-require-checks\.yml|scripts/pr-require-checks/select-changed-markdown\.sh)$' <<<"$changed"; then
  md=$(grep -E '\.md$' <<<"$changed" || true)
  if [[ -z "$md" ]]; then
    globs=README.md
  elif ! grep -qE '[^A-Za-z0-9._/-]' <<<"$md"; then
    globs=$(tr '\n' ' ' <<<"$md")
  fi
fi
echo "globs=$globs" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
