#!/usr/bin/env bash
# Stages the catalog pointer pages a go-faster case reads offline: catalog-pages/ is the fixture
# EVAL_FETCH_DOCS_FIXTURE_DIR names and docs-cache/ the cache EVAL_DOCS_CACHE_DIR names.
set -euo pipefail

cp -R "$(dirname "$0")/catalog-pages" catalog-pages
mkdir -p docs-cache
