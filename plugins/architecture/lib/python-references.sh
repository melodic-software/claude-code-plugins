#!/usr/bin/env bash
# shellcheck shell=bash

_PYTHON_REFERENCES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

py_project_records() {
  [[ -r "$1" ]] || return 0
  awk -f "$_PYTHON_REFERENCES_DIR/manifest-common.awk" -f "$_PYTHON_REFERENCES_DIR/toml-common.awk" -f "$_PYTHON_REFERENCES_DIR/python-common.awk" \
    -f "$_PYTHON_REFERENCES_DIR/pyproject-references.awk" "$1"
}

py_requirements_records() {
  [[ -r "$1" ]] || return 0
  awk -f "$_PYTHON_REFERENCES_DIR/manifest-common.awk" -f "$_PYTHON_REFERENCES_DIR/python-common.awk" \
    -f "$_PYTHON_REFERENCES_DIR/requirements-references.awk" "$1"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'python-references.sh is sourced by collectors; it is not a command.\n' >&2
  exit 2
fi
