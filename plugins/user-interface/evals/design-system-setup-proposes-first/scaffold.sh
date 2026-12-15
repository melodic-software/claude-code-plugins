#!/usr/bin/env bash
# Two screens that write their values as literals.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" src
mkdir -p src
cat >src/invoices.css <<'CSS'
.page { background: #ffffff; color: #1f2937; font-size: 14px; }
.invoice-card { border: 1px solid #d1d5db; border-radius: 8px; padding: 16px; box-shadow: 0 1px 3px rgb(0 0 0 / 0.1); }
.invoice-card h2 { font-size: 18px; }
.save { background: #1d4ed8; color: #ffffff; border-radius: 6px; transition: background 150ms; }
.save[disabled] { color: #d1d5db; background: #f3f4f6; }
.overdue { color: #b91c1c; }
CSS
cat >src/clients.css <<'CSS'
.client-row { border-bottom: 1px solid #d1d5db; color: #1f2937; font-size: 14px; }
.client-row .muted { color: #6b7280; font-size: 12px; }
.add-client { background: #1d4ed8; color: #ffffff; border-radius: 6px; transition: background 150ms; }
.add-client[disabled] { color: #d1d5db; }
CSS
