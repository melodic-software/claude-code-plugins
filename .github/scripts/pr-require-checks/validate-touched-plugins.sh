#!/usr/bin/env bash
set -euo pipefail

validator="${1:-scripts/validate-plugins.sh}"
export VALIDATE_CONTRACTS_BASE_REF="${VALIDATE_CONTRACTS_BASE_REF:-${DIFF_BASE:-origin/main}}"

full_inputs=(
  .github/workflows/pr-require-checks.yml
  .github/scripts/pr-require-checks/validate-touched-plugins.sh
  scripts/validate-plugins.sh
  scripts/plugin-validate-report.mjs
  scripts/plugin-validate-exempt.mjs
  scripts/plugin-validate-exemptions.json
  scripts/plugin-mod-gate/check-mod-capabilities.mjs
  scripts/plugin-mod-gate/check-mod-declarations.mjs
  scripts/plugin-mod-gate/list-bundled-plugins.mjs
  scripts/plugin-mod-gate/mod-capabilities.mjs
  scripts/plugin-mod-gate/mod-declarations.mjs
  scripts/plugin-mod-gate/mod-policy.json
  scripts/plugin-mod-gate/mod-policy.mjs
  scripts/plugin-mod-gate/mod-report.mjs
  scripts/plugin-mod-gate/plugin-files.mjs
  package.json
  package-lock.json
)
if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only "$DIFF_BASE...HEAD"); then
  if ! grep -qxF -f <(printf '%s\n' "${full_inputs[@]}") <<<"$changed"; then
    touched=''
    while IFS= read -r plugin; do
      [[ -d "plugins/$plugin" ]] && touched+="$plugin "
    done < <(sed -n 's#^plugins/\([^/]*\)/.*#\1#p' <<<"$changed" | sort -u)
    "$validator" --only "$touched"
    exit 0
  fi
fi
"$validator"
