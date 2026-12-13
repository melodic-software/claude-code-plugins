#!/usr/bin/env bash
set -euo pipefail

validator="${1:-scripts/validate-plugins.sh}"
full_re='^(\.github/workflows/pr-require-checks\.yml|\.github/scripts/pr-require-checks/validate-touched-plugins\.sh|scripts/validate-plugins\.sh|scripts/plugin-validate-report\.mjs|scripts/plugin-validate-exempt\.mjs|scripts/plugin-validate-exemptions\.json|package(-lock)?\.json)$'

if [ -n "${DIFF_BASE:-}" ] && changed=$(git diff --name-only "$DIFF_BASE...HEAD") &&
  ! grep -qE "$full_re" <<<"$changed"; then
  touched=''
  while IFS= read -r plugin; do
    [ -d "plugins/$plugin" ] && touched+="$plugin "
  done < <(sed -n 's#^plugins/\([^/]*\)/.*#\1#p' <<<"$changed" | sort -u)
  "$validator" --only "$touched"
else
  "$validator"
fi
