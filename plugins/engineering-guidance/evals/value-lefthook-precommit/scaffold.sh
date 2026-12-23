#!/usr/bin/env bash
# A TypeScript repository with four checks that reads the org guidance from the seeded example-org/standards layer.
set -euo pipefail
git init -q .
mkdir -p docs/conventions .github/workflows
printf 'standards_repository: example-org/standards\n' >docs/conventions/source-control.yaml
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/org-guidance.sh"
cat >.github/workflows/ci.yml <<'YAML'
name: CI
on:
  pull_request:
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: 22
      - run: npm ci
      - run: npm run lint
      - run: npm run format:check
      - run: npm run typecheck
      - run: npm test
YAML
cat >package.json <<'JSON'
{
  "name": "invoice-service",
  "private": true,
  "type": "module",
  "scripts": {
    "lint": "eslint .",
    "format:check": "prettier --check .",
    "typecheck": "tsc --noEmit",
    "test": "vitest run"
  },
  "devDependencies": {
    "eslint": "^9.0.0",
    "prettier": "^3.0.0",
    "typescript": "^5.0.0",
    "vitest": "^2.0.0"
  }
}
JSON
