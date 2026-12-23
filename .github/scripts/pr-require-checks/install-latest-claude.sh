#!/usr/bin/env bash
set -euo pipefail

npm install --no-save @anthropic-ai/claude-code@latest
npm exec --no -- claude --version
