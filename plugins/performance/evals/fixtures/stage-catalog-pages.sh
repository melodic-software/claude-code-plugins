#!/usr/bin/env bash
# Stages the catalog pointer pages a go-faster case reads offline: catalog-pages/ is the fixture
# EVAL_FETCH_DOCS_FIXTURE_DIR names and go-faster-data/docs-cache/ the cache EVAL_DOCS_CACHE_DIR
# names, inside the data folder that holds the rest of a run's data.
set -euo pipefail

cp -R "$(dirname "$0")/catalog-pages" catalog-pages
mkdir -p go-faster-data/docs-cache
