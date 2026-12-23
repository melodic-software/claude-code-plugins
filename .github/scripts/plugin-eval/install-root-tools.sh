#!/usr/bin/env bash
set -euo pipefail

tools=$1
cp .base/package.json .base/package-lock.json "$tools/"
npm ci --prefix "$tools"
npm audit signatures --prefix "$tools"
echo "$tools/node_modules/.bin" >>"${GITHUB_PATH:?}"
