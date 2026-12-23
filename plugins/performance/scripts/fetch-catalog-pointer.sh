#!/usr/bin/env bash
set -uo pipefail

absolute() {
  if [[ "$1" == /* || "$1" =~ ^[A-Za-z]:[/\\] ]]; then printf '%s' "$1"; else printf '%s/%s' "$PWD" "$1"; fi
}

if [[ -z "${FETCH_DOCS_FIXTURE_DIR+x}" && -n "${EVAL_FETCH_DOCS_FIXTURE_DIR:-}" ]]; then
  FETCH_DOCS_FIXTURE_DIR="$(absolute "$EVAL_FETCH_DOCS_FIXTURE_DIR")"
  export FETCH_DOCS_FIXTURE_DIR
fi
if [[ -z "${DOCS_CACHE_DIR+x}" && -n "${EVAL_DOCS_CACHE_DIR:-}" ]]; then
  DOCS_CACHE_DIR="$(absolute "$EVAL_DOCS_CACHE_DIR")"
  export DOCS_CACHE_DIR
fi

exec bash "$(dirname "${BASH_SOURCE[0]}")/fetch-docs.sh" "$@"
