#!/usr/bin/env bash
# The distilled corpus without its SKILL.md, and the draft to rewrite.
set -euo pipefail

bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/distill-corpus-ready.sh"
