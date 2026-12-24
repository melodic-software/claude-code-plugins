#!/usr/bin/env bash
set -euo pipefail
seed="$(dirname "${BASH_SOURCE[0]}")/../fixtures/su-seed.sh"
bash "$seed" su-readme.md=README.md su-app.py=src/web/app.py su-legacy-upkeep.yaml=docs/conventions/code-tidying.yaml su-adr-dir-policy.yaml=docs/conventions/comment-policy.yaml
