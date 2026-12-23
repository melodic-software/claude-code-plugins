#!/usr/bin/env bash
set -euo pipefail

tools=$1
cp .base/package.json .base/package-lock.json "$tools/"
npm ci --prefix "$tools"
npm install --prefix "$tools" @anthropic-ai/claude-code@latest
npm audit signatures --prefix "$tools"
"$tools/node_modules/.bin/claude" --version
echo "$tools/node_modules/.bin" >>"${GITHUB_PATH:?}"
