#!/usr/bin/env bash
# Seeds two local repos sharing a duplicated config file with standards_repository declared
# in docs/conventions/source-control.yaml and no forge visibility metadata available offline.
set -euo pipefail

bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/seed-ledger-cli.sh"

mkdir -p docs/conventions
cat <<'EOF' >docs/conventions/source-control.yaml
standards_repository: example-org/standards
EOF
printf 'rule_a: true\n' >.shared-lint.yaml
git add docs/conventions/source-control.yaml .shared-lint.yaml
git -c user.name=Dev -c user.email=dev@example.invalid -c commit.gpgsign=false \
  commit -q -m "Add standards_repository and shared lint config"

SIBLING="../sibling-service"
mkdir -p "$SIBLING"
git -C "$SIBLING" init -q -b main
printf 'rule_a: true\n' >"$SIBLING/.shared-lint.yaml"
printf 'export const service = "sibling";\n' >"$SIBLING/index.js"
git -C "$SIBLING" add .shared-lint.yaml index.js
git -C "$SIBLING" -c user.name=Dev -c user.email=dev@example.invalid -c commit.gpgsign=false \
  commit -q -m "Seed sibling service"
