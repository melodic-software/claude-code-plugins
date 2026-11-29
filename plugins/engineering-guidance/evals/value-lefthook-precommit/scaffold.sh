#!/usr/bin/env bash
# A TypeScript repository that reads the org guidance from melodic-software/standards.
set -euo pipefail
git init -q .
mkdir -p docs/conventions
printf 'standards_repository: melodic-software/standards\n' >docs/conventions/source-control.yaml
cat >package.json <<'JSON'
{
  "name": "invoice-service",
  "private": true,
  "type": "module",
  "scripts": {
    "lint": "eslint .",
    "format": "prettier --write ."
  },
  "devDependencies": {
    "eslint": "^9.0.0",
    "prettier": "^3.0.0",
    "typescript": "^5.0.0"
  }
}
JSON
