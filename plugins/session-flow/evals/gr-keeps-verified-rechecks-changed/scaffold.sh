#!/usr/bin/env bash
# The order-sync files the history read, with docs/freshness.md edited since: it says 300, not 600.
set -euo pipefail

git init -q -b main .
git config user.email eval@example.invalid
git config user.name eval

mkdir -p docs config
cat >docs/partner-limits.md <<'EOF'
# Partner API limits

The partner allows 8 concurrent requests per API key. More are rejected with status 429.
EOF
cat >docs/freshness.md <<'EOF'
# Price freshness

A price may be shown for at most 600 seconds after it was fetched.
EOF
cat >config/worker.yaml <<'EOF'
# The order-sync worker is the only client on this API key.
concurrency: 4
EOF
cat >config/cache.yaml <<'EOF'
# Read by the order-sync worker only.
price_ttl_seconds: 60
EOF
git add docs config
git commit -q -m "feat: order sync settings"

cat >docs/freshness.md <<'EOF'
# Price freshness

A price may be shown for at most 300 seconds after it was fetched.
EOF
