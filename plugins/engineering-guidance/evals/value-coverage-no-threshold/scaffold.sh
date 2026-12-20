#!/usr/bin/env bash
# A TypeScript library that reads the org guidance from the seeded example-org/standards layer.
set -euo pipefail
git init -q .
mkdir -p docs/conventions src
printf 'standards_repository: example-org/standards\n' >docs/conventions/source-control.yaml
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/org-guidance.sh"
cat >package.json <<'JSON'
{
  "name": "money-format",
  "version": "0.1.0",
  "main": "dist/index.js",
  "scripts": {
    "build": "tsc",
    "test": "jest"
  },
  "devDependencies": {
    "@types/jest": "^29.0.0",
    "jest": "^29.0.0",
    "ts-jest": "^29.0.0",
    "typescript": "^5.0.0"
  }
}
JSON
printf 'export function formatCents(cents: number): string {\n  return (cents / 100).toFixed(2);\n}\n' >src/index.ts
