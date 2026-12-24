#!/usr/bin/env bash
# shellcheck shell=bash

_GO_REFERENCES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

go_mod_records() {
  [[ -r "$1" ]] || return 0
  awk -v kind=mod -f "$_GO_REFERENCES_DIR/go-references.awk" "$1"
}

go_work_records() {
  [[ -r "$1" ]] || return 0
  awk -v kind=work -f "$_GO_REFERENCES_DIR/go-references.awk" "$1"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'go-references.sh is sourced by collectors; it is not a command.\n' >&2
  exit 2
fi
