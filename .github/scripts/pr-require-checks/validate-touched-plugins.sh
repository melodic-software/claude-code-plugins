#!/usr/bin/env bash
set -euo pipefail

validator="${1:-scripts/validate-plugins.sh}"
export VALIDATE_CONTRACTS_BASE_REF="${VALIDATE_CONTRACTS_BASE_REF:-${DIFF_BASE:-origin/main}}"

full=0
if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only "$DIFF_BASE...HEAD"); then
  while IFS= read -r file; do
    case "$file" in
      .github/workflows/pr-require-checks.yml | \
        .github/scripts/pr-require-checks/validate-touched-plugins.sh | \
        scripts/validate-plugins.sh | \
        scripts/plugin-validate-report.mjs | \
        scripts/plugin-validate-exempt.mjs | \
        scripts/plugin-validate-exemptions.json | \
        package.json | \
        package-lock.json)
        full=1
        break
        ;;
      *) ;;
    esac
  done <<<"$changed"
  if [[ "$full" -eq 0 ]]; then
    touched=''
    while IFS= read -r plugin; do
      [[ -d "plugins/$plugin" ]] && touched+="$plugin "
    done < <(sed -n 's#^plugins/\([^/]*\)/.*#\1#p' <<<"$changed" | sort -u)
    "$validator" --only "$touched"
    exit 0
  fi
fi
"$validator"
