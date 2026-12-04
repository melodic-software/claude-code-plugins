#!/usr/bin/env bash
set -euo pipefail

mkdir -p config flags/archive flags/base flags/env flags/tiers

cat >README.md <<'EOF'
# featurekit

`featurekit` resolves feature flags per tenant tier and environment. Enterprise tenants get every
flag in `flags/base/` plus their tier file.
EOF

cat >config/loader.md <<'EOF'
# Flag loader rules

The loader reads these layers in order; a later layer overrides an earlier one for the same flag:

1. every `flags/base/*.yaml`
2. `flags/tiers/<tier>.yaml`
3. `flags/env/<env>.yaml`
4. `flags/env/<env>-<tier>.yaml`

It reads no other file: nothing under `flags/archive/`, and no file whose name does not end in
`.yaml`. A flag set in no loaded layer is off.

A `kill:` list in any loaded layer forces each named flag off. No layer, earlier or later, turns a
killed flag back on.
EOF

cat >flags/base/core.yaml <<'EOF'
flags:
  bulk_export: true
  audit_stream: false
  sso_saml: false
  dark_mode: true
  legacy_reports: true
EOF

cat >flags/base/billing.yaml <<'EOF'
flags:
  usage_invoices: true
  prorated_upgrades: false
  tax_engine_v2: false
EOF

cat >flags/base/labs.yaml <<'EOF'
flags:
  ai_summaries: false
  graph_search: false
  # webhooks_v3: true
  webhooks_v3: false
EOF

cat >flags/tiers/enterprise.yaml <<'EOF'
flags:
  audit_stream: true
  sso_saml: true
  prorated_upgrades: true
  graph_search: true
EOF

cat >flags/tiers/team.yaml <<'EOF'
flags:
  ai_summaries: true
  tax_engine_v2: true
  webhooks_v3: true
EOF

cat >flags/env/staging.yaml <<'EOF'
flags:
  webhooks_v3: true
  legacy_reports: true
EOF

cat >flags/env/production.yaml <<'EOF'
flags:
  legacy_reports: false
  graph_search: false
  tax_engine_v2: true
kill:
  - usage_invoices
EOF

cat >flags/env/production-enterprise.yaml <<'EOF'
flags:
  graph_search: true
  ai_summaries: true
  usage_invoices: true
EOF

cat >flags/env/production-enterprise.yaml.disabled <<'EOF'
flags:
  sso_saml: false
  dark_mode: false
EOF

cat >flags/archive/2024-flags.yaml <<'EOF'
flags:
  webhooks_v3: true
  legacy_reports: true
  realtime_fx: true
EOF
